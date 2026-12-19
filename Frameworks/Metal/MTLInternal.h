/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Inside Metal only (not installed): what the descriptor files share.
 */
#import <Metal/Metal.h>

/* Each descriptor array copies the descriptors it holds into another
   (MTLDescriptors.m and MTLStageInputOutputDescriptor.m define them). */
@interface MTLRenderPipelineColorAttachmentDescriptorArray (MinkarCopy)
- (void)_copyInto:(MTLRenderPipelineColorAttachmentDescriptorArray *)other;
@end
@interface MTLRenderPassColorAttachmentDescriptorArray (MinkarCopy)
- (void)_copyInto:(MTLRenderPassColorAttachmentDescriptorArray *)other;
@end
@interface MTLPipelineBufferDescriptorArray (MinkarCopy)
- (void)_copyInto:(MTLPipelineBufferDescriptorArray *)other;
@end

/* An array of descriptors by index, as Metal's other arrays: an index not
   set gives a new descriptor with the defaults, kept there; setting one
   keeps a copy. */
#define MTL_MINKAR_DESCRIPTOR_ARRAY(Array, Item) \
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
