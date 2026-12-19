// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// See NSPressureConfiguration.h. Built with ARC.

#import <AppKit/NSPressureConfiguration.h>
#import <Foundation/NSRaise.h>

@implementation NSPressureConfiguration {
    NSPressureBehavior _pressureBehavior;
}

- (instancetype)initWithPressureBehavior:(NSPressureBehavior)pressureBehavior {
    if ((self = [super init]) != nil)
        _pressureBehavior = pressureBehavior;
    return self;
}

- (NSPressureBehavior)pressureBehavior {
    return _pressureBehavior;
}

- (void)set {
    NSUnimplementedMethod();
}

@end
