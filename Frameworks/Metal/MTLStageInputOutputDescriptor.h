/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A compute pipeline's settings, and the stage input it reads its data
 * through. The enums' numbers are those the public developer
 * documentation declares for each case (MTLStepFunction, MTLIndexType,
 * MTLMutability; MTLAttributeFormat numbers its cases as MTLVertexFormat
 * does), written without network access; to be checked by the audit.
 */
#import <Metal/MTLDescriptors.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MTLAttributeFormat) {
    MTLAttributeFormatInvalid = 0, MTLAttributeFormatUChar4 = 3, MTLAttributeFormatUChar4Normalized = 9,
    MTLAttributeFormatFloat = 28, MTLAttributeFormatFloat2 = 29, MTLAttributeFormatFloat3 = 30,
    MTLAttributeFormatFloat4 = 31,
};
typedef NS_ENUM(NSUInteger, MTLStepFunction) {
    MTLStepFunctionConstant = 0, MTLStepFunctionPerVertex = 1, MTLStepFunctionPerInstance = 2,
    MTLStepFunctionPerPatch = 3, MTLStepFunctionPerPatchControlPoint = 4,
    MTLStepFunctionThreadPositionInGridX = 5, MTLStepFunctionThreadPositionInGridY = 6,
    MTLStepFunctionThreadPositionInGridXIndexed = 7, MTLStepFunctionThreadPositionInGridYIndexed = 8,
};
typedef NS_ENUM(NSUInteger, MTLIndexType) { MTLIndexTypeUInt16 = 0, MTLIndexTypeUInt32 = 1 };
typedef NS_ENUM(NSUInteger, MTLMutability) { MTLMutabilityDefault = 0, MTLMutabilityMutable = 1, MTLMutabilityImmutable = 2 };

@interface MTLBufferLayoutDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) NSUInteger stride;
@property (nonatomic, assign) MTLStepFunction stepFunction;
@property (nonatomic, assign) NSUInteger stepRate;
@end

@interface MTLBufferLayoutDescriptorArray : NSObject
- (MTLBufferLayoutDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
- (void)setObject:(nullable MTLBufferLayoutDescriptor *)bufferDesc atIndexedSubscript:(NSUInteger)index;
@end

@interface MTLAttributeDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLAttributeFormat format;
@property (nonatomic, assign) NSUInteger offset;
@property (nonatomic, assign) NSUInteger bufferIndex;
@end

@interface MTLAttributeDescriptorArray : NSObject
- (MTLAttributeDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
- (void)setObject:(nullable MTLAttributeDescriptor *)attributeDesc atIndexedSubscript:(NSUInteger)index;
@end

@interface MTLStageInputOutputDescriptor : NSObject <NSCopying>
+ (MTLStageInputOutputDescriptor *)stageInputOutputDescriptor;
@property (readonly) MTLBufferLayoutDescriptorArray *layouts;
@property (readonly) MTLAttributeDescriptorArray *attributes;
@property (nonatomic, assign) MTLIndexType indexType;
@property (nonatomic, assign) NSUInteger indexBufferIndex;
- (void)reset;
@end

@interface MTLPipelineBufferDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLMutability mutability;
@end

@interface MTLPipelineBufferDescriptorArray : NSObject
- (MTLPipelineBufferDescriptor *)objectAtIndexedSubscript:(NSUInteger)bufferIndex;
- (void)setObject:(nullable MTLPipelineBufferDescriptor *)buffer atIndexedSubscript:(NSUInteger)bufferIndex;
@end

@interface MTLComputePipelineDescriptor : NSObject <NSCopying>
@property (nullable, copy) NSString *label;
@property (nullable, strong) id<MTLFunction> computeFunction;
@property (nonatomic) BOOL threadGroupSizeIsMultipleOfThreadExecutionWidth;
@property (nonatomic) NSUInteger maxTotalThreadsPerThreadgroup;
@property (nullable, copy) MTLStageInputOutputDescriptor *stageInputDescriptor;
@property (readonly) MTLPipelineBufferDescriptorArray *buffers;
@property (nonatomic) BOOL supportIndirectCommandBuffers;
@property (nullable, copy, nonatomic) NSArray<id<MTLBinaryArchive>> *binaryArchives;
- (void)reset;
@end

NS_ASSUME_NONNULL_END
