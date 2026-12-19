/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See ParavirtualizedGraphics.h. The descriptors hold what they are given;
 * Minkar has no paravirtual GPU, so making a device and asking for its
 * option ROM are noisy stubs that give nil.
 */

#import <ParavirtualizedGraphics/ParavirtualizedGraphics.h>
#import <Foundation/NSRaise.h>

@implementation PGDeviceDescriptor
@end

@implementation PGDisplayMode

- (instancetype)initWithSizeInPixels:(PGDisplayCoord_t)sizeInPixels refreshRateInHz:(double)refreshRateInHz {
    if ((self = [super init]) != nil) {
        _sizeInPixels = sizeInPixels;
        _refreshRateInHz = refreshRateInHz;
    }
    return self;
}

@end

@implementation PGDisplayDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        _name = @"";
    return self;
}

@end

id<PGDevice> PGCreateDeviceWithDescriptor(PGDeviceDescriptor *descriptor) {
    (void)descriptor;
    NSUnimplementedFunction();
    return nil;
}

NSURL *PGCopyOptionROMURL(void) {
    NSUnimplementedFunction();
    return nil;
}
