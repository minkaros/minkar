/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <IOKit/IOReturn.h>
#import <IOBluetooth/IOBluetoothDevice.h>
#import <IOBluetooth/IOBluetoothSDPUUID.h>
#import <IOBluetooth/IOBluetoothRFCOMMChannel.h>
#import <IOBluetooth/IOBluetoothL2CAPChannel.h>

typedef uint16_t BluetoothSDPServiceAttributeID;

/* A service record: its attributes by ID (NSNumber keys). Records made
   from a dictionary hold its values as they are; the protocol
   descriptors are not read (no channel can be opened), so asking for an
   RFCOMM channel or an L2CAP PSM gives kIOReturnNotFound. */
@interface IOBluetoothSDPServiceRecord : NSObject <NSSecureCoding>
+ (instancetype)withServiceDictionary:(NSDictionary *)serviceDict device:(IOBluetoothDevice *)device;
- (instancetype)initWithServiceDictionary:(NSDictionary *)serviceDict device:(IOBluetoothDevice *)device;
@property (readonly, retain) IOBluetoothDevice *device;
@property (readonly, copy) NSDictionary *attributes;
- (id)getAttributeDataElement:(BluetoothSDPServiceAttributeID)attributeID;
- (NSString *)getServiceName;
- (IOReturn)getRFCOMMChannelID:(BluetoothRFCOMMChannelID *)rfcommChannelID;
- (IOReturn)getL2CAPPSM:(BluetoothL2CAPPSM *)outPSM;
- (BOOL)matchesUUID16:(BluetoothSDPUUID16)uuid16;
- (BOOL)matchesUUIDArray:(NSArray *)uuidArray;
- (BOOL)hasServiceFromArray:(NSArray *)array;
@end
