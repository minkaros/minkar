/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The managers. Minkar has no Bluetooth adapter support, so each manager
 * is unsupported from the start: it tells its delegate so once, on its
 * queue (the main queue when none is given), as a manager does after it
 * is made; requests that need a powered-on manager do nothing.
 */

#import <CoreBluetooth/CoreBluetooth.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of these keys; the
   documentation gives the names, not the strings. Each holds its own
   name (decided 16 Dec 2026). Searched for in group cr/unsourced-11 (21 Dec
   2026) without a source; not searched again (Docs/Licensing.md). */
NSString *const CBAdvertisementDataLocalNameKey = @"CBAdvertisementDataLocalNameKey";
NSString *const CBAdvertisementDataTxPowerLevelKey = @"CBAdvertisementDataTxPowerLevelKey";
NSString *const CBAdvertisementDataServiceUUIDsKey = @"CBAdvertisementDataServiceUUIDsKey";
NSString *const CBAdvertisementDataServiceDataKey = @"CBAdvertisementDataServiceDataKey";
NSString *const CBAdvertisementDataManufacturerDataKey = @"CBAdvertisementDataManufacturerDataKey";
NSString *const CBAdvertisementDataOverflowServiceUUIDsKey = @"CBAdvertisementDataOverflowServiceUUIDsKey";
NSString *const CBCentralManagerScanOptionAllowDuplicatesKey = @"CBCentralManagerScanOptionAllowDuplicatesKey";

static void notifyState(dispatch_queue_t queue, void (^block)(void)) {
    dispatch_async(queue != nil ? queue : dispatch_get_main_queue(), block);
}

/* Logged once per process: a request that needs a powered-on manager. */
static void notPoweredOn(const char *what) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSLog(@"CoreBluetooth: %s: the manager is not powered on (Bluetooth is not supported)", what);
    });
}

@implementation CBManager

- (CBManagerState)state {
    return CBManagerStateUnsupported;
}

/* Nothing asks the user: no app is ever denied or allowed by a choice. */
+ (CBManagerAuthorization)authorization {
    return CBManagerAuthorizationNotDetermined;
}

@end

@implementation CBCentralManager

- (instancetype)init {
    return [self initWithDelegate:nil queue:nil options:nil];
}

- (instancetype)initWithDelegate:(id<CBCentralManagerDelegate>)delegate queue:(dispatch_queue_t)queue {
    return [self initWithDelegate:delegate queue:queue options:nil];
}

- (instancetype)initWithDelegate:(id<CBCentralManagerDelegate>)delegate queue:(dispatch_queue_t)queue
                         options:(NSDictionary<NSString *, id> *)options {
    if ((self = [super init]) == nil)
        return nil;
    _delegate = delegate;
    __weak CBCentralManager *weakSelf = self;
    notifyState(queue, ^{
        CBCentralManager *manager = weakSelf;
        [manager.delegate centralManagerDidUpdateState:manager];
    });
    return self;
}

- (BOOL)isScanning {
    return NO;
}

- (NSArray<CBPeripheral *> *)retrievePeripheralsWithIdentifiers:(NSArray<NSUUID *> *)identifiers {
    return @[];
}

- (NSArray<CBPeripheral *> *)retrieveConnectedPeripheralsWithServices:(NSArray<CBUUID *> *)serviceUUIDs {
    return @[];
}

- (void)scanForPeripheralsWithServices:(NSArray<CBUUID *> *)serviceUUIDs options:(NSDictionary<NSString *, id> *)options {
    notPoweredOn("scanForPeripheralsWithServices:options:");
}

- (void)stopScan {
}

- (void)connectPeripheral:(CBPeripheral *)peripheral options:(NSDictionary<NSString *, id> *)options {
    notPoweredOn("connectPeripheral:options:");
}

- (void)cancelPeripheralConnection:(CBPeripheral *)peripheral {
}

@end

@implementation CBPeripheralManager

- (instancetype)init {
    return [self initWithDelegate:nil queue:nil options:nil];
}

- (instancetype)initWithDelegate:(id<CBPeripheralManagerDelegate>)delegate queue:(dispatch_queue_t)queue {
    return [self initWithDelegate:delegate queue:queue options:nil];
}

- (instancetype)initWithDelegate:(id<CBPeripheralManagerDelegate>)delegate queue:(dispatch_queue_t)queue
                         options:(NSDictionary<NSString *, id> *)options {
    if ((self = [super init]) == nil)
        return nil;
    _delegate = delegate;
    __weak CBPeripheralManager *weakSelf = self;
    notifyState(queue, ^{
        CBPeripheralManager *manager = weakSelf;
        [manager.delegate peripheralManagerDidUpdateState:manager];
    });
    return self;
}

- (BOOL)isAdvertising {
    return NO;
}

- (void)startAdvertising:(NSDictionary<NSString *, id> *)advertisementData {
    notPoweredOn("startAdvertising:");
}

- (void)stopAdvertising {
}

- (void)addService:(CBMutableService *)service {
    notPoweredOn("addService:");
}

- (void)removeService:(CBMutableService *)service {
}

- (void)removeAllServices {
}

@end
