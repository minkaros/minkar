/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <IOKit/IOReturn.h>
#import <IOBluetooth/IOBluetoothDevice.h>

typedef uint8_t BluetoothRFCOMMChannelID;
typedef uint16_t BluetoothRFCOMMMTU;

/* An RFCOMM channel to a device. Minkar opens none (there is no
   controller), so a channel is never open: writing and closing give
   kIOReturnNotOpen. */
@interface IOBluetoothRFCOMMChannel : NSObject
- (BluetoothRFCOMMChannelID)getChannelID;
- (BluetoothRFCOMMMTU)getMTU;
- (IOBluetoothDevice *)getDevice;
- (BOOL)isOpen;
- (BOOL)isIncoming;
- (IOReturn)closeChannel;
- (IOReturn)writeSync:(void *)data length:(UInt16)length;
- (IOReturn)writeAsync:(void *)data length:(UInt16)length refcon:(void *)refcon;
- (IOReturn)setDelegate:(id)delegate;
- (id)delegate;
@end
