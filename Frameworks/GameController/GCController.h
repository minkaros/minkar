/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Game controllers. Minkar has no game controller driver: the list of
 * controllers is always empty and no controller ever connects.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class GCExtendedGamepad, GCPhysicalInputProfile, GCDeviceHaptics;

FOUNDATION_EXPORT NSString *const GCControllerDidConnectNotification;
FOUNDATION_EXPORT NSString *const GCControllerDidDisconnectNotification;

typedef NS_ENUM(NSInteger, GCControllerPlayerIndex) {
    GCControllerPlayerIndexUnset = -1,
    GCControllerPlayerIndex1 = 0,
    GCControllerPlayerIndex2,
    GCControllerPlayerIndex3,
    GCControllerPlayerIndex4,
};

@interface GCController : NSObject
@property (class, nonatomic, readonly, nullable) GCController *current;
@property (class, nonatomic) BOOL shouldMonitorBackgroundEvents;
@property (nonatomic, readonly, copy, nullable) NSString *vendorName;
@property (nonatomic, readonly) NSString *productCategory;
@property (nonatomic) GCControllerPlayerIndex playerIndex;
@property (nonatomic, readonly, getter=isAttachedToDevice) BOOL attachedToDevice;
@property (nonatomic, readonly, nullable) GCExtendedGamepad *extendedGamepad;
@property (nonatomic, readonly) GCPhysicalInputProfile *physicalInputProfile;
@property (nonatomic, readonly, nullable) GCDeviceHaptics *haptics;
+ (NSArray<GCController *> *)controllers;
+ (void)startWirelessControllerDiscoveryWithCompletionHandler:(nullable void (^)(void))completionHandler;
+ (void)stopWirelessControllerDiscovery;
@end

NS_ASSUME_NONNULL_END
