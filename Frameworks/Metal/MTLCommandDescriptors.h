/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * More of Metal's descriptors (VSCodium imports them, 19 Dec 2026):
 * arguments, blit and compute passes, command queues, counter sample
 * buffers, indirect command buffers and log states, with the devices'
 * counters and their observers. The enumerations whose values no allowed
 * input gives are types only: their properties start at 0 and hold what
 * they are given.
 */
#import <Foundation/Foundation.h>
#import <Metal/MTLDescriptors.h>
NS_ASSUME_NONNULL_BEGIN

typedef NSUInteger MTLDataType;
typedef NSUInteger MTLBindingAccess;
typedef NSUInteger MTLDispatchType;
typedef NSUInteger MTLIndirectCommandType;
typedef NSInteger MTLLogLevel;

@protocol MTLCounterSet;
@protocol MTLCounterSampleBuffer;
@protocol MTLLogState;

/* The common counters and counter sets. */
typedef NSString *MTLCommonCounter NS_STRING_ENUM;
typedef NSString *MTLCommonCounterSet NS_STRING_ENUM;
FOUNDATION_EXPORT MTLCommonCounter const MTLCommonCounterTimestamp;
FOUNDATION_EXPORT MTLCommonCounterSet const MTLCommonCounterSetTimestamp;

/* Devices coming and going. */
typedef NSString *MTLDeviceNotificationName NS_STRING_ENUM;
FOUNDATION_EXPORT MTLDeviceNotificationName const MTLDeviceWasAddedNotification;
FOUNDATION_EXPORT MTLDeviceNotificationName const MTLDeviceRemovalRequestedNotification;
FOUNDATION_EXPORT MTLDeviceNotificationName const MTLDeviceWasRemovedNotification;
typedef void (^MTLDeviceNotificationHandler)(id<MTLDevice> device, MTLDeviceNotificationName notifyName);

/* The devices, as MTLCopyAllDevices gives them, and an observer whose
   handler is called when one is added or removed. Minkar's devices never
   come or go, so the handler is never called. */
FOUNDATION_EXPORT NSArray<id<MTLDevice>> *MTLCopyAllDevicesWithObserver(id<NSObject> _Nullable *_Nonnull observer,
                                                                        MTLDeviceNotificationHandler handler);

@interface MTLArgumentDescriptor : NSObject <NSCopying>
+ (MTLArgumentDescriptor *)argumentDescriptor;
@property (nonatomic) MTLDataType dataType;
@property (nonatomic) NSUInteger index;
@property (nonatomic) NSUInteger arrayLength;
@property (nonatomic) MTLBindingAccess access;
@property (nonatomic) MTLTextureType textureType;
@property (nonatomic) NSUInteger constantBlockAlignment;
@end

@interface MTLBlitPassSampleBufferAttachmentDescriptor : NSObject <NSCopying>
@property (nonatomic, strong, nullable) id<MTLCounterSampleBuffer> sampleBuffer;
@property (nonatomic) NSUInteger startOfEncoderSampleIndex;
@property (nonatomic) NSUInteger endOfEncoderSampleIndex;
@end

@interface MTLBlitPassSampleBufferAttachmentDescriptorArray : NSObject
- (MTLBlitPassSampleBufferAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex;
- (void)setObject:(nullable MTLBlitPassSampleBufferAttachmentDescriptor *)attachment
    atIndexedSubscript:(NSUInteger)attachmentIndex;
@end

@interface MTLBlitPassDescriptor : NSObject <NSCopying>
+ (MTLBlitPassDescriptor *)blitPassDescriptor;
@property (readonly) MTLBlitPassSampleBufferAttachmentDescriptorArray *sampleBufferAttachments;
@end

@interface MTLComputePassSampleBufferAttachmentDescriptor : NSObject <NSCopying>
@property (nonatomic, strong, nullable) id<MTLCounterSampleBuffer> sampleBuffer;
@property (nonatomic) NSUInteger startOfEncoderSampleIndex;
@property (nonatomic) NSUInteger endOfEncoderSampleIndex;
@end

@interface MTLComputePassSampleBufferAttachmentDescriptorArray : NSObject
- (MTLComputePassSampleBufferAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex;
- (void)setObject:(nullable MTLComputePassSampleBufferAttachmentDescriptor *)attachment
    atIndexedSubscript:(NSUInteger)attachmentIndex;
@end

@interface MTLComputePassDescriptor : NSObject <NSCopying>
+ (MTLComputePassDescriptor *)computePassDescriptor;
@property (nonatomic) MTLDispatchType dispatchType;
@property (readonly) MTLComputePassSampleBufferAttachmentDescriptorArray *sampleBufferAttachments;
@end

@interface MTLCommandQueueDescriptor : NSObject <NSCopying>
@property (nonatomic) NSUInteger maxCommandBufferCount;
@property (nonatomic, strong, nullable) id<MTLLogState> logState;
@end

@interface MTLCounterSampleBufferDescriptor : NSObject <NSCopying>
@property (nonatomic, strong, nullable) id<MTLCounterSet> counterSet;
@property (nonatomic, copy) NSString *label;
@property (nonatomic) MTLStorageMode storageMode;
@property (nonatomic) NSUInteger sampleCount;
@end

@interface MTLIndirectCommandBufferDescriptor : NSObject <NSCopying>
@property (nonatomic) MTLIndirectCommandType commandTypes;
@property (nonatomic) BOOL inheritPipelineState;
@property (nonatomic) BOOL inheritBuffers;
@property (nonatomic) NSUInteger maxVertexBufferBindCount;
@property (nonatomic) NSUInteger maxFragmentBufferBindCount;
@property (nonatomic) NSUInteger maxKernelBufferBindCount;
@property (nonatomic) NSUInteger maxKernelThreadgroupMemoryBindCount;
@property (nonatomic) BOOL supportRayTracing;
@end

@interface MTLLogStateDescriptor : NSObject <NSCopying>
@property (nonatomic) MTLLogLevel level;
@property (nonatomic) NSInteger bufferSize;
@end

NS_ASSUME_NONNULL_END
