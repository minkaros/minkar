// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// What a scriptable object does for the Standard Suite's commands: its
// properties as a whole, and the objects copied or made for a key.
// Written in a clean room (group cr/iina-utm-libs, 19 Dec 2026) from the
// public documentation of NSObject's scripting methods
// (scriptingProperties, copyScriptingValue:forKey:withProperties:,
// newScriptingObjectOfClass:forValueForKey:withContentsValue:properties:),
// which NSCloneCommand and NSCreateCommand call.

#import <Foundation/NSObject.h>

@class NSDictionary, NSString;

NS_ASSUME_NONNULL_BEGIN

@interface NSObject (NSScripting)

/* The object's attributes and to-one relationships, by key, as its
   script class description names them; set, each through the key's
   setter (coerced with coerceValue:forKey:). */
@property (nullable, copy) NSDictionary<NSString *, id> *scriptingProperties;

/* Copies of value (each element, for an array), with properties set on
   each: owned by the caller. */
- (nullable id)copyScriptingValue:(id)value forKey:(NSString *)key withProperties:(NSDictionary<NSString *, id> *)properties;

/* A new instance of objectClass for the key, with its contents and
   properties set: owned by the caller. */
- (nullable id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key
                       withContentsValue:(nullable id)contentsValue
                              properties:(NSDictionary<NSString *, id> *)properties;

@end

NS_ASSUME_NONNULL_END
