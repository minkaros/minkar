/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Default Application Agent (../DefaultAppRequest.h): before an application
 * becomes the one that opens web links (http, https) or web pages (HTML),
 * the system asks the user, in this agent's own window, which names the
 * application that asked and what changes. Only this agent makes the
 * change, and only when the user chooses it; with no answer in a minute,
 * or Keep, nothing changes. The asking application learns only the
 * outcome. Requests are answered one after another; an application the
 * user has just declined is not asked about again for a while.
 */

#import <AppKit/AppKit.h>
#include <CoreServices/CoreServices.h>
#include <LaunchServices/LaunchServices.h>
#include <libproc.h>
#include <os/log.h>
#include <servers/bootstrap.h>
#include <time.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "DefaultAppRequest.h"

extern int xpc_pipe_receive_request(mach_port_t, xpc_object_t *, mach_port_t *, uint64_t *);
extern int xpc_pipe_send_reply(xpc_object_t, mach_port_t, uint64_t);
extern pid_t audit_token_to_pid(audit_token_t token);

#define text(s) NSLocalizedString(s, nil)

/* How long the question waits for an answer, and how long an application
   just declined is not asked about again (Minkar's own). */
static const NSTimeInterval kAnswerTimeout = 60;
static const time_t kDeclinedQuiet = 10;

/* An application bundle's name as the user knows it. */
static NSString *bundleName(NSBundle *bundle)
{
    NSString *name = [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?:
        [bundle objectForInfoDictionaryKey:@"CFBundleName"];
    return [name length] > 0 ? name : [[[bundle bundlePath] lastPathComponent] stringByDeletingPathExtension];
}

/* The process that asked, as the user knows it: its bundle's name, else
   its file's; and its path, to tell one application from another. */
static NSString *requesterName(pid_t pid, NSString **path)
{
    char buffer[PROC_PIDPATHINFO_MAXSIZE] = "";

    *path = nil;
    if (pid <= 0 || proc_pidpath(pid, buffer, sizeof(buffer)) <= 0)
        return text(@"An application");
    NSString *p = @(buffer);
    for (NSString *b = p; [b length] > 1; b = [b stringByDeletingLastPathComponent])
        if ([[b pathExtension] isEqualToString:@"app"]) {
            *path = b;
            return bundleName([NSBundle bundleWithPath:b]);
        }
    *path = p;
    return [p lastPathComponent];
}

/* Whether the application says it opens the scheme (CFBundleURLTypes) or
   web pages (CFBundleDocumentTypes: the type, or the extensions html and
   htm), as the Information Property List Key Reference describes them. */
static BOOL opens(NSBundle *app, NSString *kind, NSString *value)
{
    if ([kind isEqualToString:@"scheme"]) {
        for (NSDictionary *type in [app objectForInfoDictionaryKey:@"CFBundleURLTypes"]) {
            if (![type isKindOfClass:[NSDictionary class]])
                continue;
            for (NSString *scheme in type[@"CFBundleURLSchemes"])
                if ([scheme isKindOfClass:[NSString class]] && [scheme caseInsensitiveCompare:value] == NSOrderedSame)
                    return YES;
        }
        return NO;
    }
    for (NSDictionary *type in [app objectForInfoDictionaryKey:@"CFBundleDocumentTypes"]) {
        if (![type isKindOfClass:[NSDictionary class]])
            continue;
        for (NSString *uti in type[@"LSItemContentTypes"])
            if ([uti isKindOfClass:[NSString class]] && UTTypeConformsTo((__bridge CFStringRef)value, (__bridge CFStringRef)uti) &&
                ![uti isEqualToString:@"public.data"] && ![uti isEqualToString:@"public.item"] &&
                ![uti isEqualToString:@"public.content"] && ![uti isEqualToString:@"public.text"])
                return YES;
        for (NSString *extension in type[@"CFBundleTypeExtensions"])
            if ([extension isKindOfClass:[NSString class]] &&
                ([extension caseInsensitiveCompare:@"html"] == NSOrderedSame || [extension caseInsensitiveCompare:@"htm"] == NSOrderedSame))
                return YES;
    }
    return NO;
}

/* The application that opens it now, by name ("no application"). */
static NSString *currentName(NSString *kind, NSString *value)
{
    CFStringRef identifier = [kind isEqualToString:@"scheme"] ?
        LSCopyDefaultHandlerForURLScheme((__bridge CFStringRef)value) :
        LSCopyDefaultRoleHandlerForContentType((__bridge CFStringRef)value, kLSRolesAll);
    NSString *name = nil;

    if (identifier != NULL) {
        CFArrayRef apps = LSCopyApplicationURLsForBundleIdentifier(identifier, NULL);
        if (apps != NULL && CFArrayGetCount(apps) > 0)
            name = bundleName([NSBundle bundleWithURL:(__bridge NSURL *)CFArrayGetValueAtIndex(apps, 0)]);
        if (apps != NULL)
            CFRelease(apps);
        if (name == nil)
            name = (__bridge NSString *)identifier;
        name = [name copy];
        CFRelease(identifier);
    }
    return name ?: text(@"no application");
}

@interface Question : NSObject
- (BOOL)askWithTitle:(NSString *)title message:(NSString *)message use:(NSString *)use keep:(NSString *)keep;
@end

@implementation Question {
    NSPanel *_panel;
}

static NSTextField *label(NSString *string, NSRect frame, NSFont *font)
{
    NSTextField *field = [[NSTextField alloc] initWithFrame:frame];
    [field setStringValue:string];
    [field setEditable:NO];
    [field setSelectable:NO];
    [field setBordered:NO];
    [field setDrawsBackground:NO];
    [field setFont:font];
    [[field cell] setWraps:YES];
    return field;
}

/* The modal loop waits for an event: one is posted after stopping it, or
   the timer's stop would only take effect at the next click or key. */
static void stopModal(NSModalResponse response)
{
    [NSApp stopModalWithCode:response];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                       timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
}

- (void)keep:(id)sender { stopModal(NSModalResponseCancel); }
- (void)use:(id)sender { stopModal(NSModalResponseOK); }
- (void)timedOut:(NSTimer *)timer { stopModal(NSModalResponseCancel); }

/* The window: what changes, who asked; Keep is the default (Return),
   Use must be clicked. */
- (BOOL)askWithTitle:(NSString *)title message:(NSString *)message use:(NSString *)use keep:(NSString *)keep
{
    _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 460, 170) styleMask:NSWindowStyleMaskTitled
                                          backing:NSBackingStoreBuffered defer:NO];
    [_panel setLevel:NSModalPanelWindowLevel];
    [_panel setTitle:text(@"Default Application")];
    [_panel setReleasedWhenClosed:NO];
    NSView *content = [_panel contentView];
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(20, 96, 56, 56)];
    [icon setImage:[NSImage imageNamed:NSImageNameCaution]];
    [icon setImageScaling:NSImageScaleProportionallyUpOrDown];
    [content addSubview:icon];
    [content addSubview:label(title, NSMakeRect(92, 124, 350, 34), [NSFont boldSystemFontOfSize:13])];
    [content addSubview:label(message, NSMakeRect(92, 58, 350, 62), [NSFont systemFontOfSize:11])];
    NSButton *useButton = [NSButton buttonWithTitle:use target:self action:@selector(use:)];
    [useButton setFrame:NSMakeRect(92, 14, 170, 28)];
    [content addSubview:useButton];
    NSButton *keepButton = [NSButton buttonWithTitle:keep target:self action:@selector(keep:)];
    [keepButton setFrame:NSMakeRect(270, 14, 170, 28)];
    [keepButton setKeyEquivalent:@"\r"];
    [content addSubview:keepButton];
    [_panel center];
    [NSApp activateIgnoringOtherApps:YES];
    [_panel makeKeyAndOrderFront:nil];
    NSTimer *timer = [NSTimer timerWithTimeInterval:kAnswerTimeout target:self selector:@selector(timedOut:)
                                           userInfo:nil repeats:NO];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    NSModalResponse response = [NSApp runModalForWindow:_panel];
    [timer invalidate];
    [_panel orderOut:nil];
    return response == NSModalResponseOK;
}

@end

/* One request: checked, asked, made. */
static int64_t handle(xpc_object_t request, pid_t pid)
{
    const char *kindC = xpc_dictionary_get_string(request, "kind");
    const char *valueC = xpc_dictionary_get_string(request, "value");
    const char *appC = xpc_dictionary_get_string(request, "app");
    static time_t declinedAt = 0;
    static NSString *declinedRequester = nil;

    if (kindC == NULL || valueC == NULL || appC == NULL)
        return kDefaultAppInvalid;
    NSString *kind = @(kindC), *value = [@(valueC) lowercaseString], *appPath = @(appC);
    BOOL scheme = [kind isEqualToString:@"scheme"];

    /* Only what the system asks about: the web schemes and web pages. */
    if (scheme ? !([value isEqualToString:@"http"] || [value isEqualToString:@"https"])
               : !([kind isEqualToString:@"type"] && UTTypeConformsTo((__bridge CFStringRef)value, kUTTypeHTML)))
        return kDefaultAppInvalid;
    if (!scheme)
        value = @(valueC);
    if (![appPath isAbsolutePath] || ![[appPath pathExtension] isEqualToString:@"app"])
        return kDefaultAppInvalid;
    NSBundle *app = [NSBundle bundleWithPath:[appPath stringByStandardizingPath]];
    NSString *identifier = [app bundleIdentifier];
    if (identifier == nil || !opens(app, kind, value))
        return kDefaultAppInvalid;

    NSString *requesterPath = nil;
    NSString *requester = requesterName(pid, &requesterPath);
    if (requesterPath != nil && [requesterPath isEqualToString:declinedRequester] && time(NULL) - declinedAt < kDeclinedQuiet)
        return kDefaultAppDeclined;

    NSString *newName = bundleName(app), *oldName = currentName(kind, value);
    NSString *title = scheme ? [NSString stringWithFormat:text(@"“%@” wants to change your web browser."), requester]
                             : [NSString stringWithFormat:text(@"“%@” wants to change the application that opens web pages."), requester];
    NSString *what = scheme ? [NSString stringWithFormat:text(@"Links (%@) will open in “%@” instead of “%@”."), value, newName, oldName]
                            : [NSString stringWithFormat:text(@"Web pages (HTML files) will open in “%@” instead of “%@”."), newName, oldName];
    NSString *message = [NSString stringWithFormat:@"%@ %@", what,
        [NSString stringWithFormat:text(@"Nothing changes unless you choose it here. The request came from “%@”."), requester]];
    __block BOOL agreed = NO;

    dispatch_sync(dispatch_get_main_queue(), ^{
        agreed = [[[Question alloc] init] askWithTitle:title message:message
                                                   use:[NSString stringWithFormat:text(@"Use “%@”"), newName]
                                                  keep:[NSString stringWithFormat:text(@"Keep “%@”"), oldName]];
    });
    if (!agreed) {
        declinedAt = time(NULL);
        declinedRequester = requesterPath;
        os_log_info(OS_LOG_DEFAULT, "default application for %{public}s: kept (asked by %d)", valueC, pid);
        return kDefaultAppDeclined;
    }
    OSStatus status = scheme ?
        LSSetDefaultHandlerForURLScheme((__bridge CFStringRef)value, (__bridge CFStringRef)identifier) :
        LSSetDefaultRoleHandlerForContentType((__bridge CFStringRef)value, kLSRolesAll, (__bridge CFStringRef)identifier);
    os_log_info(OS_LOG_DEFAULT, "default application for %{public}s: %{public}s (%d)", valueC, [identifier UTF8String], (int)status);
    return status == noErr ? kDefaultAppChanged : kDefaultAppFailed;
}

static void serve(mach_port_t port)
{
    for (;;) @autoreleasepool {
        xpc_object_t request = NULL;
        mach_port_t replyPort = MACH_PORT_NULL;
        uint64_t id = 0;
        audit_token_t token;

        if (xpc_pipe_receive_request(port, &request, &replyPort, &id) != 0)
            continue;
        memset(&token, 0xff, sizeof(token));
        xpc_dictionary_get_audit_token(request, &token);
        int64_t status = handle(request, audit_token_to_pid(token));
        xpc_object_t reply = xpc_dictionary_create(NULL, NULL, 0);
        xpc_dictionary_set_int64(reply, "status", status);
        xpc_pipe_send_reply(reply, replyPort, id);
        xpc_release(reply);
        xpc_release(request);
    }
}

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        mach_port_t port = MACH_PORT_NULL;
        kern_return_t kr = bootstrap_check_in(bootstrap_port, kDefaultAppAgentService, &port);
        if (kr != KERN_SUCCESS) {
            os_log_error(OS_LOG_DEFAULT, "default application agent: no service (0x%x)", kr);
            return 1;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ serve(port); });
        [NSApp run];
    }
    (void)argc;
    (void)argv;
    return 0;
}
