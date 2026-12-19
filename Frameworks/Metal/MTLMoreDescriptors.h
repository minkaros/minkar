/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * More of Metal's descriptors (UTM imports them, 19 Dec 2026, group
 * cr/iina-utm-libs): functions and linked functions, binary archives,
 * heaps, residency sets, resource view pools, texture views, shared
 * texture handles, acceleration structures and their passes, function
 * tables, tile and mesh render pipelines.
 *
 * Written in a clean room from the public developer documentation of
 * Metal (each class's page: its superclass, properties, class methods and
 * the defaults the pages give), without network access to fetch the
 * pages; to be checked by the audit. Which classes: UTM's symbol list
 * (~/iina-utm-libs-importados.tsv). Nothing from the vendor's SDK.
 *
 * The enumerations these descriptors use are types only, as in
 * MTLCommandDescriptors.h: no allowed input at hand gives their numbers,
 * so their properties start at 0 and hold what they are given. A default
 * the documentation gives as a case of such an enumeration is therefore
 * not set (MTLHeapDescriptor's type, for one).
 */
#import <Foundation/Foundation.h>
#import <Metal/MTLDescriptors.h>
#import <Metal/MTLStageInputOutputDescriptor.h>
#import <Metal/MTLCommandDescriptors.h>
NS_ASSUME_NONNULL_BEGIN

@protocol MTLBuffer;
@protocol MTLLibrary;
@protocol MTLBinaryArchive;
@protocol MTLDynamicLibrary;
@protocol MTLAccelerationStructure;

/* A size in three dimensions, as grids and threadgroups are given. */
typedef struct {
    NSUInteger width, height, depth;
} MTLSize;

static inline MTLSize MTLSizeMake(NSUInteger width, NSUInteger height, NSUInteger depth) {
    MTLSize size = {width, height, depth};
    return size;
}

/* A sample's position within a pixel. */
typedef struct {
    float x, y;
} MTLSamplePosition;

static inline MTLSamplePosition MTLSamplePositionMake(float x, float y) {
    MTLSamplePosition position = {x, y};
    return position;
}

typedef NSUInteger MTLFunctionOptions;
typedef NSUInteger MTLHazardTrackingMode;
typedef NSInteger MTLHeapType;
typedef NSInteger MTLSparsePageSize;
typedef NSUInteger MTLAccelerationStructureUsage;
typedef uint32_t MTLMotionBorderMode;
typedef NSUInteger MTLAccelerationStructureInstanceDescriptorType;

/* The key of a command buffer error's userInfo whose value is the list of
   the buffer's encoders and what each had reached. */
FOUNDATION_EXPORT NSString *const MTLCommandBufferEncoderInfoErrorKey;

/* ------------------------------------------------------------ functions */

@interface MTLFunctionDescriptor : NSObject <NSCopying>
+ (MTLFunctionDescriptor *)functionDescriptor;
@property (nullable, copy, nonatomic) NSString *name;
@property (nullable, copy, nonatomic) NSString *specializedName;
@property (nullable, copy, nonatomic) MTLFunctionConstantValues *constantValues;
@property (nonatomic) MTLFunctionOptions options;
@property (nullable, copy, nonatomic) NSArray<id<MTLBinaryArchive>> *binaryArchives;
@end

@interface MTLIntersectionFunctionDescriptor : MTLFunctionDescriptor <NSCopying>
@end

@interface MTLLinkedFunctions : NSObject <NSCopying>
+ (MTLLinkedFunctions *)linkedFunctions;
@property (nullable, copy, nonatomic) NSArray<id<MTLFunction>> *functions;
@property (nullable, copy, nonatomic) NSArray<id<MTLFunction>> *binaryFunctions;
@property (nullable, copy, nonatomic) NSDictionary<NSString *, NSArray<id<MTLFunction>> *> *groups;
@property (nullable, copy, nonatomic) NSArray<id<MTLFunction>> *privateFunctions;
@end

@interface MTLBinaryArchiveDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSURL *url;
@end

@interface MTLIntersectionFunctionTableDescriptor : NSObject <NSCopying>
+ (MTLIntersectionFunctionTableDescriptor *)intersectionFunctionTableDescriptor;
@property (nonatomic) NSUInteger functionCount;
@end

@interface MTLVisibleFunctionTableDescriptor : NSObject <NSCopying>
+ (MTLVisibleFunctionTableDescriptor *)visibleFunctionTableDescriptor;
@property (nonatomic) NSUInteger functionCount;
@end

/* ------------------------------------------------------------ resources */

/* A heap's resource options are its CPU cache mode and its storage mode
   (MTLResourceOptions' bits for them); other bits given are kept as
   given. Its storage mode starts private, as the documentation says. */
@interface MTLHeapDescriptor : NSObject <NSCopying>
@property (nonatomic) NSUInteger size;
@property (nonatomic) MTLStorageMode storageMode;
@property (nonatomic) MTLCPUCacheMode cpuCacheMode;
@property (nonatomic) MTLSparsePageSize sparsePageSize;
@property (nonatomic) MTLHazardTrackingMode hazardTrackingMode;
@property (nonatomic) MTLResourceOptions resourceOptions;
@property (nonatomic) MTLHeapType type;
@property (nonatomic) MTLSparsePageSize maxCompatiblePlacementSparsePageSize;
@end

@interface MTLResidencySetDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSString *label;
@property (nonatomic) NSUInteger initialCapacity;
@end

@interface MTLResourceViewPoolDescriptor : NSObject <NSCopying>
@property (nonatomic) NSUInteger resourceViewCount;
@property (nullable, copy, nonatomic) NSString *label;
@end

/* A texture view's format, type, levels and slices. */
@interface MTLTextureViewDescriptor : NSObject <NSCopying>
@property (nonatomic) MTLPixelFormat pixelFormat;
@property (nonatomic) MTLTextureType textureType;
@property (nonatomic) NSRange levelRange;
@property (nonatomic) NSRange sliceRange;
@end

/* A texture shared with another process. Only a device makes one; Minkar
   has none, so a handle is only ever decoded, with no device. */
@interface MTLSharedTextureHandle : NSObject <NSSecureCoding>
@property (readonly, nullable) id<MTLDevice> device;
@property (readonly, nullable) NSString *label;
@end

/* ------------------------------------------------ acceleration structures */

@interface MTLAccelerationStructureDescriptor : NSObject <NSCopying>
@property (nonatomic) MTLAccelerationStructureUsage usage;
@end

@interface MTLAccelerationStructureGeometryDescriptor : NSObject <NSCopying>
@property (nonatomic) NSUInteger intersectionFunctionTableOffset;
@property (nonatomic) BOOL opaque;
@property (nonatomic) BOOL allowDuplicateIntersectionFunctionInvocation;
@property (nullable, copy, nonatomic) NSString *label;
@property (nullable, strong, nonatomic) id<MTLBuffer> primitiveDataBuffer;
@property (nonatomic) NSUInteger primitiveDataBufferOffset;
@property (nonatomic) NSUInteger primitiveDataStride;
@property (nonatomic) NSUInteger primitiveDataElementSize;
@end

@interface MTLPrimitiveAccelerationStructureDescriptor : MTLAccelerationStructureDescriptor
+ (instancetype)descriptor;
@property (nullable, copy, nonatomic) NSArray<MTLAccelerationStructureGeometryDescriptor *> *geometryDescriptors;
@property (nonatomic) MTLMotionBorderMode motionStartBorderMode;
@property (nonatomic) MTLMotionBorderMode motionEndBorderMode;
@property (nonatomic) float motionStartTime;
@property (nonatomic) float motionEndTime;
@property (nonatomic) NSUInteger motionKeyframeCount;
@end

@interface MTLAccelerationStructureTriangleGeometryDescriptor : MTLAccelerationStructureGeometryDescriptor
+ (instancetype)descriptor;
@property (nullable, strong, nonatomic) id<MTLBuffer> vertexBuffer;
@property (nonatomic) NSUInteger vertexBufferOffset;
@property (nonatomic) MTLAttributeFormat vertexFormat;
@property (nonatomic) NSUInteger vertexStride;
@property (nullable, strong, nonatomic) id<MTLBuffer> indexBuffer;
@property (nonatomic) NSUInteger indexBufferOffset;
@property (nonatomic) MTLIndexType indexType;
@property (nonatomic) NSUInteger triangleCount;
@property (nullable, strong, nonatomic) id<MTLBuffer> transformationMatrixBuffer;
@property (nonatomic) NSUInteger transformationMatrixBufferOffset;
@end

@interface MTLAccelerationStructureBoundingBoxGeometryDescriptor : MTLAccelerationStructureGeometryDescriptor
+ (instancetype)descriptor;
@property (nullable, strong, nonatomic) id<MTLBuffer> boundingBoxBuffer;
@property (nonatomic) NSUInteger boundingBoxBufferOffset;
@property (nonatomic) NSUInteger boundingBoxStride;
@property (nonatomic) NSUInteger boundingBoxCount;
@end

@interface MTLInstanceAccelerationStructureDescriptor : MTLAccelerationStructureDescriptor
+ (instancetype)descriptor;
@property (nullable, strong, nonatomic) id<MTLBuffer> instanceDescriptorBuffer;
@property (nonatomic) NSUInteger instanceDescriptorBufferOffset;
@property (nonatomic) NSUInteger instanceDescriptorStride;
@property (nonatomic) NSUInteger instanceCount;
@property (nullable, copy, nonatomic) NSArray<id<MTLAccelerationStructure>> *instancedAccelerationStructures;
@property (nonatomic) MTLAccelerationStructureInstanceDescriptorType instanceDescriptorType;
@property (nullable, strong, nonatomic) id<MTLBuffer> motionTransformBuffer;
@property (nonatomic) NSUInteger motionTransformBufferOffset;
@property (nonatomic) NSUInteger motionTransformCount;
@end

@interface MTLAccelerationStructurePassSampleBufferAttachmentDescriptor : NSObject <NSCopying>
@property (nullable, strong, nonatomic) id<MTLCounterSampleBuffer> sampleBuffer;
@property (nonatomic) NSUInteger startOfEncoderSampleIndex;
@property (nonatomic) NSUInteger endOfEncoderSampleIndex;
@end

@interface MTLAccelerationStructurePassSampleBufferAttachmentDescriptorArray : NSObject
- (MTLAccelerationStructurePassSampleBufferAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex;
- (void)setObject:(nullable MTLAccelerationStructurePassSampleBufferAttachmentDescriptor *)attachment
    atIndexedSubscript:(NSUInteger)attachmentIndex;
@end

@interface MTLAccelerationStructurePassDescriptor : NSObject <NSCopying>
+ (MTLAccelerationStructurePassDescriptor *)accelerationStructurePassDescriptor;
@property (readonly) MTLAccelerationStructurePassSampleBufferAttachmentDescriptorArray *sampleBufferAttachments;
@end

/* ----------------------------------------------------- render pipelines */

@interface MTLTileRenderPipelineColorAttachmentDescriptor : NSObject <NSCopying>
@property (nonatomic) MTLPixelFormat pixelFormat;
@end

@interface MTLTileRenderPipelineColorAttachmentDescriptorArray : NSObject
- (MTLTileRenderPipelineColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex;
- (void)setObject:(nullable MTLTileRenderPipelineColorAttachmentDescriptor *)attachment
    atIndexedSubscript:(NSUInteger)attachmentIndex;
@end

@interface MTLTileRenderPipelineDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSString *label;
@property (nullable, strong, nonatomic) id<MTLFunction> tileFunction;
@property (nonatomic) NSUInteger rasterSampleCount;
@property (readonly) MTLTileRenderPipelineColorAttachmentDescriptorArray *colorAttachments;
@property (nonatomic) BOOL threadgroupSizeMatchesTileSize;
@property (readonly) MTLPipelineBufferDescriptorArray *tileBuffers;
@property (nonatomic) NSUInteger maxTotalThreadsPerThreadgroup;
@property (nullable, copy, nonatomic) NSArray<id<MTLBinaryArchive>> *binaryArchives;
@property (copy, nonatomic) NSArray<id<MTLDynamicLibrary>> *preloadedLibraries;
@property (null_resettable, copy, nonatomic) MTLLinkedFunctions *linkedFunctions;
@property (nonatomic) BOOL supportAddingBinaryFunctions;
@property (nonatomic) NSUInteger maxCallStackDepth;
- (void)reset;
@end

@interface MTLMeshRenderPipelineDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSString *label;
@property (nullable, strong, nonatomic) id<MTLFunction> objectFunction;
@property (nullable, strong, nonatomic) id<MTLFunction> meshFunction;
@property (nullable, strong, nonatomic) id<MTLFunction> fragmentFunction;
@property (nonatomic) NSUInteger maxTotalThreadsPerObjectThreadgroup;
@property (nonatomic) NSUInteger maxTotalThreadsPerMeshThreadgroup;
@property (nonatomic) BOOL objectThreadgroupSizeIsMultipleOfThreadExecutionWidth;
@property (nonatomic) BOOL meshThreadgroupSizeIsMultipleOfThreadExecutionWidth;
@property (nonatomic) NSUInteger payloadMemoryLength;
@property (nonatomic) NSUInteger maxTotalThreadgroupsPerMeshGrid;
@property (readonly) MTLPipelineBufferDescriptorArray *objectBuffers;
@property (readonly) MTLPipelineBufferDescriptorArray *meshBuffers;
@property (readonly) MTLPipelineBufferDescriptorArray *fragmentBuffers;
@property (nonatomic) NSUInteger rasterSampleCount;
@property (getter=isAlphaToCoverageEnabled, nonatomic) BOOL alphaToCoverageEnabled;
@property (getter=isAlphaToOneEnabled, nonatomic) BOOL alphaToOneEnabled;
@property (getter=isRasterizationEnabled, nonatomic) BOOL rasterizationEnabled;
@property (nonatomic) NSUInteger maxVertexAmplificationCount;
@property (readonly) MTLRenderPipelineColorAttachmentDescriptorArray *colorAttachments;
@property (nonatomic) MTLPixelFormat depthAttachmentPixelFormat;
@property (nonatomic) MTLPixelFormat stencilAttachmentPixelFormat;
@property (nonatomic) BOOL supportIndirectCommandBuffers;
@property (null_resettable, copy, nonatomic) MTLLinkedFunctions *objectLinkedFunctions;
@property (null_resettable, copy, nonatomic) MTLLinkedFunctions *meshLinkedFunctions;
@property (null_resettable, copy, nonatomic) MTLLinkedFunctions *fragmentLinkedFunctions;
- (void)reset;
@end

NS_ASSUME_NONNULL_END
