// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Classes that are not in the public interface but that published
// binaries name (VSCodium, 19 Dec 2026). NSAccessibilityRemoteUIElement
// follows the interface Chromium declares for it; NSNextStepFrame has only
// its name, so making one is a noisy stub.

#import <AppKit/NSView.h>
#import <Foundation/NSRaise.h>
#import <Foundation/Foundation.h>
#include <unistd.h>

/* NSAccessibilityRemoteUIElement: accessibility elements handed from one
   process to another by a token. Its interface is the one Chromium
   declares (ui/base/cocoa/remote_accessibility_api.h, BSD-licensed): a
   token for a local element, and an element made from a token. Minkar's
   token names the process and the element (kept in a weak table); in the
   same process the element made from it leads to the local one. Minkar
   has no accessibility service between processes yet: an element from
   another process's token knows that process and nothing more, and says
   so once in the system log. */
@interface NSAccessibilityRemoteUIElement : NSObject {
    pid_t _processIdentifier;
    pid_t _presenterProcessIdentifier;
    id _windowUIElement;
    id _topLevelUIElement;
    id _localElement;
}
+ (void)setRemoteUIApp:(BOOL)flag;
+ (BOOL)isRemoteUIApp;
+ (void)registerRemoteUIProcessIdentifier:(int)pid;
+ (NSData *)remoteTokenForLocalUIElement:(id)element;
- (id)initWithRemoteToken:(NSData *)token;
- (pid_t)processIdentifier;
- (void)accessibilitySetPresenterProcessIdentifier:(pid_t)presenterPID;
@property(retain) id windowUIElement;
@property(retain) id topLevelUIElement;
@end

typedef struct {
    uint32_t magic;
    int32_t pid;
    uint64_t element;
} MinkarRemoteToken;

enum { MinkarRemoteTokenMagic = 0x4d724155 };

static NSMapTable *remoteElements;
static uint64_t nextRemoteElement;
static BOOL isRemoteUIApp;
static NSMutableIndexSet *remoteUIProcesses;

@implementation NSAccessibilityRemoteUIElement

@synthesize windowUIElement = _windowUIElement;
@synthesize topLevelUIElement = _topLevelUIElement;

+ (void)setRemoteUIApp:(BOOL)flag {
    isRemoteUIApp = flag;
}

+ (BOOL)isRemoteUIApp {
    return isRemoteUIApp;
}

+ (void)registerRemoteUIProcessIdentifier:(int)pid {
    @synchronized(self) {
        if (remoteUIProcesses == nil)
            remoteUIProcesses = [[NSMutableIndexSet alloc] init];
        [remoteUIProcesses addIndex:(NSUInteger)pid];
    }
}

+ (NSData *)remoteTokenForLocalUIElement:(id)element {
    MinkarRemoteToken token = { MinkarRemoteTokenMagic, (int32_t)getpid(), 0 };

    if (element == nil)
        return [NSData data];
    @synchronized(self) {
        if (remoteElements == nil)
            remoteElements = [[NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsIntegerPersonality
                                                    valueOptions:NSPointerFunctionsWeakMemory] retain];
        for (id key in remoteElements) {
            if ([remoteElements objectForKey:key] == element) {
                token.element = (uint64_t)(uintptr_t)key;
                break;
            }
        }
        if (token.element == 0) {
            token.element = ++nextRemoteElement;
            [remoteElements setObject:element forKey:(id)(uintptr_t)token.element];
        }
    }
    return [NSData dataWithBytes:&token length:sizeof(token)];
}

- (id)initWithRemoteToken:(NSData *)token {
    MinkarRemoteToken value;

    if ([token length] != sizeof(value)) {
        [self release];
        return nil;
    }
    [token getBytes:&value length:sizeof(value)];
    if (value.magic != MinkarRemoteTokenMagic) {
        [self release];
        return nil;
    }
    if ((self = [super init]) == nil)
        return nil;
    _processIdentifier = value.pid;
    if (value.pid == getpid()) {
        @synchronized([NSAccessibilityRemoteUIElement class]) {
            _localElement = [[remoteElements objectForKey:(id)(uintptr_t)value.element] retain];
        }
    } else {
        static BOOL said;
        if (!said) {
            said = YES;
            NSLog(@"NSAccessibilityRemoteUIElement: process %d's elements are not reachable: Minkar has no accessibility service between processes yet", (int)value.pid);
        }
    }
    return self;
}

- (void)dealloc {
    [_windowUIElement release];
    [_topLevelUIElement release];
    [_localElement release];
    [super dealloc];
}

- (pid_t)processIdentifier {
    return _processIdentifier;
}

- (void)accessibilitySetPresenterProcessIdentifier:(pid_t)presenterPID {
    _presenterProcessIdentifier = presenterPID;
}

/* The element it stands for, in this process. */
- (id)accessibilityParent {
    return [_localElement respondsToSelector:_cmd] ? [_localElement accessibilityParent] : nil;
}

- (NSArray *)accessibilityChildren {
    if (_localElement == nil)
        return [NSArray array];
    if ([_localElement respondsToSelector:_cmd])
        return [_localElement accessibilityChildren];
    return [NSArray arrayWithObject:_localElement];
}

- (id)accessibilityWindow {
    return _windowUIElement != nil ? _windowUIElement : _localElement;
}

- (id)accessibilityTopLevelUIElement {
    return _topLevelUIElement != nil ? _topLevelUIElement : _localElement;
}

@end

@interface NSNextStepFrame : NSView
@end

@implementation NSNextStepFrame

- (instancetype)initWithFrame:(NSRect)frame {
    NSUnimplementedMethod();
    return [super initWithFrame:frame];
}

@end
