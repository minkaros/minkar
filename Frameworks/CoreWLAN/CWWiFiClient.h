/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Wi-Fi client. Minkar has no Wi-Fi driver: there is no interface.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class CWInterface;

/* The kind of event to monitor. Its values are not written here: Minkar
   compares none of them. */
typedef NSInteger CWEventType;

@protocol CWEventDelegate <NSObject>
@optional
- (void)clientConnectionInterrupted;
- (void)clientConnectionInvalidated;
- (void)powerStateDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName;
- (void)ssidDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName;
- (void)linkDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName;
@end

@interface CWWiFiClient : NSObject
@property (weak, nullable) id<CWEventDelegate> delegate;
+ (CWWiFiClient *)sharedWiFiClient;
+ (nullable NSArray<NSString *> *)interfaceNames;
- (instancetype)init;
- (nullable CWInterface *)interface;
- (nullable CWInterface *)interfaceWithName:(nullable NSString *)interfaceName;
- (nullable NSArray<CWInterface *> *)interfaces;
- (BOOL)startMonitoringEventWithType:(CWEventType)type error:(out NSError **)error;
- (BOOL)stopMonitoringEventWithType:(CWEventType)type error:(out NSError **)error;
- (BOOL)stopMonitoringAllEventsAndReturnError:(out NSError **)error;
@end

NS_ASSUME_NONNULL_END
