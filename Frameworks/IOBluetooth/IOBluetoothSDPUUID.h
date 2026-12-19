/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

typedef uint16_t BluetoothSDPUUID16;
typedef uint32_t BluetoothSDPUUID32;

/* A service discovery UUID: 2, 4 or 16 bytes, big-endian. Short ones
   stand for the 16-byte UUID made from the Bluetooth Base UUID
   (00000000-0000-1000-8000-00805F9B34FB, Bluetooth Core Specification,
   Vol 3, Part B, 2.5.1), and compare equal to it. */
@interface IOBluetoothSDPUUID : NSData
+ (instancetype)uuidWithBytes:(const void *)bytes length:(unsigned)length;
+ (instancetype)uuidWithData:(NSData *)data;
+ (instancetype)uuid16:(BluetoothSDPUUID16)uuid16;
+ (instancetype)uuid32:(BluetoothSDPUUID32)uuid32;
- (instancetype)initWithUUID16:(BluetoothSDPUUID16)uuid16;
- (instancetype)initWithUUID32:(BluetoothSDPUUID32)uuid32;
/* The UUID as newLength bytes (2, 4 or 16); nil when it does not fit. */
- (instancetype)getUUIDWithLength:(unsigned)newLength;
- (BOOL)isEqualToUUID:(IOBluetoothSDPUUID *)otherUUID;
@end
