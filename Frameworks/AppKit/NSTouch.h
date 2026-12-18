/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSTouch, after AppKit's documentation of the class: one touch of a
 * trackpad or a Touch Bar. Minkar's events carry no touches, so no
 * instance is made; the class is here for the code that names it. The
 * values of NSTouchPhase and NSTouchType are not defined: no source here
 * gives them, and nothing in Minkar produces them.
 */

#import <Foundation/NSObject.h>
#import <Foundation/NSGeometry.h>
#import <AppKit/AppKitExport.h>

@class NSView;

NS_ASSUME_NONNULL_BEGIN

typedef NSUInteger NSTouchPhase;
typedef NSInteger NSTouchType;

@interface NSTouch : NSObject <NSCopying> {
    id _identity;
    NSTouchPhase _phase;
    NSPoint _normalizedPosition;
    BOOL _resting;
    id _device;
    NSSize _deviceSize;
    NSTouchType _type;
}

@property (readonly, retain) id<NSObject, NSCopying> identity;
@property (readonly) NSTouchPhase phase;
@property (readonly) NSPoint normalizedPosition;
@property (readonly) BOOL isResting;
@property (readonly, retain, nullable) id device;
@property (readonly) NSSize deviceSize;
@property (readonly) NSTouchType type;

- (NSPoint)locationInView:(nullable NSView *)view;
- (NSPoint)previousLocationInView:(nullable NSView *)view;

@end

NS_ASSUME_NONNULL_END
