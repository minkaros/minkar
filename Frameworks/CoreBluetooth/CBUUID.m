/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See CBUUID.h. A UUID keeps the bytes it was made with (2, 4 or 16, in
 * network order); two UUIDs are equal when their 128-bit forms are, the
 * short ones expanded with the Bluetooth Base UUID
 * (00000000-0000-1000-8000-00805F9B34FB; Bluetooth Core Specification,
 * Vol 3, Part B, section 2.5.1).
 */

#import <CoreBluetooth/CBUUID.h>

static const uint8_t kBaseUUID[16] = {
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB,
};

@implementation CBUUID {
    NSData *_data;
}

- (instancetype)initWithBytes:(const uint8_t *)bytes length:(NSUInteger)length {
    if ((self = [super init]) != nil)
        _data = [NSData dataWithBytes:bytes length:length];
    return self;
}

/* The 128-bit form. */
- (void)getFullBytes:(uint8_t[16])full {
    const uint8_t *b = _data.bytes;
    NSUInteger n = _data.length;
    if (n == 16) {
        memcpy(full, b, 16);
        return;
    }
    memcpy(full, kBaseUUID, 16);
    memcpy(full + 4 - n, b, n);
}

static int hexValue(unichar c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

+ (CBUUID *)UUIDWithString:(NSString *)theString {
    uint8_t bytes[16];
    NSUInteger length = theString.length, count = 0;
    if (length == 4 || length == 8) {
        for (NSUInteger i = 0; i < length; i += 2) {
            int hi = hexValue([theString characterAtIndex:i]), lo = hexValue([theString characterAtIndex:i + 1]);
            if (hi < 0 || lo < 0)
                goto invalid;
            bytes[count++] = (uint8_t)(hi << 4 | lo);
        }
        return [[CBUUID alloc] initWithBytes:bytes length:count];
    }
    if (length == 36) {
        NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:theString];
        if (uuid != nil)
            return [self UUIDWithNSUUID:uuid];
    }
invalid:
    [NSException raise:NSInvalidArgumentException
                format:@"CBUUID: \"%@\" is not a 16-, 32- or 128-bit UUID string", theString];
    return nil;
}

+ (CBUUID *)UUIDWithData:(NSData *)theData {
    NSUInteger length = theData.length;
    if (length != 2 && length != 4 && length != 16)
        [NSException raise:NSInvalidArgumentException format:@"CBUUID: data of %lu bytes is not a UUID",
                                                             (unsigned long)length];
    return [[CBUUID alloc] initWithBytes:theData.bytes length:length];
}

+ (CBUUID *)UUIDWithCFUUID:(CFUUIDRef)theUUID {
    CFUUIDBytes b = CFUUIDGetUUIDBytes(theUUID);
    return [[CBUUID alloc] initWithBytes:(const uint8_t *)&b length:16];
}

+ (CBUUID *)UUIDWithNSUUID:(NSUUID *)theUUID {
    uuid_t b;
    [theUUID getUUIDBytes:b];
    return [[CBUUID alloc] initWithBytes:b length:16];
}

- (NSData *)data {
    return _data;
}

- (NSString *)UUIDString {
    const uint8_t *b = _data.bytes;
    NSUInteger n = _data.length;
    if (n == 16)
        return [[[NSUUID alloc] initWithUUIDBytes:b] UUIDString];
    NSMutableString *s = [NSMutableString stringWithCapacity:n * 2];
    for (NSUInteger i = 0; i < n; i++)
        [s appendFormat:@"%02X", b[i]];
    return s;
}

- (NSString *)description {
    return self.UUIDString;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[CBUUID class]])
        return NO;
    uint8_t a[16], b[16];
    [self getFullBytes:a];
    [(CBUUID *)object getFullBytes:b];
    return memcmp(a, b, 16) == 0;
}

- (NSUInteger)hash {
    uint8_t a[16];
    [self getFullBytes:a];
    return [[NSData dataWithBytes:a length:16] hash];
}

- (id)copyWithZone:(NSZone *)zone {
    return self;
}

@end
