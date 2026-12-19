/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Service discovery UUIDs and records (VSCodium imports them, 19 Dec
 * 2026). See the headers.
 */

#import <IOBluetooth/IOBluetooth.h>
#include <stdlib.h>
#include <string.h>

/* The Bluetooth Base UUID (Bluetooth Core Specification, Vol 3, Part B,
   2.5.1): a 16- or 32-bit UUID goes in its first four bytes. */
static const uint8_t kBaseUUID[16] = {
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB,
};

@implementation IOBluetoothSDPUUID {
    uint8_t _bytes[16];
    unsigned _length;
}

+ (instancetype)uuidWithBytes:(const void *)bytes length:(unsigned)length {
    IOBluetoothSDPUUID *uuid;
    if (bytes == NULL || (length != 2 && length != 4 && length != 16))
        return nil;
    uuid = [[self alloc] init];
    memcpy(uuid->_bytes, bytes, length);
    uuid->_length = length;
    return uuid;
}

+ (instancetype)uuidWithData:(NSData *)data {
    return [self uuidWithBytes:data.bytes length:(unsigned)data.length];
}

+ (instancetype)uuid16:(BluetoothSDPUUID16)uuid16 {
    return [[self alloc] initWithUUID16:uuid16];
}

+ (instancetype)uuid32:(BluetoothSDPUUID32)uuid32 {
    return [[self alloc] initWithUUID32:uuid32];
}

- (instancetype)initWithUUID16:(BluetoothSDPUUID16)uuid16 {
    if ((self = [super init]) != nil) {
        _bytes[0] = (uint8_t)(uuid16 >> 8);
        _bytes[1] = (uint8_t)uuid16;
        _length = 2;
    }
    return self;
}

- (instancetype)initWithUUID32:(BluetoothSDPUUID32)uuid32 {
    if ((self = [super init]) != nil) {
        _bytes[0] = (uint8_t)(uuid32 >> 24);
        _bytes[1] = (uint8_t)(uuid32 >> 16);
        _bytes[2] = (uint8_t)(uuid32 >> 8);
        _bytes[3] = (uint8_t)uuid32;
        _length = 4;
    }
    return self;
}

/* NSData's primitive initializer: a 2-, 4- or 16-byte UUID. */
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)freeWhenDone {
    if ((self = [super init]) == nil)
        return nil;
    if (bytes == NULL || (length != 2 && length != 4 && length != 16)) {
        if (freeWhenDone)
            free(bytes);
        return nil;
    }
    memcpy(_bytes, bytes, length);
    _length = (unsigned)length;
    if (freeWhenDone)
        free(bytes);
    return self;
}

- (const void *)bytes {
    return _bytes;
}

- (NSUInteger)length {
    return _length;
}

/* The 128-bit form. */
- (void)getFull:(uint8_t *)full {
    if (_length == 16) {
        memcpy(full, _bytes, 16);
        return;
    }
    memcpy(full, kBaseUUID, 16);
    memcpy(full + (4 - _length), _bytes, _length);
}

- (instancetype)getUUIDWithLength:(unsigned)newLength {
    uint8_t full[16];
    if (newLength == _length)
        return self;
    if (newLength == 16) {
        [self getFull:full];
        return [IOBluetoothSDPUUID uuidWithBytes:full length:16];
    }
    if (newLength != 2 && newLength != 4)
        return nil;
    [self getFull:full];
    if (memcmp(full + 4, kBaseUUID + 4, 12) != 0)
        return nil;
    if (newLength == 2 && (full[0] != 0 || full[1] != 0))
        return nil;
    return [IOBluetoothSDPUUID uuidWithBytes:full + (4 - newLength) length:newLength];
}

- (BOOL)isEqualToUUID:(IOBluetoothSDPUUID *)otherUUID {
    uint8_t a[16], b[16];
    if (![otherUUID isKindOfClass:[IOBluetoothSDPUUID class]])
        return NO;
    [self getFull:a];
    [otherUUID getFull:b];
    return memcmp(a, b, 16) == 0;
}

- (BOOL)isEqual:(id)object {
    if ([object isKindOfClass:[IOBluetoothSDPUUID class]])
        return [self isEqualToUUID:object];
    return [super isEqual:object];
}

- (NSUInteger)hash {
    uint8_t full[16];
    [self getFull:full];
    return ((NSUInteger)full[0] << 24) | ((NSUInteger)full[1] << 16) | ((NSUInteger)full[2] << 8) | full[3];
}

- (id)copyWithZone:(NSZone *)zone {
    return self;
}

@end

/* The service name's attribute: offset 0x0000 from the primary language
   base, 0x0100 (Bluetooth Core Specification, Vol 3, Part B, 5.1.15 and
   5.2.1). */
#define kServiceNameAttribute 0x0100
/* The service class ID list's attribute (Vol 3, Part B, 5.1.2). */
#define kServiceClassIDListAttribute 0x0001

@implementation IOBluetoothSDPServiceRecord

+ (BOOL)supportsSecureCoding {
    return YES;
}

+ (instancetype)withServiceDictionary:(NSDictionary *)serviceDict device:(IOBluetoothDevice *)device {
    return [[self alloc] initWithServiceDictionary:serviceDict device:device];
}

- (instancetype)initWithServiceDictionary:(NSDictionary *)serviceDict device:(IOBluetoothDevice *)device {
    if ((self = [super init]) != nil) {
        NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
        for (id key in serviceDict) {
            NSNumber *identifier = [key isKindOfClass:[NSNumber class]] ? key
                : [key isKindOfClass:[NSString class]] ? @(strtoul([key UTF8String], NULL, 0)) : nil;
            if (identifier != nil)
                attributes[identifier] = serviceDict[key];
        }
        _attributes = [attributes copy];
        _device = device;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    NSSet *classes = [NSSet setWithObjects:[NSDictionary class], [NSNumber class], [NSString class], [NSData class],
                                           [NSArray class], nil];
    return [self initWithServiceDictionary:[coder decodeObjectOfClasses:classes forKey:@"attributes"] device:nil];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_attributes forKey:@"attributes"];
}

- (id)getAttributeDataElement:(BluetoothSDPServiceAttributeID)attributeID {
    return _attributes[@(attributeID)];
}

- (NSString *)getServiceName {
    id name = _attributes[@(kServiceNameAttribute)];
    if ([name isKindOfClass:[NSData class]])
        name = [[NSString alloc] initWithData:name encoding:NSUTF8StringEncoding];
    return [name isKindOfClass:[NSString class]] ? name : nil;
}

- (IOReturn)getRFCOMMChannelID:(BluetoothRFCOMMChannelID *)rfcommChannelID {
    return rfcommChannelID == NULL ? kIOReturnBadArgument : kIOReturnNotFound;
}

- (IOReturn)getL2CAPPSM:(BluetoothL2CAPPSM *)outPSM {
    return outPSM == NULL ? kIOReturnBadArgument : kIOReturnNotFound;
}

/* The service class IDs the record lists, as UUIDs. */
- (NSArray *)serviceClassUUIDs {
    id list = _attributes[@(kServiceClassIDListAttribute)];
    NSMutableArray *uuids = [NSMutableArray array];
    if (![list isKindOfClass:[NSArray class]])
        list = list != nil ? @[ list ] : @[];
    for (id item in list) {
        IOBluetoothSDPUUID *uuid = [item isKindOfClass:[IOBluetoothSDPUUID class]] ? item
            : [item isKindOfClass:[NSData class]] ? [IOBluetoothSDPUUID uuidWithData:item] : nil;
        if (uuid != nil)
            [uuids addObject:uuid];
    }
    return uuids;
}

- (BOOL)matchesUUIDArray:(NSArray *)uuidArray {
    NSArray *mine = [self serviceClassUUIDs];
    for (id uuid in uuidArray) {
        BOOL found = NO;
        for (IOBluetoothSDPUUID *have in mine)
            if ([have isEqualToUUID:uuid])
                found = YES;
        if (!found)
            return NO;
    }
    return YES;
}

- (BOOL)matchesUUID16:(BluetoothSDPUUID16)uuid16 {
    return [self matchesUUIDArray:@[ [IOBluetoothSDPUUID uuid16:uuid16] ]];
}

- (BOOL)hasServiceFromArray:(NSArray *)array {
    for (id uuid in array)
        if ([self matchesUUIDArray:@[ uuid ]])
            return YES;
    return NO;
}

@end
