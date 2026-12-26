/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Keychain Agent (ADR 0009): when an application needs the user's keychain
 * and it is locked, as after an automatic login, Security asks this agent,
 * in the user's session, and it asks the user for the login password. The
 * password goes to keychaind and nowhere else; the application only learns
 * whether the keychain was unlocked, and asks keychaind again. Applications
 * that ask at the same time wait for the one window, which keeps its text
 * and its answer. The application's name is shown as clean, short text
 * (../launchservicesd/SystemPromptText.h).
 */

#import <AppKit/AppKit.h>
#include <libproc.h>
#include <os/log.h>
#include <servers/bootstrap.h>
#include <time.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "KeychainItem.h"
#include "../launchservicesd/SystemPromptText.h"

extern int xpc_pipe_receive_request(mach_port_t, xpc_object_t *, mach_port_t *, uint64_t *);
extern int xpc_pipe_send_reply(xpc_object_t, mach_port_t, uint64_t);
extern pid_t audit_token_to_pid(audit_token_t token);

#define text(s) NSLocalizedString(s, nil)

static int64_t askService(const char *op, const char *password, int64_t *state)
{
    xpc_pipe_t pipe = xpc_pipe_create(KEYCHAIND_SERVICE, XPC_PIPE_PRIVILEGED);
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply = NULL;
    int64_t status = -1;

    xpc_dictionary_set_string(request, "op", op);
    if (password != NULL)
        xpc_dictionary_set_string(request, "password", password);
    if (pipe != NULL && xpc_pipe_routine(pipe, request, &reply) == 0 && reply != NULL) {
        status = xpc_dictionary_get_int64(reply, "status");
        if (state != NULL)
            *state = xpc_dictionary_get_int64(reply, "state");
        xpc_release(reply);
    }
    if (pipe != NULL)
        xpc_release(pipe);
    xpc_release(request);
    return status;
}

static BOOL isUnlocked(void)
{
    int64_t state = KEYCHAIN_NONE;
    return askService("state", NULL, &state) == 0 && state == KEYCHAIN_UNLOCKED;
}

/* The application as the user knows it: its bundle's name, else its
   file's; clean. */
static NSString *nameOf(pid_t pid)
{
    char path[PROC_PIDPATHINFO_MAXSIZE] = "";
    if (pid <= 0 || proc_pidpath(pid, path, sizeof(path)) <= 0)
        return text(@"An application");
    NSString *p = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:path length:strlen(path)];
    return SPTNameForPath(p, NULL) ?: text(@"An application");
}

@interface UnlockWindow : NSObject
@end

@implementation UnlockWindow {
    NSPanel *_panel;
    NSTextField *_message;
    NSSecureTextField *_password;
    BOOL _unlocked;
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

/* Only this window's own session is stopped. */
- (void)cancel:(id)sender
{
    if ([NSApp modalWindow] == _panel)
        [NSApp stopModalWithCode:NSModalResponseCancel];
}

- (void)unlock:(id)sender
{
    int64_t status = askService("unlock", [[_password stringValue] UTF8String], NULL);
    [_password setStringValue:@""];
    if (status == 0) {
        _unlocked = YES;
        if ([NSApp modalWindow] == _panel)
            [NSApp stopModalWithCode:NSModalResponseOK];
        return;
    }
    os_log_info(OS_LOG_DEFAULT, "keychain agent: not unlocked (%lld)", status);
    [_message setStringValue:status == -25293 /* errSecAuthFailed */ ?
        [NSString stringWithFormat:@"%@ %@", text(@"The password is incorrect."),
            text(@"If an administrator changed your password, enter the one before.")] :
        text(@"Your keychain could not be opened.")];
    [_message setTextColor:[NSColor systemRedColor]];
    SPTGrowLabels(_panel, @[ _message ]);
    [_panel makeFirstResponder:_password];
}

- (BOOL)askFor:(NSString *)application
{
    _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 440, 186) styleMask:NSWindowStyleMaskTitled
                                          backing:NSBackingStoreBuffered defer:NO];
    [_panel setLevel:NSModalPanelWindowLevel];
    [_panel setTitle:@""];
    [_panel setReleasedWhenClosed:NO];
    NSView *content = [_panel contentView];
    NSImageView *lock = [[NSImageView alloc] initWithFrame:NSMakeRect(20, 106, 56, 56)];
    [lock setImage:[NSImage imageNamed:NSImageNameLockLockedTemplate] ?: [NSImage imageNamed:NSImageNameCaution]];
    [lock setImageScaling:NSImageScaleProportionallyUpOrDown];
    /* A template image: in the label color, so it shows in the dark appearance too. */
    [lock setContentTintColor:[NSColor labelColor]];
    [content addSubview:lock];
    NSFont *titleFont = [NSFont boldSystemFontOfSize:13];
    NSTextField *title = label([NSString stringWithFormat:text(@"%@ wants to use your keychain."),
                                   SPTFitWidth(application, titleFont, 200)],
                               NSMakeRect(92, 140, 330, 20), titleFont);
    [content addSubview:title];
    _message = label(text(@"Your keychain is locked. Enter your login password to unlock it."), NSMakeRect(92, 98, 330, 36),
                     [NSFont systemFontOfSize:11]);
    [content addSubview:_message];
    NSTextField *name = label(text(@"Password:"), NSMakeRect(60, 64, 120, 18), [NSFont systemFontOfSize:12]);
    [name setAlignment:NSTextAlignmentRight];
    [content addSubview:name];
    _password = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(184, 62, 236, 22)];
    [content addSubview:_password];
    NSButton *cancel = [NSButton buttonWithTitle:text(@"Cancel") target:self action:@selector(cancel:)];
    [cancel setFrame:NSMakeRect(202, 16, 92, 28)];
    [cancel setKeyEquivalent:@"\033"];
    [content addSubview:cancel];
    NSButton *ok = [NSButton buttonWithTitle:text(@"Unlock") target:self action:@selector(unlock:)];
    [ok setFrame:NSMakeRect(298, 16, 122, 28)];
    [ok setKeyEquivalent:@"\r"];
    [content addSubview:ok];
    [_panel setInitialFirstResponder:_password];
    /* However long the text, it does not reach the field and buttons. */
    SPTGrowLabels(_panel, @[ _message, title ]);
    if (!SPTUserInputOnly(_panel))
        return NO;
    [NSApp activateIgnoringOtherApps:YES];
    [_panel makeKeyAndOrderFront:nil];
    [_panel makeFirstResponder:_password];
    [NSApp runModalForWindow:_panel];
    [_panel orderOut:nil];
    return _unlocked;
}

@end

/* One request after another: who asked while the window was up finds the
   keychain unlocked, or, when the user has just cancelled, is not a reason
   to ask again at once. */
static void serve(mach_port_t port)
{
    time_t cancelled = 0;
    for (;;) @autoreleasepool {
        xpc_object_t request = NULL;
        mach_port_t replyPort = MACH_PORT_NULL;
        uint64_t id = 0;
        audit_token_t token;
        __block BOOL unlocked;

        if (xpc_pipe_receive_request(port, &request, &replyPort, &id) != 0)
            continue;
        memset(&token, 0xff, sizeof(token));
        xpc_dictionary_get_audit_token(request, &token);
        unlocked = isUnlocked();
        if (!unlocked && time(NULL) - cancelled >= 5) {
            NSString *application = nameOf(audit_token_to_pid(token));
            dispatch_sync(dispatch_get_main_queue(), ^{
                unlocked = [[[UnlockWindow alloc] init] askFor:application];
            });
            cancelled = unlocked ? 0 : time(NULL);
        }
        xpc_object_t reply = xpc_dictionary_create(NULL, NULL, 0);
        xpc_dictionary_set_bool(reply, "unlocked", unlocked);
        xpc_pipe_send_reply(reply, replyPort, id);
        xpc_release(reply);
        xpc_release(request);
    }
}

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        mach_port_t port = MACH_PORT_NULL;
        kern_return_t kr = bootstrap_check_in(bootstrap_port, KEYCHAIN_AGENT_SERVICE, &port);
        if (kr != KERN_SUCCESS) {
            os_log_error(OS_LOG_DEFAULT, "keychain agent: no service (0x%x)", kr);
            return 1;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ serve(port); });
        [NSApp run];
    }
    return 0;
}
