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
 * outcome. Requests are answered one after another, so a second one, from
 * the same application or another, waits until the window that is open
 * has its answer, and changes neither its text nor its answer; an
 * application the user has just declined is not asked about again for a
 * while.
 *
 * The requests come from NSWorkspace and from LaunchServices'
 * LSSetDefaultHandlerForURLScheme and LSSetDefaultRoleHandlerForContentType
 * (LSOpen.c). The agent writes the choice itself (LSHandlerStore.h), not
 * through those calls, which would ask again. System Preferences, where
 * the user chooses the browser, is not asked again: its requests are
 * known by the kernel's record of the sender's code signature (a valid
 * platform binary of the static trust cache, signing identifier
 * org.minkar.systempreferences, never debugged), which no other
 * application can claim.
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
#include "SystemPromptText.h"
#include "../../../Frameworks/CoreServices/LaunchServices/LSHandlerStore.h"

extern int xpc_pipe_receive_request(mach_port_t, xpc_object_t *, mach_port_t *, uint64_t *);
extern int xpc_pipe_send_reply(xpc_object_t, mach_port_t, uint64_t);
extern pid_t audit_token_to_pid(audit_token_t token);
extern int csops_audittoken(pid_t pid, unsigned int ops, void *useraddr, size_t usersize, audit_token_t *token);

/* The kernel's code signing operations and flags (the tree's
   bsd/sys/codesign.h and osfmk/kern/cs_blobs.h). */
#define CS_OPS_STATUS		0
#define CS_OPS_IDENTITY		11
#define CS_VALID		0x00000001
#define CS_PLATFORM_BINARY	0x04000000
#define CS_DEBUGGED		0x10000000

/* System Preferences' signing identifier (its CFBundleIdentifier). */
#define kSystemPreferencesID	"org.minkar.systempreferences"

#define text(s) NSLocalizedString(s, nil)

/* How long the question waits for an answer, and how long an application
   just declined is not asked about again (Minkar's own). */
static const NSTimeInterval kAnswerTimeout = 60;
static const time_t kDeclinedQuiet = 10;

/* An application bundle's name as the user knows it, clean
   (SystemPromptText.h), or nil. */
static NSString *bundleName(NSBundle *bundle)
{
    return SPTCleanText([bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"], SPT_MAX_CHARACTERS) ?:
           SPTCleanText([bundle objectForInfoDictionaryKey:@"CFBundleName"], SPT_MAX_CHARACTERS) ?:
           SPTCleanText([[[bundle bundlePath] lastPathComponent] stringByDeletingPathExtension], SPT_MAX_CHARACTERS);
}

/* The process that asked, as the user knows it: its bundle's name, else
   its file's; and its path, to tell one application from another. */
static NSString *requesterName(pid_t pid, NSString **path)
{
    char buffer[PROC_PIDPATHINFO_MAXSIZE] = "";
    NSString *bundlePath = nil, *name;

    *path = nil;
    if (pid <= 0 || proc_pidpath(pid, buffer, sizeof(buffer)) <= 0)
        return text(@"An application");
    NSString *p = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:buffer length:strlen(buffer)];
    name = SPTNameForPath(p, &bundlePath);
    *path = bundlePath ?: p;
    return name ?: text(@"An application");
}

/* Whether the sender is System Preferences, by the kernel's record of its
   code signature (not by its name or path, which a copy could have). */
static BOOL isSystemPreferences(audit_token_t token)
{
    pid_t pid = audit_token_to_pid(token);
    uint32_t flags = 0;
    struct { uint8_t header[8]; char identity[256]; } blob;

    if (pid <= 0 || csops_audittoken(pid, CS_OPS_STATUS, &flags, sizeof(flags), &token) != 0)
        return NO;
    if ((flags & (CS_VALID | CS_PLATFORM_BINARY)) != (CS_VALID | CS_PLATFORM_BINARY) || (flags & CS_DEBUGGED))
        return NO;
    memset(&blob, 0, sizeof(blob));
    if (csops_audittoken(pid, CS_OPS_IDENTITY, &blob, sizeof(blob), &token) != 0)
        return NO;
    blob.identity[sizeof(blob.identity) - 1] = '\0';
    return strcmp(blob.identity, kSystemPreferencesID) == 0;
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
            name = SPTCleanText((__bridge NSString *)identifier, SPT_MAX_CHARACTERS);
        name = [name copy];
        CFRelease(identifier);
    }
    return name ?: text(@"no application");
}

/* The window's fonts, and how wide a name may be in each place (Minkar's
   own measures: the labels are 350 points wide, the buttons 170). */
#define kTitleFont	[NSFont boldSystemFontOfSize:13]
#define kMessageFont	[NSFont systemFontOfSize:11]
#define kButtonFont	[NSFont systemFontOfSize:13]
static const CGFloat kNameWidth = 200, kButtonNameWidth = 110;

/* The choice written, as LaunchServices keeps it (LSHandlerStore.h):
   noErr, or kLSDataErr when it could not be saved. */
static OSStatus saveChoice(BOOL scheme, NSString *value, NSString *identifier)
{
    return LSHandlerStoreSet(scheme ? kLSHandlerStoreSchemeKey : kLSHandlerStoreTypeKey, (__bridge CFStringRef)value,
                             (__bridge CFStringRef)identifier) == 0 ? noErr : kLSDataErr;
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
    NSTextField *titleLabel = label(title, NSMakeRect(92, 124, 350, 34), kTitleFont);
    NSTextField *messageLabel = label(message, NSMakeRect(92, 58, 350, 62), kMessageFont);
    [content addSubview:titleLabel];
    [content addSubview:messageLabel];
    NSButton *useButton = [NSButton buttonWithTitle:use target:self action:@selector(use:)];
    [useButton setFrame:NSMakeRect(92, 14, 170, 28)];
    [content addSubview:useButton];
    NSButton *keepButton = [NSButton buttonWithTitle:keep target:self action:@selector(keep:)];
    [keepButton setFrame:NSMakeRect(270, 14, 170, 28)];
    [keepButton setKeyEquivalent:@"\r"];
    [content addSubview:keepButton];
    /* However long the text, it does not reach the buttons. */
    SPTGrowLabels(_panel, @[ messageLabel, titleLabel ]);
    if (!SPTUserInputOnly(_panel))
        return NO;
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
static int64_t handle(xpc_object_t request, audit_token_t token)
{
    pid_t pid = audit_token_to_pid(token);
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

    /* The user's own choice in System Preferences: made, not asked again. */
    if (isSystemPreferences(token)) {
        OSStatus status = saveChoice(scheme, value, identifier);
        os_log_info(OS_LOG_DEFAULT, "default application for %{public}s: %{public}s, chosen in System Preferences (%d)",
                    valueC, [identifier UTF8String], (int)status);
        return status == noErr ? kDefaultAppChanged : kDefaultAppFailed;
    }

    NSString *requesterPath = nil;
    NSString *requester = requesterName(pid, &requesterPath);
    if (requesterPath != nil && [requesterPath isEqualToString:declinedRequester] && time(NULL) - declinedAt < kDeclinedQuiet)
        return kDefaultAppDeclined;

    NSString *newName = bundleName(app) ?: text(@"An application"), *oldName = currentName(kind, value);
    __block BOOL agreed = NO;

    /* The texts are made here, for this request only, and the window is
       its own: one that waits behind it cannot change them. */
    dispatch_sync(dispatch_get_main_queue(), ^{
        NSString *who = SPTFitWidth(requester, kTitleFont, kNameWidth);
        NSString *title = scheme ? [NSString stringWithFormat:text(@"“%@” wants to change your web browser."), who]
                                 : [NSString stringWithFormat:text(@"“%@” wants to change the application that opens web pages."), who];
        NSString *newText = SPTFitWidth(newName, kMessageFont, kNameWidth), *oldText = SPTFitWidth(oldName, kMessageFont, kNameWidth);
        NSString *what = scheme ? [NSString stringWithFormat:text(@"Links (%@) will open in “%@” instead of “%@”."), value, newText, oldText]
                                : [NSString stringWithFormat:text(@"Web pages (HTML files) will open in “%@” instead of “%@”."), newText, oldText];
        NSString *message = [NSString stringWithFormat:@"%@ %@", what,
            [NSString stringWithFormat:text(@"Nothing changes unless you choose it here. The request came from “%@”."),
                SPTFitWidth(requester, kMessageFont, kNameWidth)]];
        agreed = [[[Question alloc] init] askWithTitle:title message:message
                                                   use:[NSString stringWithFormat:text(@"Use “%@”"), SPTFitWidth(newName, kButtonFont, kButtonNameWidth)]
                                                  keep:[NSString stringWithFormat:text(@"Keep “%@”"), SPTFitWidth(oldName, kButtonFont, kButtonNameWidth)]];
    });
    if (!agreed) {
        declinedAt = time(NULL);
        declinedRequester = requesterPath;
        os_log_info(OS_LOG_DEFAULT, "default application for %{public}s: kept (asked by %d)", valueC, pid);
        return kDefaultAppDeclined;
    }
    /* Written here: LaunchServices' own calls would ask again. */
    OSStatus status = saveChoice(scheme, value, identifier);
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
        int64_t status = handle(request, token);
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
