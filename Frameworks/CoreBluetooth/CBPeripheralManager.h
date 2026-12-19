/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Publishing services and advertising. The manager's state is always
 * CBManagerStateUnsupported (no adapter support): it advertises nothing.
 */

#import <CoreBluetooth/CBManager.h>

NS_ASSUME_NONNULL_BEGIN

@class CBPeripheralManager, CBMutableService, CBService;

@protocol CBPeripheralManagerDelegate <NSObject>
@required
- (void)peripheralManagerDidUpdateState:(CBPeripheralManager *)peripheral;
@optional
- (void)peripheralManagerDidStartAdvertising:(CBPeripheralManager *)peripheral error:(nullable NSError *)error;
- (void)peripheralManager:(CBPeripheralManager *)peripheral didAddService:(CBService *)service error:(nullable NSError *)error;
@end

@interface CBPeripheralManager : CBManager
@property (nonatomic, weak, nullable) id<CBPeripheralManagerDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL isAdvertising;
- (instancetype)init;
- (instancetype)initWithDelegate:(nullable id<CBPeripheralManagerDelegate>)delegate queue:(nullable dispatch_queue_t)queue;
- (instancetype)initWithDelegate:(nullable id<CBPeripheralManagerDelegate>)delegate queue:(nullable dispatch_queue_t)queue
                         options:(nullable NSDictionary<NSString *, id> *)options NS_DESIGNATED_INITIALIZER;
- (void)startAdvertising:(nullable NSDictionary<NSString *, id> *)advertisementData;
- (void)stopAdvertising;
- (void)addService:(CBMutableService *)service;
- (void)removeService:(CBMutableService *)service;
- (void)removeAllServices;
@end

NS_ASSUME_NONNULL_END
