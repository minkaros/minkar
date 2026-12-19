/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The base class of the central and peripheral managers. Minkar has no
 * Bluetooth adapter support: every manager's state is
 * CBManagerStateUnsupported.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CBManagerState) {
    CBManagerStateUnknown = 0,
    CBManagerStateResetting,
    CBManagerStateUnsupported,
    CBManagerStateUnauthorized,
    CBManagerStatePoweredOff,
    CBManagerStatePoweredOn,
};

typedef NS_ENUM(NSInteger, CBManagerAuthorization) {
    CBManagerAuthorizationNotDetermined = 0,
    CBManagerAuthorizationRestricted,
    CBManagerAuthorizationDenied,
    CBManagerAuthorizationAllowedAlways,
};

@interface CBManager : NSObject
@property (nonatomic, assign, readonly) CBManagerState state;
@property (class, nonatomic, assign, readonly) CBManagerAuthorization authorization;
@end

NS_ASSUME_NONNULL_END
