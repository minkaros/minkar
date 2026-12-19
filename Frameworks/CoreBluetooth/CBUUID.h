/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A Bluetooth UUID: 16, 32 or 128 bits. The short forms stand for the
 * 128-bit UUID made with the Bluetooth Base UUID.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CBUUID : NSObject <NSCopying>
@property (nonatomic, readonly) NSData *data;
@property (nonatomic, readonly) NSString *UUIDString;
+ (CBUUID *)UUIDWithString:(NSString *)theString;
+ (CBUUID *)UUIDWithData:(NSData *)theData;
+ (CBUUID *)UUIDWithCFUUID:(CFUUIDRef)theUUID;
+ (CBUUID *)UUIDWithNSUUID:(NSUUID *)theUUID;
@end

NS_ASSUME_NONNULL_END
