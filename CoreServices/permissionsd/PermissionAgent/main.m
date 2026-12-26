/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Permission Agent (ADR 0010), in the user's session: it asks the user
 * whether an application may show notifications or use the microphone.
 *
 * An application that wants to know gets a ticket from permissionsd and
 * brings it here (op "ask", ../Permissions.h). The agent asks permissionsd
 * what to ask, by the ticket and the audit token of the application that
 * brought it, shows the window and tells permissionsd the answer, which
 * permissionsd checks and keeps; the application then asks permissionsd
 * again. The agent's reply says nothing.
 *
 * The window: Don't Allow is the default (Return), Allow must be clicked.
 * Without an answer in a minute, when the application quits, or when the
 * question is decided meanwhile (System Preferences), there is no answer
 * and nothing is kept. The window takes only the user's own input
 * (SPTUserInputOnly); the application's name and its usage description
 * are shown as clean, short text, in quotes, as the application's own
 * (../../launchservicesd/SystemPromptText.h). An application that asks for
 * the microphone without a usage description (NSMicrophoneUsageDescription)
 * is not asked about. One question at a time: applications that ask
 * meanwhile wait; an application the user has just turned down is not
 * asked again for a while, and one is asked at most a few times a minute.
 */

#import <AppKit/AppKit.h>
#include <libproc.h>
#include <os/log.h>
#include <servers/bootstrap.h>
#include <time.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "../Permissions.h"
#include "../../launchservicesd/SystemPromptText.h"

extern pid_t audit_token_to_pid(audit_token_t token);

#define text(s) NSLocalizedString(s, nil)

/* Minkar's own: how long a question waits for the user, how long an
   application just turned down is not asked again, and how many questions
   an application is asked in a minute. */
static const NSTimeInterval kAnswerTimeout = 60;
static const NSTimeInterval kDeniedQuiet = 10;
static const NSUInteger kQuestionsPerMinute = 3;

/* permissionsd's answer about a ticket: "question", or "answer" with a
   choice. */
static int64_t askTicket(const char *op, uint64_t ticket, audit_token_t token, int64_t choice, xpc_object_t *info)
{
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply;
    int64_t status = -1;

    if (info != NULL)
        *info = NULL;
    xpc_dictionary_set_string(request, "op", op);
    xpc_dictionary_set_uint64(request, "ticket", ticket);
    xpc_dictionary_set_data(request, "for", &token, sizeof(token));
    if (strcmp(op, "answer") == 0)
        xpc_dictionary_set_int64(request, "choice", choice);
    reply = permission_ask_service(request);
    if (reply != NULL) {
        status = xpc_dictionary_get_int64(reply, "status");
        if (info != NULL && status == 0)
            *info = reply;
        else
            xpc_release(reply);
    }
    xpc_release(request);
    return status;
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

/* The modal loop waits for an event: one is posted after stopping it, or a
   timer's stop would only take effect at the next click or key. */
static void stopModal(NSWindow *panel)
{
    if ([NSApp modalWindow] != panel)
        return;
    [NSApp stopModalWithCode:NSModalResponseStop];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                       timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
}

@interface QuestionWindow : NSObject
@end

@implementation QuestionWindow {
    NSPanel *_panel;
    uint64_t _ticket;
    audit_token_t _token;
    int64_t _choice;
}

- (void)finish:(int64_t)choice
{
    _choice = choice;
    stopModal(_panel);
}

- (void)deny:(id)sender { [self finish:PERMISSION_DENIED]; }
- (void)allow:(id)sender { [self finish:PERMISSION_ALLOWED]; }
- (void)timedOut:(NSTimer *)timer { [self finish:PERMISSION_NOT_ASKED]; }

/* While the window is up: the application still runs and nothing decided
   the question meanwhile, which permissionsd checks. */
- (void)check:(NSTimer *)timer
{
    if (askTicket("question", _ticket, _token, 0, NULL) != 0) {
        os_log_info(OS_LOG_DEFAULT, "permission agent: the question is over (the application quit, or it was decided)");
        [self finish:PERMISSION_NOT_ASKED];
    }
}

/* PERMISSION_ALLOWED, PERMISSION_DENIED, or PERMISSION_NOT_ASKED when the
   user did not answer. */
- (int64_t)askFor:(NSString *)application icon:(NSImage *)icon microphone:(BOOL)microphone
           purpose:(NSString *)purpose ticket:(uint64_t)ticket token:(audit_token_t)token
{
    NSFont *titleFont = [NSFont boldSystemFontOfSize:13], *small = [NSFont systemFontOfSize:11];
    const CGFloat width = 460, height = 168;

    _ticket = ticket;
    _token = token;
    _choice = PERMISSION_NOT_ASKED;
    _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, width, height) styleMask:NSWindowStyleMaskTitled
                                          backing:NSBackingStoreBuffered defer:NO];
    [_panel setLevel:NSModalPanelWindowLevel];
    [_panel setTitle:@""];
    [_panel setReleasedWhenClosed:NO];
    NSView *content = [_panel contentView];
    NSImageView *image = [[NSImageView alloc] initWithFrame:NSMakeRect(20, height - 76, 56, 56)];
    [image setImage:icon ?: [NSImage imageNamed:NSImageNameCaution]];
    [image setImageScaling:NSImageScaleProportionallyUpOrDown];
    [content addSubview:image];

    NSString *who = SPTFitWidth(application, titleFont, 200);
    NSString *title = microphone ? [NSString stringWithFormat:text(@"“%@” would like to use the microphone."), who]
                                 : [NSString stringWithFormat:text(@"“%@” would like to send you notifications."), who];
    NSTextField *titleField = label(title, NSMakeRect(92, height - 56, 350, 36), titleFont);
    [content addSubview:titleField];
    NSMutableArray *lines = [NSMutableArray array];
    if (microphone)
        [lines addObject:[NSString stringWithFormat:text(@"The application says: “%@”"), purpose]];
    else
        [lines addObject:text(@"Notifications may include alerts, sounds and badges.")];
    [lines addObject:text(@"You can change this in System Preferences, Applications, Permissions.")];
    NSTextField *message = label([lines componentsJoinedByString:@" "], NSMakeRect(92, 56, 350, 44), small);
    [content addSubview:message];

    /* Don't Allow is the default (Return); Allow must be clicked. */
    NSButton *deny = [NSButton buttonWithTitle:text(@"Don't Allow") target:self action:@selector(deny:)];
    [deny setFrame:NSMakeRect(220, 14, 112, 28)];
    [deny setKeyEquivalent:@"\r"];
    [content addSubview:deny];
    NSButton *allow = [NSButton buttonWithTitle:text(@"Allow") target:self action:@selector(allow:)];
    [allow setFrame:NSMakeRect(340, 14, 100, 28)];
    [content addSubview:allow];
    /* However long the text, it does not reach the buttons. */
    SPTGrowLabels(_panel, @[ message, titleField ]);
    if (!SPTUserInputOnly(_panel))
        return PERMISSION_NOT_ASKED;
    [NSApp activateIgnoringOtherApps:YES];
    [_panel makeKeyAndOrderFront:nil];
    [_panel makeFirstResponder:deny];
    NSTimer *timeout = [NSTimer timerWithTimeInterval:kAnswerTimeout target:self selector:@selector(timedOut:)
                                             userInfo:nil repeats:NO];
    NSTimer *check = [NSTimer timerWithTimeInterval:1 target:self selector:@selector(check:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timeout forMode:NSModalPanelRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:check forMode:NSModalPanelRunLoopMode];
    [NSApp runModalForWindow:_panel];
    [timeout invalidate];
    [check invalidate];
    [_panel orderOut:nil];
    return _choice;
}

@end

/* An application's questions, by its executable's path (which permissionsd
   gives from the kernel's record of the process). */
static NSMutableDictionary<NSString *, NSMutableArray<NSDate *> *> *gAsked;
static NSMutableDictionary<NSString *, NSDate *> *gTurnedDown;

static void ask(xpc_object_t request, audit_token_t token)
{
    uint64_t ticket = xpc_dictionary_get_uint64(request, "ticket");
    xpc_object_t info = NULL;

    if (ticket == 0 || askTicket("question", ticket, token, 0, &info) != 0)
        return;
    const char *service = xpc_dictionary_get_string(info, "service");
    const char *pathBytes = xpc_dictionary_get_string(info, "path");
    BOOL microphone = service != NULL && strcmp(service, PERMISSION_MICROPHONE) == 0;
    NSString *path = pathBytes != NULL ? [[NSFileManager defaultManager]
                                             stringWithFileSystemRepresentation:pathBytes length:strlen(pathBytes)] : @"";
    xpc_release(info);

    NSString *bundlePath = nil;
    NSString *application = SPTNameForPath(path, &bundlePath) ?: text(@"An application");
    NSString *purpose = nil;
    if (microphone) {
        /* The application's own words, from its bundle as it is on disk
           where the kernel says it runs from. */
        NSBundle *bundle = bundlePath != nil ? [NSBundle bundleWithPath:bundlePath] : nil;
        purpose = SPTCleanText([bundle objectForInfoDictionaryKey:@"NSMicrophoneUsageDescription"], SPT_MAX_PROMPT);
        if (purpose == nil) {
            os_log(OS_LOG_DEFAULT, "permission agent: process %d asks for the microphone without "
                   "NSMicrophoneUsageDescription: not asked", audit_token_to_pid(token));
            (void)askTicket("answer", ticket, token, PERMISSION_NOT_ASKED, NULL);
            return;
        }
    }

    NSDate *now = [NSDate date];
    if (gAsked == nil) {
        gAsked = [NSMutableDictionary dictionary];
        gTurnedDown = [NSMutableDictionary dictionary];
    }
    NSMutableArray<NSDate *> *asked = gAsked[path] ?: [NSMutableArray array];
    gAsked[path] = asked;
    [asked filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDate *d, NSDictionary *b) {
        return [now timeIntervalSinceDate:d] < 60;
    }]];
    /* Many questions are not many windows. */
    if ((gTurnedDown[path] != nil && [now timeIntervalSinceDate:gTurnedDown[path]] < kDeniedQuiet) ||
        [asked count] >= kQuestionsPerMinute) {
        os_log_info(OS_LOG_DEFAULT, "permission agent: process %d not asked again so soon", audit_token_to_pid(token));
        (void)askTicket("answer", ticket, token, PERMISSION_NOT_ASKED, NULL);
        return;
    }
    [asked addObject:now];

    NSImage *icon = bundlePath != nil ? [[NSWorkspace sharedWorkspace] iconForFile:bundlePath] : nil;
    __block int64_t choice = PERMISSION_NOT_ASKED;
    dispatch_sync(dispatch_get_main_queue(), ^{
        choice = [[[QuestionWindow alloc] init] askFor:application icon:icon microphone:microphone purpose:purpose
                                                ticket:ticket token:token];
    });
    int64_t status = askTicket("answer", ticket, token, choice, NULL);
    if (status != 0)
        os_log_info(OS_LOG_DEFAULT, "permission agent: answer not taken (%lld)", status);
    if (choice != PERMISSION_ALLOWED)
        gTurnedDown[path] = [NSDate date];
}

/* One request after another: who asks while the window is up waits. */
static void serve(mach_port_t port)
{
    for (;;) @autoreleasepool {
        xpc_object_t request = NULL;
        mach_port_t replyPort = MACH_PORT_NULL;
        uint64_t id = 0;
        audit_token_t token;

        if (xpc_pipe_receive_request(port, &request, &replyPort, &id) != 0 || request == NULL)
            continue;
        memset(&token, 0xff, sizeof(token));
        xpc_dictionary_get_audit_token(request, &token);
        const char *op = xpc_get_type(request) == XPC_TYPE_DICTIONARY ? xpc_dictionary_get_string(request, "op") : NULL;
        if (op != NULL && strcmp(op, "ask") == 0 && audit_token_to_pid(token) > 0)
            ask(request, token);
        xpc_object_t reply = xpc_dictionary_create(NULL, NULL, 0);
        xpc_dictionary_set_bool(reply, "asked", true);
        xpc_pipe_send_reply(reply, replyPort, id);
        xpc_release(reply);
        xpc_release(request);
    }
}

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        mach_port_t port = MACH_PORT_NULL;
        kern_return_t kr = bootstrap_check_in(bootstrap_port, PERMISSION_AGENT_SERVICE, &port);
        if (kr != KERN_SUCCESS) {
            os_log_error(OS_LOG_DEFAULT, "permission agent: no service (0x%x)", kr);
            return 1;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ serve(port); });
        [NSApp run];
    }
    return 0;
}
