/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The controller, inquiries and channels (VSCodium imports them, 19 Dec
 * 2026). Minkar drives no Bluetooth controller, so, as on a computer
 * without Bluetooth, there is no default controller, an inquiry cannot
 * start and no channel is ever open. No device is made up.
 */

#import <IOBluetooth/IOBluetooth.h>
#import <minkar/stub.h>

void IOBluetoothPreferenceSetControllerPowerState(int state) {
    (void)state;
    MINKAR_STUB();
}

@implementation IOBluetoothHostController

+ (instancetype)defaultController {
    return nil;
}

- (BluetoothHCIPowerState)powerState {
    return 0;
}

- (NSString *)addressAsString {
    return nil;
}

- (NSString *)nameAsString {
    return nil;
}

- (BluetoothClassOfDevice)classOfDevice {
    return 0;
}

@end

@implementation IOBluetoothDeviceInquiry

+ (instancetype)inquiryWithDelegate:(id)delegate {
    return [[self alloc] initWithDelegate:delegate];
}

- (instancetype)initWithDelegate:(id)delegate {
    if ((self = [super init]) != nil) {
        _delegate = delegate;
        /* The documentation of inquiryLength: 10 seconds by default (from
           the session's knowledge of that page; the audit is to check it). */
        _inquiryLength = 10;
        _updateNewDeviceNames = YES;
    }
    return self;
}

- (instancetype)init {
    return [self initWithDelegate:nil];
}

/* No controller to search with. */
- (IOReturn)start {
    return kIOReturnNoDevice;
}

/* Never started: nothing to stop. */
- (IOReturn)stop {
    return kIOReturnNotOpen;
}

- (NSArray *)foundDevices {
    return @[];
}

- (void)clearFoundDevices {
}

- (void)setSearchCriteria:(uint32_t)inServiceClassMajor majorDeviceClass:(uint32_t)inMajorDeviceClass
          minorDeviceClass:(uint32_t)inMinorDeviceClass {
}

@end

@implementation IOBluetoothL2CAPChannel

- (BOOL)isIncoming {
    return NO;
}

- (IOReturn)closeChannel {
    return kIOReturnNotOpen;
}

- (IOReturn)writeSync:(void *)data length:(UInt16)length {
    return kIOReturnNotOpen;
}

- (IOReturn)writeAsync:(void *)data length:(UInt16)length refcon:(void *)refcon {
    return kIOReturnNotOpen;
}

@end

@implementation IOBluetoothRFCOMMChannel {
    __weak id _delegate;
}

- (BluetoothRFCOMMChannelID)getChannelID {
    return 0;
}

- (BluetoothRFCOMMMTU)getMTU {
    return 0;
}

- (IOBluetoothDevice *)getDevice {
    return nil;
}

- (BOOL)isOpen {
    return NO;
}

- (BOOL)isIncoming {
    return NO;
}

- (IOReturn)closeChannel {
    return kIOReturnNotOpen;
}

- (IOReturn)writeSync:(void *)data length:(UInt16)length {
    return kIOReturnNotOpen;
}

- (IOReturn)writeAsync:(void *)data length:(UInt16)length refcon:(void *)refcon {
    return kIOReturnNotOpen;
}

- (IOReturn)setDelegate:(id)delegate {
    _delegate = delegate;
    return kIOReturnSuccess;
}

- (id)delegate {
    return _delegate;
}

@end
