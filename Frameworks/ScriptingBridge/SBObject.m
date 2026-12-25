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

/* Minkar: an SBObject is a reference to an object of an application (made
 * by propertyWithCode:, elementArrayWithCode: and SBElementArray's
 * lookups, which send nothing), or an object made here with its
 * properties. Getting, setting or sending anything is an Apple event to
 * the application, and Minkar has no permission for one process to send
 * Apple events to another (Frameworks/CoreServices/AE keeps no consent of
 * the user's, and delivers only to the process itself): the event is not
 * sent, a noisy stub; its error (errAEEventNotPermitted) is the object's
 * lastError and goes to the application's delegate, whose answer is the
 * result. */

#import <ScriptingBridge/SBObject.h>
#import <ScriptingBridge/SBApplication.h>
#import "SBPrivate.h"
#import <Foundation/NSRaise.h>
#include <objc/runtime.h>
#include <stdarg.h>

@implementation SBReference
@end

/* What an object is besides its properties, kept beside it (the class's
 * instance variables stay as they are). */
@interface SBObjectState : NSObject
@property (nonatomic, nullable, strong) SBApplication *application;
@property (nonatomic, nullable, strong) SBReference *reference;
@property (nonatomic, nullable, strong) NSError *lastError;
@property (nonatomic) DescType elementCode;
@property (nonatomic, nullable, strong) id data;
@end

@implementation SBObjectState
@end

static char stateKey;

static SBObjectState *stateOf(id object) {
    SBObjectState *state = objc_getAssociatedObject(object, &stateKey);

    if (state == nil) {
        state = [[SBObjectState alloc] init];
        objc_setAssociatedObject(object, &stateKey, state, OBJC_ASSOCIATION_RETAIN);
    }
    return state;
}

@implementation SBObject {
    NSDictionary *_properties;
}

- (instancetype)init {
    return [self initWithProperties:@{}];
}

- (instancetype)initWithProperties:(NSDictionary *)properties {
    if ((self = [super init]) != nil)
        _properties = [properties copy] ?: @{};
    return self;
}

/* An object made with its data (what it will be once in an application). */
- (instancetype)initWithData:(id)data {
    return [self initWithElementCode:0 properties:nil data:data];
}

- (instancetype)initWithElementCode:(DescType)code properties:(NSDictionary *)properties data:(id)data {
    if ((self = [self initWithProperties:properties ?: @{}]) != nil) {
        stateOf(self).elementCode = code;
        stateOf(self).data = data;
    }
    return self;
}

- (NSDictionary *)properties {
    return _properties;
}

- (SBApplication *)sb_application {
    return stateOf(self).application;
}

- (SBReference *)sb_reference {
    return stateOf(self).reference;
}

- (void)sb_setApplication:(SBApplication *)application reference:(SBReference *)reference {
    /* An application refers to itself: it keeps no reference to itself. */
    stateOf(self).application = (application == (id)self) ? nil : application;
    stateOf(self).reference = reference;
}

- (id)sb_eventNotSent:(AEEventClass)eventClass id:(AEEventID)eventID {
    SBApplication *application = [self isKindOfClass:[SBApplication class]] ? (SBApplication *)self : [self sb_application];
    NSError *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:errAEEventNotPermitted
        userInfo:@{ NSLocalizedDescriptionKey: @"Apple events are not sent to other applications on this system yet." }];
    AppleEvent event;
    id answer = nil;

    stateOf(self).lastError = error;
    id <SBApplicationDelegate> delegate = application.delegate;
    if ([delegate respondsToSelector:@selector(eventDidFail:withError:)]) {
        AEInitializeDesc(&event);
        AECreateAppleEvent(eventClass, eventID, NULL, kAutoGenerateReturnID, kAnyTransactionID, &event);
        answer = [delegate eventDidFail:&event withError:error];
        AEDisposeDesc(&event);
    }
    return answer;
}

/* A reference made by the receiver: in its application, inside it. */
- (SBReference *)sb_referenceWithForm:(SBReferenceForm)form code:(FourCharCode)code key:(id)key {
    SBReference *reference = [[SBReference alloc] init];

    reference.form = form;
    reference.code = code;
    reference.key = key;
    reference.container = [self sb_reference];
    return reference;
}

- (SBApplication *)sb_owner {
    return [self isKindOfClass:[SBApplication class]] ? (SBApplication *)self : [self sb_application];
}

- (SBObject *)propertyWithCode:(AEKeyword)code {
    return [self propertyWithClass:[SBObject class] code:code];
}

- (SBObject *)propertyWithClass:(Class)cls code:(AEKeyword)code {
    if (cls == Nil || ![cls isSubclassOfClass:[SBObject class]])
        cls = [SBObject class];
    SBObject *property = [[cls alloc] initWithProperties:@{}];
    [property sb_setApplication:[self sb_owner] reference:[self sb_referenceWithForm:SBReferenceProperty code:code key:nil]];
    return property;
}

- (SBElementArray *)elementArrayWithCode:(DescType)code {
    return [[SBElementArray alloc] initWithScriptingBridgeApplication:[self sb_owner]
                                                reference:[self sb_referenceWithForm:SBReferenceElements code:code key:nil]];
}

/* Its value in the application: an event (not sent, above). An object made
 * here, in no application yet, is not asked: nil. */
- (id)get {
    if ([self sb_owner] == nil)
        return nil;
    NSUnimplementedMethod();
    /* The core suite's get data (Foundation's NSCoreSuite). */
    return [self sb_eventNotSent:'core' id:'getd'];
}

- (void)setTo:(id)value {
    if ([self sb_owner] == nil)
        return;
    NSUnimplementedMethod();
    [self sb_eventNotSent:'core' id:'setd'];
}

- (id)sendEvent:(AEEventClass)eventClass id:(AEEventID)eventID parameters:(DescType)firstParamCode, ... {
    NSUnimplementedMethod();
    return [self sb_eventNotSent:eventClass id:eventID];
}

- (NSError *)lastError {
    return stateOf(self).lastError;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self init];
}

- (void)encodeWithCoder:(NSCoder *)coder {
}

- (NSString *)description {
    SBReference *reference = [self sb_reference];

    if (reference == nil)
        return [NSString stringWithFormat:@"<%@ %p properties %@>", [self class], self, _properties];
    return [NSString stringWithFormat:@"<%@ %p reference '%c%c%c%c' (form %ld)>", [self class], self,
        (char)(reference.code >> 24), (char)(reference.code >> 16), (char)(reference.code >> 8), (char)reference.code,
        (long)reference.form];
}

@end
