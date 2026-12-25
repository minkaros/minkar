/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/* Minkar: an application, by its bundle identifier, its URL or its
 * process, found through LaunchServices (the constructors give nil, as the
 * documentation says, when there is no such application). Whether it runs
 * and activating it go through LaunchServices' session, as
 * NSRunningApplication does; an application that does not run is launched
 * to activate it. Its properties and elements are references (SBObject's
 * propertyWithCode: and elementArrayWithCode:); asking for their values is
 * an Apple event, not sent (SBObject.m). A remote application (an eppc
 * URL) is not reached: a noisy stub, nil. */

#import <ScriptingBridge/SBApplication.h>
#import "SBPrivate.h"
#import <Foundation/NSRaise.h>
#include <CoreFoundation/CoreFoundation.h>
#include <LaunchServices/LSSession.h>
#include <LaunchServices/LSOpen.h>
#include <errno.h>
#include <objc/runtime.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>

/* NSApplicationActivationOptions' IgnoringOtherApps (AppKit's NSRunningApplication.h). */
#define kActivateIgnoringOtherApps (1u << 1)

@interface SBApplicationState : NSObject
@property (nonatomic, nullable, copy) NSString *bundleIdentifier;
@property (nonatomic, nullable, copy) NSString *path;
@property (nonatomic) pid_t pid;    /* made by its process: 0 otherwise */
@end

@implementation SBApplicationState
@end

static char applicationStateKey;

static SBApplicationState *stateOf(SBApplication *application) {
    SBApplicationState *state = objc_getAssociatedObject(application, &applicationStateKey);

    if (state == nil) {
        state = [[SBApplicationState alloc] init];
        objc_setAssociatedObject(application, &applicationStateKey, state, OBJC_ASSOCIATION_RETAIN);
    }
    return state;
}

/* The running application that is the receiver's: by its process, else by
 * its bundle identifier or its bundle's path. */
static BOOL findRunning(SBApplicationState *state, LSSessionApp *found) {
    LSSessionApp *apps = NULL;
    uint32_t count = 0;
    BOOL running = NO;

    if (LSSessionCopyApps(&apps, &count) != kLSSessionSuccess)
        return NO;
    for (uint32_t i = 0; i < count && !running; i++) {
        if (state.pid != 0)
            running = (apps[i].pid == state.pid);
        else if (state.bundleIdentifier != nil && apps[i].bundleIdentifier[0] != 0)
            running = (strcmp(apps[i].bundleIdentifier, [state.bundleIdentifier UTF8String]) == 0);
        else if (state.path != nil)
            running = (strcmp(apps[i].path, [state.path fileSystemRepresentation]) == 0);
        if (running && found != NULL)
            *found = apps[i];
    }
    free(apps);
    return running;
}

@implementation SBApplication

@synthesize delegate = _delegate;
@synthesize sendMode = _sendMode;
@synthesize timeout = _timeout;

+ (instancetype)applicationWithBundleIdentifier:(NSString *)ident {
    return [[self alloc] initWithBundleIdentifier:ident];
}

+ (instancetype)applicationWithURL:(NSURL *)url {
    return [[self alloc] initWithURL:url];
}

+ (instancetype)applicationWithProcessIdentifier:(pid_t)pid {
    return [[self alloc] initWithProcessIdentifier:pid];
}

- (instancetype)initWithScriptingBridgeState:(SBApplicationState *)state {
    if ((self = [super initWithProperties:@{}]) != nil) {
        objc_setAssociatedObject(self, &applicationStateKey, state, OBJC_ASSOCIATION_RETAIN);
        [self sb_setApplication:self reference:nil];
    }
    return self;
}

/* Installed (LaunchServices knows it) or running. */
- (instancetype)initWithBundleIdentifier:(NSString *)ident {
    SBApplicationState *state = [[SBApplicationState alloc] init];
    LSSessionPath path;

    if ([ident length] == 0)
        return nil;
    state.bundleIdentifier = ident;
    if (LSSessionCopyAppForBundleIdentifier([ident UTF8String], &path) == kLSSessionSuccess)
        state.path = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:path.path length:strlen(path.path)];
    else if (!findRunning(state, NULL))
        return nil;
    return [self initWithScriptingBridgeState:state];
}

/* An application bundle at a file URL; a remote one is not reached. */
- (instancetype)initWithURL:(NSURL *)url {
    SBApplicationState *state = [[SBApplicationState alloc] init];
    BOOL directory = NO;

    if (url == nil)
        return nil;
    if (![url isFileURL]) {
        NSUnimplementedMethod();
        return nil;
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:[url path] isDirectory:&directory] || !directory)
        return nil;
    state.path = [[url URLByStandardizingPath] path];
    state.bundleIdentifier = [[NSBundle bundleWithPath:state.path] bundleIdentifier];
    return [self initWithScriptingBridgeState:state];
}

/* A process that runs. */
- (instancetype)initWithProcessIdentifier:(pid_t)pid {
    SBApplicationState *state = [[SBApplicationState alloc] init];
    LSSessionApp app;

    if (pid <= 0 || (kill(pid, 0) != 0 && errno != EPERM))
        return nil;
    state.pid = pid;
    if (findRunning(state, &app)) {
        if (app.bundleIdentifier[0] != 0)
            state.bundleIdentifier = @(app.bundleIdentifier);
        state.path = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:app.path length:strlen(app.path)];
    }
    return [self initWithScriptingBridgeState:state];
}

- (BOOL)isRunning {
    SBApplicationState *state = stateOf(self);

    if (state.pid != 0)
        return kill(state.pid, 0) == 0 || errno == EPERM;
    return findRunning(state, NULL);
}

/* To the front now; launched first when it does not run. */
- (void)activate {
    SBApplicationState *state = stateOf(self);
    LSSessionApp app;

    if (findRunning(state, &app)) {
        LSSessionActivate(app.pid, kActivateIgnoringOtherApps);
        return;
    }
    if (state.path == nil)
        return;
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)[state.path fileSystemRepresentation],
                                                           (CFIndex)strlen([state.path fileSystemRepresentation]), true);
    if (url != NULL) {
        LSOpenCFURLRef(url, NULL);
        CFRelease(url);
    }
}

- (NSString *)description {
    SBApplicationState *state = stateOf(self);

    return [NSString stringWithFormat:@"<%@ %p %@>", [self class], self,
        state.bundleIdentifier ?: state.path ?: [NSString stringWithFormat:@"pid %d", state.pid]];
}

@end
