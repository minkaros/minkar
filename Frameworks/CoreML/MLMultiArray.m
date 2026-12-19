/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MLMultiArray.h. An array made from a shape owns zeroed storage laid
 * out in row-major order (the last dimension's stride is 1); one made
 * from a pointer uses the caller's storage and strides. A linear
 * subscript counts elements in row-major order of the shape, whatever
 * the strides.
 */

#import <CoreML/CoreML.h>

static size_t elementSize(MLMultiArrayDataType type) {
    switch (type) {
    case MLMultiArrayDataTypeDouble: return 8;
    case MLMultiArrayDataTypeFloat32: return 4;
    case MLMultiArrayDataTypeFloat16: return 2;
    case MLMultiArrayDataTypeInt32: return 4;
    }
    return 0;
}

static NSError *badArgument(NSString *description) {
    return [NSError errorWithDomain:MLModelErrorDomain code:MLModelErrorGeneric
                           userInfo:@{NSLocalizedDescriptionKey : description}];
}

@implementation MLMultiArray {
    void *_bytes;
    void (^_deallocator)(void *);
    BOOL _owned;
    NSInteger *_shapeValues, *_strideValues;
    NSUInteger _rank;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (BOOL)takeShape:(NSArray<NSNumber *> *)shape strides:(NSArray<NSNumber *> *)strides dataType:(MLMultiArrayDataType)dataType
            error:(NSError **)error {
    if (elementSize(dataType) == 0 || shape.count == 0 || (strides != nil && strides.count != shape.count)) {
        if (error != NULL)
            *error = badArgument(@"MLMultiArray: invalid shape, strides or data type");
        return NO;
    }
    _rank = shape.count;
    _shapeValues = calloc(_rank, sizeof(NSInteger));
    _strideValues = calloc(_rank, sizeof(NSInteger));
    _count = 1;
    for (NSUInteger i = 0; i < _rank; i++) {
        NSInteger n = shape[i].integerValue;
        if (n <= 0 || _count > NSIntegerMax / n) {
            if (error != NULL)
                *error = badArgument(@"MLMultiArray: invalid shape");
            return NO;
        }
        _shapeValues[i] = n;
        _count *= n;
    }
    NSInteger stride = 1;
    for (NSUInteger i = _rank; i-- > 0;) {
        _strideValues[i] = strides != nil ? strides[i].integerValue : stride;
        stride *= _shapeValues[i];
    }
    _dataType = dataType;
    _shape = [shape copy];
    NSMutableArray *s = [NSMutableArray arrayWithCapacity:_rank];
    for (NSUInteger i = 0; i < _rank; i++)
        [s addObject:@(_strideValues[i])];
    _strides = s;
    return YES;
}

- (instancetype)initWithShape:(NSArray<NSNumber *> *)shape dataType:(MLMultiArrayDataType)dataType error:(NSError **)error {
    if ((self = [super init]) == nil)
        return nil;
    if (![self takeShape:shape strides:nil dataType:dataType error:error])
        return nil;
    _bytes = calloc((size_t)_count, elementSize(dataType));
    if (_bytes == NULL) {
        if (error != NULL)
            *error = badArgument(@"MLMultiArray: out of memory");
        return nil;
    }
    _owned = YES;
    return self;
}

- (instancetype)initWithDataPointer:(void *)dataPointer shape:(NSArray<NSNumber *> *)shape
                           dataType:(MLMultiArrayDataType)dataType strides:(NSArray<NSNumber *> *)strides
                        deallocator:(void (^)(void *))deallocator error:(NSError **)error {
    if ((self = [super init]) == nil)
        return nil;
    if (dataPointer == NULL || strides == nil) {
        if (error != NULL)
            *error = badArgument(@"MLMultiArray: no data or strides");
        return nil;
    }
    if (![self takeShape:shape strides:strides dataType:dataType error:error])
        return nil;
    _bytes = dataPointer;
    _deallocator = [deallocator copy];
    return self;
}

- (void)dealloc {
    if (_owned)
        free(_bytes);
    else if (_deallocator != nil)
        _deallocator(_bytes);
    free(_shapeValues);
    free(_strideValues);
}

- (void *)dataPointer {
    return _bytes;
}

/* The element offset of a linear index, through the strides. */
- (NSInteger)offsetOfIndex:(NSInteger)idx {
    if (idx < 0 || idx >= _count)
        [NSException raise:NSRangeException format:@"MLMultiArray: index %ld out of %ld", (long)idx, (long)_count];
    NSInteger offset = 0;
    for (NSUInteger i = _rank; i-- > 0;) {
        offset += (idx % _shapeValues[i]) * _strideValues[i];
        idx /= _shapeValues[i];
    }
    return offset;
}

- (NSInteger)offsetOfKey:(NSArray<NSNumber *> *)key {
    if (key.count != _rank)
        [NSException raise:NSRangeException format:@"MLMultiArray: %lu subscripts for rank %lu",
                                                   (unsigned long)key.count, (unsigned long)_rank];
    NSInteger offset = 0;
    for (NSUInteger i = 0; i < _rank; i++) {
        NSInteger k = key[i].integerValue;
        if (k < 0 || k >= _shapeValues[i])
            [NSException raise:NSRangeException format:@"MLMultiArray: subscript %ld out of %ld in dimension %lu",
                                                       (long)k, (long)_shapeValues[i], (unsigned long)i];
        offset += k * _strideValues[i];
    }
    return offset;
}

- (NSNumber *)numberAtOffset:(NSInteger)offset {
    switch (_dataType) {
    case MLMultiArrayDataTypeDouble: return @(((double *)_bytes)[offset]);
    case MLMultiArrayDataTypeFloat32: return @(((float *)_bytes)[offset]);
    case MLMultiArrayDataTypeFloat16: return @((float)((_Float16 *)_bytes)[offset]);
    case MLMultiArrayDataTypeInt32: return @(((int32_t *)_bytes)[offset]);
    }
    return @0;
}

- (void)setNumber:(NSNumber *)obj atOffset:(NSInteger)offset {
    switch (_dataType) {
    case MLMultiArrayDataTypeDouble: ((double *)_bytes)[offset] = obj.doubleValue; break;
    case MLMultiArrayDataTypeFloat32: ((float *)_bytes)[offset] = obj.floatValue; break;
    case MLMultiArrayDataTypeFloat16: ((_Float16 *)_bytes)[offset] = (_Float16)obj.floatValue; break;
    case MLMultiArrayDataTypeInt32: ((int32_t *)_bytes)[offset] = obj.intValue; break;
    }
}

- (NSNumber *)objectAtIndexedSubscript:(NSInteger)idx {
    return [self numberAtOffset:[self offsetOfIndex:idx]];
}

- (NSNumber *)objectForKeyedSubscript:(NSArray<NSNumber *> *)key {
    return [self numberAtOffset:[self offsetOfKey:key]];
}

- (void)setObject:(NSNumber *)obj atIndexedSubscript:(NSInteger)idx {
    [self setNumber:obj atOffset:[self offsetOfIndex:idx]];
}

- (void)setObject:(NSNumber *)obj forKeyedSubscript:(NSArray<NSNumber *> *)key {
    [self setNumber:obj atOffset:[self offsetOfKey:key]];
}

/* The size of the storage the strides reach, in bytes. */
- (NSInteger)storageSize {
    NSInteger last = 0;
    for (NSUInteger i = 0; i < _rank; i++)
        last += (_shapeValues[i] - 1) * _strideValues[i];
    return (last + 1) * (NSInteger)elementSize(_dataType);
}

- (void)getBytesWithHandler:(void (NS_NOESCAPE ^)(const void *, NSInteger))handler {
    handler(_bytes, [self storageSize]);
}

- (void)getMutableBytesWithHandler:(void (NS_NOESCAPE ^)(void *, NSInteger, NSArray<NSNumber *> *))handler {
    handler(_bytes, [self storageSize], _strides);
}

- (void)encodeWithCoder:(NSCoder *)coder {
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)_count * elementSize(_dataType)];
    for (NSInteger i = 0; i < _count; i++)
        memcpy((char *)data.mutableBytes + (NSUInteger)i * elementSize(_dataType),
               (char *)_bytes + (NSUInteger)[self offsetOfIndex:i] * elementSize(_dataType), elementSize(_dataType));
    [coder encodeObject:_shape forKey:@"shape"];
    [coder encodeInteger:_dataType forKey:@"dataType"];
    [coder encodeObject:data forKey:@"data"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    NSArray *shape = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSNumber class], nil]
                                           forKey:@"shape"];
    NSData *data = [coder decodeObjectOfClass:[NSData class] forKey:@"data"];
    self = [self initWithShape:shape ?: @[] dataType:[coder decodeIntegerForKey:@"dataType"] error:NULL];
    if (self == nil || data.length != (NSUInteger)_count * elementSize(_dataType))
        return nil;
    memcpy(_bytes, data.bytes, data.length);
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<MLMultiArray shape %@, data type %ld>", _shape, (long)_dataType];
}

@end
