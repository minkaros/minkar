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

/* What ScriptingBridge's classes share: how an object is found in its
 * application (a reference), and the application it belongs to. Nothing
 * is sent to build a reference; asking for what it refers to is. */

#import <ScriptingBridge/SBApplication.h>
#import <ScriptingBridge/SBElementArray.h>

NS_ASSUME_NONNULL_BEGIN

/* How a reference finds its object in its container. Minkar's own values:
 * no Apple event carries them (nothing is sent, SBObject.m). */
typedef NS_ENUM(NSInteger, SBReferenceForm) {
    SBReferenceProperty,    /* the container's property with the code */
    SBReferenceElements,    /* the container's elements of the class (an SBElementArray) */
    SBReferenceName,        /* the element of the class with the name (key) */
    SBReferenceID,          /* the element of the class with the identifier (key) */
    SBReferenceLocation,    /* the element of the class at the location (key) */
};

@interface SBReference : NSObject
@property (nonatomic) SBReferenceForm form;
@property (nonatomic) FourCharCode code;
@property (nonatomic, nullable, strong) id key;
@property (nonatomic, nullable, strong) SBReference *container;   /* nil: the application */
@end

@interface SBObject (SBPrivate)
/* The application the receiver belongs to (an application is its own). */
- (nullable SBApplication *)sb_application;
- (nullable SBReference *)sb_reference;
- (void)sb_setApplication:(nullable SBApplication *)application reference:(nullable SBReference *)reference;
/* The event not sent: a noisy stub, the error kept as lastError and given
 * to the application's delegate, whose answer is returned. */
- (nullable id)sb_eventNotSent:(AEEventClass)eventClass id:(AEEventID)eventID;
@end

@interface SBElementArray (SBPrivate)
- (instancetype)initWithScriptingBridgeApplication:(SBApplication *)application reference:(SBReference *)reference;
@end

NS_ASSUME_NONNULL_END
