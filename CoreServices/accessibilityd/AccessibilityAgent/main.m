/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Accessibility Agent: an application that asks to control the others
 * (AXIsProcessTrustedWithOptions with kAXTrustedCheckOptionPrompt) is not
 * given that by asking: this agent asks the user, in its own window, which
 * names the application by its running code. Don't Allow is the default,
 * and what no answer in a minute means. Allow asks for an administrator's
 * name and password (the Authorization Agent's window), and accessibilityd
 * checks that authorization again before it writes the permission, for the
 * application's code signature and not for its name or place. The window
 * takes the user's own input only (../../launchservicesd/SystemPromptText.h).
 *
 * The application gets no answer from here: AXIsProcessTrusted tells it,
 * the next time it asks. One the user declined is not asked about again
 * for a while; requests are answered one after another.
 */

#import <AppKit/AppKit.h>
#include <Security/Security.h>
#include <bsm/libbsm.h>
#include <libproc.h>
#include <mach/mach.h>
#include <os/log.h>
#include <servers/bootstrap.h>
#include <time.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "AXWire.h"
#include "../../launchservicesd/SystemPromptText.h"

static const NSTimeInterval kAnswerTimeout = 60;	/* no answer: not allowed */
static const time_t kDeclinedQuiet = 3600;		/* until asked again */

static NSString *text(NSString *english)
{
    return [[NSBundle mainBundle] localizedStringForKey:english value:english table:nil];
}

/* ---- accessibilityd ---- */

/* An operation of accessibilityd's: its answer, 1 or 0. A grant waits for
   the signature to be checked, so for longer than a request does. */
static BOOL daemonGrants(const axw_grant_t *grant)
{
    mach_port_t service = MACH_PORT_NULL, reply = MACH_PORT_NULL;
    axw_rcv_t buf;
    BOOL granted = NO;

    if (bootstrap_look_up(bootstrap_port, AXW_SERVICE_NAME, &service) != KERN_SUCCESS)
        return NO;
    if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &reply) != KERN_SUCCESS) {
        mach_port_deallocate(mach_task_self(), service);
        return NO;
    }
    axw_msg_init(&buf.msg, AXW_OP_GRANT, service, MACH_MSG_TYPE_COPY_SEND, reply, MACH_MSG_TYPE_MAKE_SEND_ONCE,
                 MACH_PORT_NULL, 0, grant, sizeof(*grant), 0);
    if (axw_send(&buf.msg, 10000) == MACH_MSG_SUCCESS &&
        mach_msg(&buf.msg.head, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, sizeof(buf), reply, 30000, MACH_PORT_NULL) ==
            MACH_MSG_SUCCESS) {
        granted = axw_msg_valid(&buf.msg.head, buf.msg.head.msgh_size) && buf.msg.op == AXW_OP_REPLY &&
                  buf.msg.status == 1;
        mach_msg_destroy(&buf.msg.head);
    }
    mach_port_mod_refs(mach_task_self(), reply, MACH_PORT_RIGHT_RECEIVE, -1);
    mach_port_deallocate(mach_task_self(), service);
    return granted;
}

/* An administrator's authorization, asked for by the Authorization Agent. */
static BOOL authorize(uint8_t bytes[32])
{
    AuthorizationRef authorization = NULL;
    AuthorizationExternalForm external;
    AuthorizationItem item = { AXW_GRANT_RIGHT, 0, NULL, 0 };
    AuthorizationRights rights = { 1, &item };
    BOOL given = NO;

    if (AuthorizationCreate(NULL, kAuthorizationEmptyEnvironment, kAuthorizationFlagDefaults, &authorization) !=
        errAuthorizationSuccess)
        return NO;
    if (AuthorizationCopyRights(authorization, &rights, kAuthorizationEmptyEnvironment,
                                kAuthorizationFlagInteractionAllowed | kAuthorizationFlagExtendRights, NULL) ==
            errAuthorizationSuccess &&
        AuthorizationMakeExternalForm(authorization, &external) == errAuthorizationSuccess) {
        memcpy(bytes, &external, sizeof(external));
        given = YES;
    }
    /* Kept until the process ends: accessibilityd uses it meanwhile, and
       freeing it here would take the rights away. The next one frees it. */
    static AuthorizationRef last;
    if (last != NULL)
        AuthorizationFree(last, kAuthorizationFlagDestroyRights);
    last = authorization;
    return given;
}

/* ---- The window ---- */

@interface Question : NSObject
- (BOOL)askFor:(NSString *)name path:(NSString *)path;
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
- (void)stop:(NSModalResponse)response
{
    if ([NSApp modalWindow] != _panel)
        return;
    [NSApp stopModalWithCode:response];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                       timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
}

- (void)allow:(id)sender { [self stop:NSModalResponseOK]; }
- (void)deny:(id)sender { [self stop:NSModalResponseCancel]; }
- (void)timedOut:(NSTimer *)timer { [self stop:NSModalResponseCancel]; }

- (BOOL)askFor:(NSString *)name path:(NSString *)path
{
    NSFont *titleFont = [NSFont boldSystemFontOfSize:13], *messageFont = [NSFont systemFontOfSize:11];

    _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 460, 190) styleMask:NSWindowStyleMaskTitled
                                          backing:NSBackingStoreBuffered defer:NO];
    [_panel setLevel:NSModalPanelWindowLevel];
    [_panel setTitle:text(@"Accessibility")];
    [_panel setReleasedWhenClosed:NO];
    NSView *content = [_panel contentView];
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(20, 116, 56, 56)];
    [icon setImage:[NSImage imageNamed:NSImageNameCaution]];
    [icon setImageScaling:NSImageScaleProportionallyUpOrDown];
    [content addSubview:icon];
    NSTextField *title = label([NSString stringWithFormat:text(@"“%@” wants to control this computer."),
                                   SPTFitWidth(name, titleFont, 200)],
                               NSMakeRect(92, 144, 350, 34), titleFont);
    [content addSubview:title];
    NSTextField *message = label([NSString stringWithFormat:@"%@\n%@",
                                     text(@"It could read what other applications show, and click and type in them for you. "
                                          @"Allow it only if you trust it; an administrator's password is needed."),
                                     SPTCleanText(path, SPT_MAX_PROMPT) ?: @""],
                                 NSMakeRect(92, 58, 350, 82), messageFont);
    [content addSubview:message];
    NSButton *allow = [NSButton buttonWithTitle:text(@"Allow…") target:self action:@selector(allow:)];
    [allow setFrame:NSMakeRect(170, 14, 130, 28)];
    [content addSubview:allow];
    NSButton *deny = [NSButton buttonWithTitle:text(@"Don't Allow") target:self action:@selector(deny:)];
    [deny setFrame:NSMakeRect(310, 14, 130, 28)];
    [deny setKeyEquivalent:@"\r"];
    [content addSubview:deny];
    /* However long the text, it does not reach the buttons. */
    SPTGrowLabels(_panel, @[ message, title ]);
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

/* ---- The requests ---- */

/* One request: about the process that sent it, which the kernel names. */
static void handle(audit_token_t token)
{
    static NSMutableDictionary<NSString *, NSNumber *> *declined;	/* path -> when */
    pid_t pid = audit_token_to_pid(token);
    char buffer[PROC_PIDPATHINFO_MAXSIZE] = "";
    NSString *bundlePath = nil;

    if (declined == nil)
        declined = [NSMutableDictionary dictionary];
    if (pid <= 0 || proc_pidpath_audittoken(&token, buffer, sizeof(buffer)) <= 0)
        return;
    NSString *path = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:buffer length:strlen(buffer)];
    NSString *name = SPTNameForPath(path, &bundlePath) ?: text(@"An application");
    NSNumber *when = declined[path];
    if (when != nil && time(NULL) - [when longLongValue] < kDeclinedQuiet)
        return;

    __block BOOL allowed = NO;
    dispatch_sync(dispatch_get_main_queue(), ^{
        allowed = [[[Question alloc] init] askFor:name path:bundlePath ?: path];
    });
    /* What is authorized is this process: its token names no other. */
    axw_grant_t grant = { .app = token };
    BOOL granted = allowed && authorize(grant.authorization) && daemonGrants(&grant);
    if (!granted)
        declined[path] = @(time(NULL));
    os_log_info(OS_LOG_DEFAULT, "accessibility for %{public}s (%d): %{public}s", buffer, pid,
                granted ? "granted" : allowed ? "allowed, not authorized" : "declined");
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
        xpc_release(request);
        /* Received, and nothing more: the user's answer is not for it. */
        xpc_object_t reply = xpc_dictionary_create(NULL, NULL, 0);
        xpc_pipe_send_reply(reply, replyPort, id);
        xpc_release(reply);
        handle(token);
    }
}

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        mach_port_t port = MACH_PORT_NULL;
        kern_return_t kr = bootstrap_check_in(bootstrap_port, AXW_AGENT_SERVICE_NAME, &port);
        if (kr != KERN_SUCCESS) {
            os_log_error(OS_LOG_DEFAULT, "accessibility agent: no service (0x%x)", kr);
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
