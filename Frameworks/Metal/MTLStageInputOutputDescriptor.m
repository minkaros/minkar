/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A compute pipeline's settings and its stage input (KeePassXC 2.8.0
 * links MTLComputePipelineDescriptor and MTLStageInputOutputDescriptor).
 * Only settings: no Metal device is driven yet, so no pipeline is made
 * from them. Defaults as the documentation gives them.
 */
#import "MTLStageInputOutputDescriptor.h"

@implementation MTLBufferLayoutDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _stride = 0;
        _stepFunction = MTLStepFunctionPerVertex;
        _stepRate = 1;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLBufferLayoutDescriptor *copy = [[[self class] alloc] init];
    copy.stride = self.stride;
    copy.stepFunction = self.stepFunction;
    copy.stepRate = self.stepRate;
    return copy;
}

@end

@implementation MTLAttributeDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _format = MTLAttributeFormatInvalid;
        _offset = 0;
        _bufferIndex = 0;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLAttributeDescriptor *copy = [[[self class] alloc] init];
    copy.format = self.format;
    copy.offset = self.offset;
    copy.bufferIndex = self.bufferIndex;
    return copy;
}

@end

@implementation MTLPipelineBufferDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLPipelineBufferDescriptor *copy = [[[self class] alloc] init];
    copy.mutability = self.mutability;
    return copy;
}

@end

/* An array of descriptors by index: an index not set gives a new
   descriptor with the defaults, kept there; setting one keeps a copy. */
#define STAGE_DESCRIPTOR_ARRAY(Array, Item) \
@implementation Array { \
    NSMutableDictionary<NSNumber *, Item *> *_items; \
} \
- (instancetype)init { \
    if ((self = [super init]) != nil) \
        _items = [NSMutableDictionary dictionary]; \
    return self; \
} \
- (Item *)objectAtIndexedSubscript:(NSUInteger)index { \
    Item *item = _items[@(index)]; \
    if (item == nil) \
        _items[@(index)] = item = [[Item alloc] init]; \
    return item; \
} \
- (void)setObject:(Item *)item atIndexedSubscript:(NSUInteger)index { \
    if (item != nil) \
        _items[@(index)] = [item copy]; \
    else \
        [_items removeObjectForKey:@(index)]; \
} \
- (void)_copyInto:(Array *)other { \
    for (NSNumber *key in _items) \
        other[[key unsignedIntegerValue]] = _items[key]; \
} \
@end

@interface MTLBufferLayoutDescriptorArray ()
- (void)_copyInto:(MTLBufferLayoutDescriptorArray *)other;
@end
@interface MTLAttributeDescriptorArray ()
- (void)_copyInto:(MTLAttributeDescriptorArray *)other;
@end
@interface MTLPipelineBufferDescriptorArray ()
- (void)_copyInto:(MTLPipelineBufferDescriptorArray *)other;
@end

STAGE_DESCRIPTOR_ARRAY(MTLBufferLayoutDescriptorArray, MTLBufferLayoutDescriptor)
STAGE_DESCRIPTOR_ARRAY(MTLAttributeDescriptorArray, MTLAttributeDescriptor)
STAGE_DESCRIPTOR_ARRAY(MTLPipelineBufferDescriptorArray, MTLPipelineBufferDescriptor)

@implementation MTLStageInputOutputDescriptor

+ (MTLStageInputOutputDescriptor *)stageInputOutputDescriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        [self reset];
    return self;
}

- (void)reset {
    _layouts = [[MTLBufferLayoutDescriptorArray alloc] init];
    _attributes = [[MTLAttributeDescriptorArray alloc] init];
    _indexType = MTLIndexTypeUInt16;
    _indexBufferIndex = 0;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLStageInputOutputDescriptor *copy = [[[self class] alloc] init];
    [_layouts _copyInto:copy->_layouts];
    [_attributes _copyInto:copy->_attributes];
    copy->_indexType = _indexType;
    copy->_indexBufferIndex = _indexBufferIndex;
    return copy;
}

@end

@implementation MTLComputePipelineDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        [self reset];
    return self;
}

- (void)reset {
    _label = nil;
    _computeFunction = nil;
    _threadGroupSizeIsMultipleOfThreadExecutionWidth = NO;
    _maxTotalThreadsPerThreadgroup = 0;
    _stageInputDescriptor = nil;
    _buffers = [[MTLPipelineBufferDescriptorArray alloc] init];
    _supportIndirectCommandBuffers = NO;
    _binaryArchives = nil;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLComputePipelineDescriptor *copy = [[[self class] alloc] init];
    copy.label = _label;
    copy.computeFunction = _computeFunction;
    copy.threadGroupSizeIsMultipleOfThreadExecutionWidth = _threadGroupSizeIsMultipleOfThreadExecutionWidth;
    copy.maxTotalThreadsPerThreadgroup = _maxTotalThreadsPerThreadgroup;
    copy.stageInputDescriptor = _stageInputDescriptor;
    [_buffers _copyInto:copy->_buffers];
    copy.supportIndirectCommandBuffers = _supportIndirectCommandBuffers;
    copy.binaryArchives = _binaryArchives;
    return copy;
}

@end
