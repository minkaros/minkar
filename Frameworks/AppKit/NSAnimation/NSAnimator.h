/* SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */
/* Private to AppKit: the animator proxies of NSAnimatablePropertyContainer
   (NSView, NSWindow, NSLayoutConstraint) and the groups of
   NSAnimationContext they report to. Not installed. */
#import <Foundation/NSObject.h>
#import <Foundation/NSDictionary.h>

@class NSAnimationContext, NSArray;

/* The groups of NSAnimationContext open on this thread, outermost first
   (NSAnimationContext.m). */
NSArray *NSAnimationContextOpenGroups(void);

/* The proxy -animator returns for an object: one per object, kept with it
   and not retaining it. A message to it reaches the object; a setter of a
   key the object has an animation for (-animationForKey:), whose value is
   a CGFloat or a structure of CGFloats (NSPoint, NSSize, NSRect), moves the
   value there over the current context's duration, and at once when the
   duration is 0. */
id NSAnimatorProxyForObject(id object);

/* The animations dictionary (-animations, -setAnimations:) of an object
   whose class keeps none of its own, kept with the object. */
NSDictionary *NSAnimatorAnimationsOfObject(id object);
void NSAnimatorSetAnimationsOfObject(id object, NSDictionary *animations);

/* A basic animation for the key, with no duration of its own, so that it
   takes the context's: what +defaultAnimationForKey: gives for a key a
   class animates. */
id NSAnimatorDefaultAnimationForKey(NSString *key);

/* Called by NSAnimationContext as a group ends: the group's completion
   handler runs on the main queue, once, after every animation started in
   the group (or in a group inside it) has ended; a group that started
   none runs it once its duration has passed. */
void NSAnimatorGroupDidEnd(NSAnimationContext *group, void (^completion)(void));
