/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Keychain Agent (ADR 0009), in the user's session, with two questions:
 *
 * - When an application needs the user's keychain and it is locked, as
 *   after an automatic login, Security asks this agent, and it asks the
 *   user for the login password. The password goes to keychaind and nowhere
 *   else; the application only learns whether the keychain was unlocked,
 *   and asks keychaind again.
 *
 * - When an application asks for the secret of another application's item,
 *   or of an item whose access control asks for the user, keychaind gives
 *   it a ticket and Security brings the ticket here (op "access",
 *   KeychainItem.h). The agent asks keychaind what to ask, asks the user
 *   (Deny, the default; Allow; Always Allow, only for another application's
 *   item and an application with a valid signature; and the login password
 *   when the access control needs it) and tells keychaind the answer, which
 *   keychaind checks and keeps. The agent never has the secret, and the
 *   application only learns that the user was asked. Without an answer in a
 *   minute, when the application quits, or when the item changes or goes,
 *   the answer is Deny.
 *
 * One question at a time: applications that ask meanwhile wait, and their
 * windows keep their own text and answer. An application the user has just
 * denied is not asked again for a while, and one is asked at most a few
 * times a minute. The application's name, the item's and the application's
 * prompt are shown as clean, short text (../launchservicesd/SystemPromptText.h),
 * and the window takes only the user's own input (SPTUserInputOnly).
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

/* Minkar's own: how long a question waits for the user, how long an
   application just denied is not asked again, and how many questions an
   application is asked in a minute. */
static const NSTimeInterval kAnswerTimeout = 60;
static const time_t kDeniedQuiet = 10;
static const unsigned kQuestionsPerMinute = 3;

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

/* The modal loop waits for an event: one is posted after stopping it, or
   a timer's stop would only take effect at the next click or key. */
static void stopModal(NSWindow *panel, NSModalResponse response)
{
    if ([NSApp modalWindow] != panel)
        return;
    [NSApp stopModalWithCode:response];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                       timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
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

/* ---- Another application's item, or an item that asks for the user ---- */

/* keychaind's answer about a ticket (KeychainItem.h): question, or answer
   with a choice and, when needed, the password. */
static int64_t askTicket(const char *op, uint64_t ticket, audit_token_t token, int64_t choice, const char *password,
                         xpc_object_t *info)
{
    xpc_pipe_t pipe = xpc_pipe_create(KEYCHAIND_SERVICE, XPC_PIPE_PRIVILEGED);
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply = NULL;
    int64_t status = -1;

    if (info != NULL)
        *info = NULL;
    xpc_dictionary_set_string(request, "op", op);
    xpc_dictionary_set_uint64(request, "ticket", ticket);
    xpc_dictionary_set_data(request, "for", &token, sizeof(token));
    if (strcmp(op, "answer") == 0)
        xpc_dictionary_set_int64(request, "choice", choice);
    if (password != NULL)
        xpc_dictionary_set_string(request, "password", password);
    if (pipe != NULL && xpc_pipe_routine(pipe, request, &reply) == 0 && reply != NULL) {
        status = xpc_dictionary_get_int64(reply, "status");
        if (info != NULL && status == 0)
            *info = reply;
        else
            xpc_release(reply);
    }
    if (pipe != NULL)
        xpc_release(pipe);
    xpc_release(request);
    return status;
}

static NSString *infoText(xpc_object_t info, const char *key, NSUInteger limit)
{
    const char *text = xpc_dictionary_get_string(info, key);
    return text != NULL ? SPTCleanText(@(text), limit) : nil;
}

/* The item as the user knows it: its label, else its service or server,
   else its account; clean. */
static NSString *itemName(xpc_object_t info)
{
    return infoText(info, "label", SPT_MAX_CHARACTERS) ?: infoText(info, "service", SPT_MAX_CHARACTERS) ?:
           infoText(info, "server", SPT_MAX_CHARACTERS) ?: infoText(info, "account", SPT_MAX_CHARACTERS) ?:
           text(@"an item");
}

@interface AccessWindow : NSObject
@end

@implementation AccessWindow {
    NSPanel *_panel;
    NSTextField *_error;
    NSSecureTextField *_password;
    uint64_t _ticket;
    audit_token_t _token;
    BOOL _answered, _allowed;
}

- (void)answer:(int64_t)choice
{
    const char *password = _password != nil && choice != KEYCHAIN_DENY ? [[_password stringValue] UTF8String] : NULL;
    int64_t status = askTicket("answer", _ticket, _token, choice, password, NULL);
    [_password setStringValue:@""];
    if (status == -25293 /* errSecAuthFailed */ && choice != KEYCHAIN_DENY && _password != nil) {
        [_error setStringValue:text(@"The password is incorrect.")];
        SPTGrowLabels(_panel, @[ _error ]);
        [_panel makeFirstResponder:_password];
        return;
    }
    if (status != 0)
        os_log_info(OS_LOG_DEFAULT, "keychain agent: answer not taken (%lld)", status);
    _answered = YES;
    _allowed = status == 0 && choice != KEYCHAIN_DENY;
    stopModal(_panel, NSModalResponseStop);
}

- (void)deny:(id)sender { [self answer:KEYCHAIN_DENY]; }
- (void)allow:(id)sender { [self answer:KEYCHAIN_ALLOW]; }
- (void)always:(id)sender { [self answer:KEYCHAIN_ALWAYS]; }
- (void)timedOut:(NSTimer *)timer { [self answer:KEYCHAIN_DENY]; }

/* While the window is up: the application still runs and the item is as
   it was, which keychaind checks; otherwise there is nothing to answer. */
- (void)check:(NSTimer *)timer
{
    if (askTicket("question", _ticket, _token, 0, NULL, NULL) != 0) {
        os_log_info(OS_LOG_DEFAULT, "keychain agent: the question is over (the application quit, or the item changed)");
        _answered = YES;
        stopModal(_panel, NSModalResponseStop);
    }
}

/* Whether the user allowed it. */
- (BOOL)askFor:(NSString *)application ticket:(uint64_t)ticket token:(audit_token_t)token info:(xpc_object_t)info
{
    BOOL password = xpc_dictionary_get_bool(info, "password"), other = xpc_dictionary_get_bool(info, "other");
    BOOL always = xpc_dictionary_get_bool(info, "always");
    NSString *prompt = infoText(info, "prompt", SPT_MAX_PROMPT);
    NSFont *titleFont = [NSFont boldSystemFontOfSize:13], *small = [NSFont systemFontOfSize:11];
    CGFloat height = password ? 216 : 176;

    _ticket = ticket;
    _token = token;
    _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 460, height) styleMask:NSWindowStyleMaskTitled
                                          backing:NSBackingStoreBuffered defer:NO];
    [_panel setLevel:NSModalPanelWindowLevel];
    [_panel setTitle:@""];
    [_panel setReleasedWhenClosed:NO];
    NSView *content = [_panel contentView];
    NSImageView *lock = [[NSImageView alloc] initWithFrame:NSMakeRect(20, height - 76, 56, 56)];
    [lock setImage:[NSImage imageNamed:NSImageNameLockLockedTemplate] ?: [NSImage imageNamed:NSImageNameCaution]];
    [lock setImageScaling:NSImageScaleProportionallyUpOrDown];
    [lock setContentTintColor:[NSColor labelColor]];
    [content addSubview:lock];

    NSString *who = SPTFitWidth(application, titleFont, 150), *what = SPTFitWidth(itemName(info), titleFont, 150);
    NSTextField *title = label([NSString stringWithFormat:text(@"“%@” wants to use “%@” from your keychain."), who, what],
                               NSMakeRect(92, height - 56, 350, 36), titleFont);
    [content addSubview:title];
    NSMutableArray *lines = [NSMutableArray array];
    if (other)
        [lines addObject:text(@"Another application saved this item.")];
    if (prompt != nil)
        [lines addObject:[NSString stringWithFormat:text(@"The application says: “%@”"), prompt]];
    [lines addObject:password ? text(@"Enter your login password to allow it.") : text(@"Do you want to allow it?")];
    NSTextField *message = label([lines componentsJoinedByString:@" "], NSMakeRect(92, height - 102, 350, 42), small);
    [content addSubview:message];
    _error = label(@"", NSMakeRect(92, 50, 350, 16), small);
    [_error setTextColor:[NSColor systemRedColor]];
    [content addSubview:_error];
    if (password) {
        NSTextField *name = label(text(@"Password:"), NSMakeRect(60, 76, 120, 18), [NSFont systemFontOfSize:12]);
        [name setAlignment:NSTextAlignmentRight];
        [content addSubview:name];
        _password = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(184, 74, 256, 22)];
        [content addSubview:_password];
    }
    /* Deny is the default (Return); Allow and Always Allow must be clicked. */
    NSButton *deny = [NSButton buttonWithTitle:text(@"Deny") target:self action:@selector(deny:)];
    [deny setFrame:NSMakeRect(232, 14, 100, 28)];
    [deny setKeyEquivalent:@"\r"];
    [content addSubview:deny];
    NSButton *allow = [NSButton buttonWithTitle:text(@"Allow") target:self action:@selector(allow:)];
    [allow setFrame:NSMakeRect(340, 14, 100, 28)];
    [content addSubview:allow];
    if (always) {
        NSButton *forGood = [NSButton buttonWithTitle:text(@"Always Allow") target:self action:@selector(always:)];
        [forGood setFrame:NSMakeRect(92, 14, 132, 28)];
        [content addSubview:forGood];
    }
    if (_password != nil)
        [_panel setInitialFirstResponder:_password];
    SPTGrowLabels(_panel, @[ message, title ]);
    if (!SPTUserInputOnly(_panel)) {
        [self answer:KEYCHAIN_DENY];
        return NO;
    }
    [NSApp activateIgnoringOtherApps:YES];
    [_panel makeKeyAndOrderFront:nil];
    if (_password != nil)
        [_panel makeFirstResponder:_password];
    NSTimer *timeout = [NSTimer timerWithTimeInterval:kAnswerTimeout target:self selector:@selector(timedOut:)
                                             userInfo:nil repeats:NO];
    NSTimer *check = [NSTimer timerWithTimeInterval:1 target:self selector:@selector(check:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timeout forMode:NSModalPanelRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:check forMode:NSModalPanelRunLoopMode];
    [NSApp runModalForWindow:_panel];
    [timeout invalidate];
    [check invalidate];
    [_panel orderOut:nil];
    if (!_answered)
        (void)askTicket("answer", _ticket, _token, KEYCHAIN_DENY, NULL, NULL);
    return _allowed;
}

@end

/* An application's questions: by its executable's path, which keychaind's
   ticket ties to the process the kernel names. */
static NSMutableDictionary<NSString *, NSMutableArray<NSDate *> *> *gAsked;
static NSMutableDictionary<NSString *, NSDate *> *gDenied;

static void access_(xpc_object_t request, audit_token_t token)
{
    uint64_t ticket = xpc_dictionary_get_uint64(request, "ticket");
    pid_t pid = audit_token_to_pid(token);
    char path[PROC_PIDPATHINFO_MAXSIZE] = "";
    xpc_object_t info = NULL;

    if (ticket == 0 || askTicket("question", ticket, token, 0, NULL, &info) != 0)
        return;
    NSString *who = pid > 0 && proc_pidpath(pid, path, sizeof(path)) > 0 ? @(path) : @"";
    NSDate *now = [NSDate date];
    if (gAsked == nil) {
        gAsked = [NSMutableDictionary dictionary];
        gDenied = [NSMutableDictionary dictionary];
    }
    NSMutableArray<NSDate *> *asked = gAsked[who] ?: [NSMutableArray array];
    gAsked[who] = asked;
    [asked filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDate *d, NSDictionary *b) {
        return [now timeIntervalSinceDate:d] < 60;
    }]];
    /* Many questions are not many windows. */
    if ((gDenied[who] != nil && [now timeIntervalSinceDate:gDenied[who]] < kDeniedQuiet) ||
        [asked count] >= kQuestionsPerMinute) {
        os_log_info(OS_LOG_DEFAULT, "keychain agent: process %d not asked about again so soon", pid);
        (void)askTicket("answer", ticket, token, KEYCHAIN_DENY, NULL, NULL);
        xpc_release(info);
        return;
    }
    [asked addObject:now];
    NSString *application = nameOf(pid);
    __block BOOL allowed = NO;
    dispatch_sync(dispatch_get_main_queue(), ^{
        allowed = [[[AccessWindow alloc] init] askFor:application ticket:ticket token:token info:info];
    });
    xpc_release(info);
    /* Denied: the application is not asked about again for a while. */
    if (!allowed)
        gDenied[who] = [NSDate date];
}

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
        const char *op = xpc_dictionary_get_string(request, "op");
        if (op != NULL && strcmp(op, "access") == 0) {
            access_(request, token);
            xpc_object_t reply = xpc_dictionary_create(NULL, NULL, 0);
            xpc_dictionary_set_bool(reply, "asked", true);
            xpc_pipe_send_reply(reply, replyPort, id);
            xpc_release(reply);
            xpc_release(request);
            continue;
        }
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
