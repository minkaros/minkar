/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <IOKit/IOReturn.h>
#import <IOBluetooth/IOBluetoothDevice.h>

typedef uint16_t BluetoothL2CAPPSM;
typedef uint16_t BluetoothL2CAPChannelID;
typedef uint16_t BluetoothL2CAPMTU;

/* An L2CAP channel to a device. Minkar opens none (there is no
   controller), so a channel is never open: writing and closing give
   kIOReturnNotOpen. */
@interface IOBluetoothL2CAPChannel : NSObject
@property (readonly, retain) IOBluetoothDevice *device;
@property (readonly) BluetoothL2CAPPSM PSM;
@property (readonly) BluetoothL2CAPChannelID localChannelID;
@property (readonly) BluetoothL2CAPChannelID remoteChannelID;
@property (readonly) BluetoothL2CAPMTU outgoingMTU;
@property (readonly) BluetoothL2CAPMTU incomingMTU;
@property (weak) id delegate;
- (BOOL)isIncoming;
- (IOReturn)closeChannel;
- (IOReturn)writeSync:(void *)data length:(UInt16)length;
- (IOReturn)writeAsync:(void *)data length:(UInt16)length refcon:(void *)refcon;
@end
