/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */
#import <Metal/Metal.h>

/* MINKAR-INTERFACE-UNSOURCED: the strings of these five; no allowed input
   gives them, so each is its own name. */
MTLCommonCounter const MTLCommonCounterTimestamp = @"MTLCommonCounterTimestamp";
MTLCommonCounterSet const MTLCommonCounterSetTimestamp = @"MTLCommonCounterSetTimestamp";
MTLDeviceNotificationName const MTLDeviceWasAddedNotification = @"MTLDeviceWasAddedNotification";
MTLDeviceNotificationName const MTLDeviceRemovalRequestedNotification = @"MTLDeviceRemovalRequestedNotification";
MTLDeviceNotificationName const MTLDeviceWasRemovedNotification = @"MTLDeviceWasRemovedNotification";

/* The observer only stands for the registration: no device is ever added
   or removed, so its handler is kept and never called. */
@interface _MTLDeviceObserver : NSObject
@property (nonatomic, copy) MTLDeviceNotificationHandler handler;
@end

@implementation _MTLDeviceObserver
@end

NSArray<id<MTLDevice>> *MTLCopyAllDevicesWithObserver(id<NSObject> *observer, MTLDeviceNotificationHandler handler) {
    if (observer != NULL) {
        _MTLDeviceObserver *o = [[_MTLDeviceObserver alloc] init];
        o.handler = handler;
        *observer = o;
    }
    return MTLCopyAllDevices();
}

@implementation MTLArgumentDescriptor

+ (MTLArgumentDescriptor *)argumentDescriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _textureType = MTLTextureType2D;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLArgumentDescriptor *copy = [[[self class] alloc] init];
    copy.dataType = self.dataType;
    copy.index = self.index;
    copy.arrayLength = self.arrayLength;
    copy.access = self.access;
    copy.textureType = self.textureType;
    copy.constantBlockAlignment = self.constantBlockAlignment;
    return copy;
}

@end

/* A sample buffer attachment and the arrays that hand them out: an
   attachment asked for is made the first time, as the render pass's. */
#define ATTACHMENT(Name) \
@implementation Name \
- (id)copyWithZone:(NSZone *)zone { \
    Name *copy = [[[self class] alloc] init]; \
    copy.sampleBuffer = self.sampleBuffer; \
    copy.startOfEncoderSampleIndex = self.startOfEncoderSampleIndex; \
    copy.endOfEncoderSampleIndex = self.endOfEncoderSampleIndex; \
    return copy; \
} \
@end \
@implementation Name##Array { \
    NSMutableDictionary<NSNumber *, Name *> *_attachments; \
} \
- (instancetype)init { \
    if ((self = [super init]) != nil) \
        _attachments = [NSMutableDictionary dictionary]; \
    return self; \
} \
- (Name *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex { \
    Name *attachment = _attachments[@(attachmentIndex)]; \
    if (attachment == nil) \
        _attachments[@(attachmentIndex)] = attachment = [[Name alloc] init]; \
    return attachment; \
} \
- (void)setObject:(Name *)attachment atIndexedSubscript:(NSUInteger)attachmentIndex { \
    if (attachment == nil) \
        [_attachments removeObjectForKey:@(attachmentIndex)]; \
    else \
        _attachments[@(attachmentIndex)] = [attachment copy]; \
} \
- (void)_copyTo:(Name##Array *)other { \
    for (NSNumber *key in _attachments) \
        other->_attachments[key] = [_attachments[key] copy]; \
} \
@end

@interface MTLBlitPassSampleBufferAttachmentDescriptorArray ()
- (void)_copyTo:(MTLBlitPassSampleBufferAttachmentDescriptorArray *)other;
@end
@interface MTLComputePassSampleBufferAttachmentDescriptorArray ()
- (void)_copyTo:(MTLComputePassSampleBufferAttachmentDescriptorArray *)other;
@end

ATTACHMENT(MTLBlitPassSampleBufferAttachmentDescriptor)
ATTACHMENT(MTLComputePassSampleBufferAttachmentDescriptor)

@implementation MTLBlitPassDescriptor

+ (MTLBlitPassDescriptor *)blitPassDescriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _sampleBufferAttachments = [[MTLBlitPassSampleBufferAttachmentDescriptorArray alloc] init];
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLBlitPassDescriptor *copy = [[[self class] alloc] init];
    [self.sampleBufferAttachments _copyTo:copy.sampleBufferAttachments];
    return copy;
}

@end

@implementation MTLComputePassDescriptor

+ (MTLComputePassDescriptor *)computePassDescriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _sampleBufferAttachments = [[MTLComputePassSampleBufferAttachmentDescriptorArray alloc] init];
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLComputePassDescriptor *copy = [[[self class] alloc] init];
    copy.dispatchType = self.dispatchType;
    [self.sampleBufferAttachments _copyTo:copy.sampleBufferAttachments];
    return copy;
}

@end

@implementation MTLCommandQueueDescriptor

/* 64 command buffers, as a queue made without a count has (the
   documentation of newCommandQueue). */
- (instancetype)init {
    if ((self = [super init]) != nil)
        /* The documentation of newCommandQueue: up to 64 command buffers
           (from the session's knowledge of that page; the audit is to
           check it). */
        _maxCommandBufferCount = 64;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLCommandQueueDescriptor *copy = [[[self class] alloc] init];
    copy.maxCommandBufferCount = self.maxCommandBufferCount;
    copy.logState = self.logState;
    return copy;
}

@end

@implementation MTLCounterSampleBufferDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _label = @"";
        _storageMode = MTLStorageModeShared;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLCounterSampleBufferDescriptor *copy = [[[self class] alloc] init];
    copy.counterSet = self.counterSet;
    copy.label = self.label;
    copy.storageMode = self.storageMode;
    copy.sampleCount = self.sampleCount;
    return copy;
}

@end

@implementation MTLIndirectCommandBufferDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLIndirectCommandBufferDescriptor *copy = [[[self class] alloc] init];
    copy.commandTypes = self.commandTypes;
    copy.inheritPipelineState = self.inheritPipelineState;
    copy.inheritBuffers = self.inheritBuffers;
    copy.maxVertexBufferBindCount = self.maxVertexBufferBindCount;
    copy.maxFragmentBufferBindCount = self.maxFragmentBufferBindCount;
    copy.maxKernelBufferBindCount = self.maxKernelBufferBindCount;
    copy.maxKernelThreadgroupMemoryBindCount = self.maxKernelThreadgroupMemoryBindCount;
    copy.supportRayTracing = self.supportRayTracing;
    return copy;
}

@end

@implementation MTLLogStateDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLLogStateDescriptor *copy = [[[self class] alloc] init];
    copy.level = self.level;
    copy.bufferSize = self.bufferSize;
    return copy;
}

@end
