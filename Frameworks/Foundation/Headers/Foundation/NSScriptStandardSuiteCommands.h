// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The Standard Suite's commands that copy ("duplicate"), make and delete
// scriptable objects. Written in a clean room (group cr/iina-utm-libs,
// 19 Dec 2026) from the public documentation of NSCloneCommand,
// NSCreateCommand and NSDeleteCommand and the Cocoa Scripting Guide's
// Standard Suite; which classes, from UTM's imports. The suite's other
// command classes (NSCloseCommand, NSCountCommand, NSExistsCommand,
// NSGetCommand, NSMoveCommand, NSQuitCommand, NSSetCommand) are not here
// yet.

#import <Foundation/NSScriptCommand.h>

@class NSScriptObjectSpecifier, NSScriptClassDescription, NSDictionary, NSString;

NS_ASSUME_NONNULL_BEGIN

/* "duplicate": copies the objects specified (copyScriptingValue:forKey:
   withProperties:, NSObjectScripting.h) and inserts the copies where the
   ToLocation argument says, or right after the originals. Gives the
   copies' specifiers. */
@interface NSCloneCommand : NSScriptCommand
- (void)setReceiversSpecifier:(nullable NSScriptObjectSpecifier *)receiversRef;
@property (nullable, readonly, retain) NSScriptObjectSpecifier *keySpecifier;
@end

/* "make": makes an object of the ObjectClass argument's class
   (newScriptingObjectOfClass:forValueForKey:withContentsValue:properties:)
   with the KeyDictionary argument's properties and the ObjectData
   argument's contents, and inserts it where the Location argument says,
   or at the end of the application's elements of that class. Gives the
   new object's specifier. */
@interface NSCreateCommand : NSScriptCommand
@property (nullable, readonly, retain) NSScriptClassDescription *createClassDescription;
@property (readonly, copy) NSDictionary<NSString *, id> *resolvedKeyDictionary;
@end

/* "delete": removes the objects specified from their container. */
@interface NSDeleteCommand : NSScriptCommand
- (void)setReceiversSpecifier:(nullable NSScriptObjectSpecifier *)receiversRef;
@property (nullable, readonly, retain) NSScriptObjectSpecifier *keySpecifier;
@end

NS_ASSUME_NONNULL_END
