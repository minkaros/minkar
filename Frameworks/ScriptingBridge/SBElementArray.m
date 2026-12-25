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

/* Minkar: an element array made with init is an ordinary mutable array.
 * One an object made (elementArrayWithCode:) refers to the application's
 * elements of a class: objectWithName:, objectWithID: and
 * objectAtLocation: give references to one of them, sending nothing, and
 * its count, its elements and get would be asked for with Apple events,
 * which are not sent (SBObject.m): noisy stubs, an empty array. */

#import <ScriptingBridge/SBElementArray.h>
#import <ScriptingBridge/SBObject.h>
#import "SBPrivate.h"
#import <Foundation/NSRaise.h>
#include <objc/message.h>
#include <objc/runtime.h>

@interface SBElementArrayState : NSObject
@property (nonatomic, strong) SBApplication *application;
@property (nonatomic, strong) SBReference *reference;
@end

@implementation SBElementArrayState
@end

static char arrayStateKey;

static SBElementArrayState *stateOf(SBElementArray *array) {
    return objc_getAssociatedObject(array, &arrayStateKey);
}

@implementation SBElementArray {
    NSMutableArray *_objects;
}

- (instancetype)init {
    return [self initWithCapacity:0];
}

- (instancetype)initWithCapacity:(NSUInteger)capacity {
    if ((self = [super init]) != nil)
        _objects = [[NSMutableArray alloc] initWithCapacity:capacity];
    return self;
}

- (instancetype)initWithScriptingBridgeApplication:(SBApplication *)application reference:(SBReference *)reference {
    if ((self = [self initWithCapacity:0]) != nil) {
        SBElementArrayState *state = [[SBElementArrayState alloc] init];

        state.application = application;
        state.reference = reference;
        objc_setAssociatedObject(self, &arrayStateKey, state, OBJC_ASSOCIATION_RETAIN);
    }
    return self;
}

/* Whether the receiver refers to an application's elements. */
- (BOOL)sb_refers {
    return stateOf(self) != nil;
}

- (NSUInteger)count {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return 0;
    }
    return [_objects count];
}

- (id)objectAtIndex:(NSUInteger)index {
    if ([self sb_refers])
        NSUnimplementedMethod();
    return [_objects objectAtIndex:index];
}

/* Adding an object made here to an application's elements makes it there:
 * an event (not sent). */
- (void)insertObject:(id)object atIndex:(NSUInteger)index {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return;
    }
    [_objects insertObject:object atIndex:index];
}

- (void)removeObjectAtIndex:(NSUInteger)index {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return;
    }
    [_objects removeObjectAtIndex:index];
}

- (void)addObject:(id)object {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return;
    }
    [_objects addObject:object];
}

- (void)removeLastObject {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return;
    }
    [_objects removeLastObject];
}

- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return;
    }
    [_objects replaceObjectAtIndex:index withObject:object];
}

/* A reference to one element, in the application, by the form; nil for an
 * ordinary array, which no application's elements stand behind. */
- (id)sb_elementWithForm:(SBReferenceForm)form key:(id)key {
    SBElementArrayState *state = stateOf(self);
    SBReference *reference;
    SBObject *element;

    if (state == nil || key == nil)
        return nil;
    reference = [[SBReference alloc] init];
    reference.form = form;
    reference.code = state.reference.code;
    reference.key = [key copy];
    reference.container = state.reference.container;
    element = [[SBObject alloc] initWithProperties:@{}];
    [element sb_setApplication:state.application reference:reference];
    return element;
}

- (id)objectWithName:(NSString *)name {
    return [self sb_elementWithForm:SBReferenceName key:name];
}

- (id)objectWithID:(id)identifier {
    return [self sb_elementWithForm:SBReferenceID key:identifier];
}

- (id)objectAtLocation:(id)location {
    return [self sb_elementWithForm:SBReferenceLocation key:location];
}

- (NSArray *)arrayByApplyingSelector:(SEL)selector {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return @[];
    }
    return [_objects valueForKey:NSStringFromSelector(selector)];
}

/* Each element's answer to the message with the argument, as the
 * documentation says; NSNull for nil, as the one without an argument
 * gives it (valueForKey:). */
- (NSArray *)arrayByApplyingSelector:(SEL)aSelector withObject:(id)argument {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return @[];
    }
    NSMutableArray *results = [NSMutableArray arrayWithCapacity:[_objects count]];
    for (id object in _objects) {
        id result = ((id (*)(id, SEL, id))objc_msgSend)(object, aSelector, argument);
        [results addObject:result ?: [NSNull null]];
    }
    return results;
}

- (NSArray *)get {
    if ([self sb_refers]) {
        NSUnimplementedMethod();
        return nil;
    }
    return [_objects copy];
}

@end
