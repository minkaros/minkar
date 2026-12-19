/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <IOKit/IOReturn.h>
#import <IOBluetooth/IOBluetoothDevice.h>

typedef uint32_t BluetoothHCIPowerState;

/* The local Bluetooth controller. Minkar drives none, so there is no
   default controller (nil), as when a computer has no Bluetooth. */
@interface IOBluetoothHostController : NSObject
+ (instancetype)defaultController;
@property (assign) id delegate;
@property (readonly) BluetoothHCIPowerState powerState;
- (NSString *)addressAsString;
- (NSString *)nameAsString;
- (BluetoothClassOfDevice)classOfDevice;
@end
