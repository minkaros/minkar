/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ParavirtualizedGraphics: a paravirtual GPU a virtual machine's guest
 * draws through, and the displays it scans out. Minkar has none: the
 * descriptors are complete, no device is ever made and there is no option
 * ROM.
 */

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MTLDevice;
@class NSBitmapImageRep;

typedef struct PGDisplayCoord_s {
    uint32_t x;
    uint32_t y;
} PGDisplayCoord_t;

@protocol PGDevice <NSObject>
@end

@interface PGDeviceDescriptor : NSObject
@property (nullable, strong) id<MTLDevice> device;
@property (nullable, copy) void (^raiseInterrupt)(uint32_t vector);
@end

@interface PGDisplayMode : NSObject
- (instancetype)initWithSizeInPixels:(PGDisplayCoord_t)sizeInPixels refreshRateInHz:(double)refreshRateInHz;
@property (readonly) PGDisplayCoord_t sizeInPixels;
@property (readonly) double refreshRateInHz;
@end

@interface PGDisplayDescriptor : NSObject
@property (copy) NSString *name;
@property NSSize sizeInMillimeters;
@property (nullable, strong) dispatch_queue_t queue;
@property (nullable, copy) void (^modeChangeHandler)(PGDisplayCoord_t sizeInPixels, OSType pixelFormat);
@property (nullable, copy) void (^newFrameEventHandler)(void);
@property (nullable, copy) void (^cursorGlyphHandler)(NSBitmapImageRep *glyph, PGDisplayCoord_t hotSpot);
@property (nullable, copy) void (^cursorShowHandler)(BOOL show);
@property (nullable, copy) void (^cursorMoveHandler)(void);
@end

FOUNDATION_EXPORT id<PGDevice> _Nullable PGCreateDeviceWithDescriptor(PGDeviceDescriptor *descriptor);
FOUNDATION_EXPORT NSURL *_Nullable PGCopyOptionROMURL(void);

NS_ASSUME_NONNULL_END
