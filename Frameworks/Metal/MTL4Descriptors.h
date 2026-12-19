/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Metal 4's descriptors (UTM imports them, 19 Dec 2026, group
 * cr/iina-utm-libs): argument tables, commit options, compilers, counter
 * heaps, libraries and their functions, compute and render pipelines,
 * render passes.
 *
 * Written in a clean room from the public developer documentation of
 * Metal 4 (each class's page: its superclass, properties and the defaults
 * the pages give), without network access to fetch the pages; to be
 * checked by the audit. Which classes: UTM's symbol list
 * (~/iina-utm-libs-importados.tsv); the superclasses and the classes their
 * properties hold come with them. Nothing from the vendor's SDK.
 *
 * As in MTLMoreDescriptors.h, the enumerations are types only: their
 * properties start at 0 and hold what they are given. There is no Metal
 * device, so nothing made from these descriptors exists: a commit's
 * feedback handlers are kept and never called.
 */
#import <Foundation/Foundation.h>
#import <Metal/MTLDescriptors.h>
#import <Metal/MTLMoreDescriptors.h>
NS_ASSUME_NONNULL_BEGIN

@protocol MTL4CommitFeedback;
@protocol MTL4PipelineDataSetSerializer;
@protocol MTLRasterizationRateMap;

typedef NSInteger MTL4CounterHeapType;
typedef NSInteger MTLShaderValidation;
typedef NSUInteger MTL4ShaderReflection;
typedef NSInteger MTL4IndirectCommandBufferSupportState;
typedef NSInteger MTL4AlphaToCoverageState;
typedef NSInteger MTL4AlphaToOneState;
typedef NSInteger MTL4BlendState;
typedef NSInteger MTL4LogicalToPhysicalColorAttachmentMappingState;
typedef NSUInteger MTLPrimitiveTopologyClass;
typedef NSUInteger MTLVisibilityResultType;

/* --------------------------------------------------------- argument tables */

@interface MTL4ArgumentTableDescriptor : NSObject <NSCopying>
@property (nonatomic) NSUInteger maxBufferBindCount;
@property (nonatomic) NSUInteger maxTextureBindCount;
@property (nonatomic) NSUInteger maxSamplerStateBindCount;
@property (nonatomic) BOOL initializeBindings;
@property (nonatomic) BOOL supportAttributeStrides;
@property (nullable, copy, nonatomic) NSString *label;
@end

/* ------------------------------------------------------------- commits */

typedef void (^MTL4CommitFeedbackHandler)(id<MTL4CommitFeedback> commitFeedback);

@interface MTL4CommitOptions : NSObject
- (void)addFeedbackHandler:(MTL4CommitFeedbackHandler)block;
@end

/* ----------------------------------------------------------- compilers */

@interface MTL4CompilerDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSString *label;
@property (nullable, strong, nonatomic) id<MTL4PipelineDataSetSerializer> pipelineDataSetSerializer;
@end

@interface MTL4CounterHeapDescriptor : NSObject <NSCopying>
@property (nonatomic) MTL4CounterHeapType type;
@property (nonatomic) NSUInteger count;
@end

/* ------------------------------------------------- libraries, functions */

@interface MTL4LibraryDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSString *source;
@property (nullable, copy, nonatomic) MTLCompileOptions *options;
@property (nullable, copy, nonatomic) NSString *name;
@end

@interface MTL4FunctionDescriptor : NSObject <NSCopying>
@end

@interface MTL4LibraryFunctionDescriptor : MTL4FunctionDescriptor
@property (nullable, copy, nonatomic) NSString *name;
@property (nullable, strong, nonatomic) id<MTLLibrary> library;
@end

@interface MTL4StaticLinkingDescriptor : NSObject <NSCopying>
@property (copy, nonatomic) NSArray<MTL4FunctionDescriptor *> *functionDescriptors;
@property (copy, nonatomic) NSArray<MTL4FunctionDescriptor *> *privateFunctionDescriptors;
@property (copy, nonatomic) NSDictionary<NSString *, NSArray<MTL4FunctionDescriptor *> *> *groups;
@end

/* ----------------------------------------------------------- pipelines */

@interface MTL4PipelineOptions : NSObject <NSCopying>
@property (nonatomic) MTLShaderValidation shaderValidation;
@property (nonatomic) MTL4ShaderReflection shaderReflection;
@end

@interface MTL4PipelineDescriptor : NSObject <NSCopying>
@property (nullable, copy, nonatomic) NSString *label;
@property (nullable, copy, nonatomic) MTL4PipelineOptions *options;
@end

@interface MTL4ComputePipelineDescriptor : MTL4PipelineDescriptor
@property (nullable, copy, nonatomic) MTL4FunctionDescriptor *computeFunctionDescriptor;
@property (nonatomic) BOOL threadGroupSizeIsMultipleOfThreadExecutionWidth;
@property (nonatomic) NSUInteger maxTotalThreadsPerThreadgroup;
@property (nonatomic) MTLSize requiredThreadsPerThreadgroup;
@property (nonatomic) BOOL supportBinaryLinking;
@property (nullable, copy, nonatomic) MTL4StaticLinkingDescriptor *staticLinkingDescriptor;
@property (nonatomic) MTL4IndirectCommandBufferSupportState supportIndirectCommandBuffers;
- (void)reset;
@end

/* The blend settings start as a render pipeline's do (MTLDescriptors.m):
   one times the source plus zero times the destination, every channel
   written. */
@interface MTL4RenderPipelineColorAttachmentDescriptor : NSObject <NSCopying>
@property (nonatomic) MTLPixelFormat pixelFormat;
@property (nonatomic) MTL4BlendState blendingState;
@property (nonatomic) MTLBlendFactor sourceRGBBlendFactor;
@property (nonatomic) MTLBlendFactor destinationRGBBlendFactor;
@property (nonatomic) MTLBlendOperation rgbBlendOperation;
@property (nonatomic) MTLBlendFactor sourceAlphaBlendFactor;
@property (nonatomic) MTLBlendFactor destinationAlphaBlendFactor;
@property (nonatomic) MTLBlendOperation alphaBlendOperation;
@property (nonatomic) MTLColorWriteMask writeMask;
@end

@interface MTL4RenderPipelineColorAttachmentDescriptorArray : NSObject <NSCopying>
- (MTL4RenderPipelineColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex;
- (void)setObject:(nullable MTL4RenderPipelineColorAttachmentDescriptor *)attachment
    atIndexedSubscript:(NSUInteger)attachmentIndex;
- (void)reset;
@end

@interface MTL4RenderPipelineDescriptor : MTL4PipelineDescriptor
@property (nullable, copy, nonatomic) MTL4FunctionDescriptor *vertexFunctionDescriptor;
@property (nullable, copy, nonatomic) MTL4FunctionDescriptor *fragmentFunctionDescriptor;
@property (nullable, copy, nonatomic) MTLVertexDescriptor *vertexDescriptor;
@property (nonatomic) NSUInteger rasterSampleCount;
@property (nonatomic) MTL4AlphaToCoverageState alphaToCoverageState;
@property (nonatomic) MTL4AlphaToOneState alphaToOneState;
@property (getter=isRasterizationEnabled, nonatomic) BOOL rasterizationEnabled;
@property (nonatomic) NSUInteger maxVertexAmplificationCount;
@property (readonly) MTL4RenderPipelineColorAttachmentDescriptorArray *colorAttachments;
@property (nonatomic) MTLPrimitiveTopologyClass inputPrimitiveTopology;
@property (nullable, copy, nonatomic) MTL4StaticLinkingDescriptor *vertexStaticLinkingDescriptor;
@property (nullable, copy, nonatomic) MTL4StaticLinkingDescriptor *fragmentStaticLinkingDescriptor;
@property (nonatomic) BOOL supportVertexBinaryLinking;
@property (nonatomic) BOOL supportFragmentBinaryLinking;
@property (nonatomic) MTL4LogicalToPhysicalColorAttachmentMappingState colorAttachmentMappingState;
@property (nonatomic) MTL4IndirectCommandBufferSupportState supportIndirectCommandBuffers;
- (void)reset;
@end

/* --------------------------------------------------------- render passes */

@interface MTL4RenderPassDescriptor : NSObject <NSCopying>
@property (readonly) MTLRenderPassColorAttachmentDescriptorArray *colorAttachments;
@property (copy, null_resettable, nonatomic) MTLRenderPassDepthAttachmentDescriptor *depthAttachment;
@property (copy, null_resettable, nonatomic) MTLRenderPassStencilAttachmentDescriptor *stencilAttachment;
@property (nonatomic) NSUInteger renderTargetArrayLength;
@property (nonatomic) NSUInteger imageblockSampleLength;
@property (nonatomic) NSUInteger threadgroupMemoryLength;
@property (nonatomic) NSUInteger tileWidth;
@property (nonatomic) NSUInteger tileHeight;
@property (nonatomic) NSUInteger defaultRasterSampleCount;
@property (nonatomic) NSUInteger renderTargetWidth;
@property (nonatomic) NSUInteger renderTargetHeight;
@property (nullable, strong, nonatomic) id<MTLRasterizationRateMap> rasterizationRateMap;
@property (nullable, strong, nonatomic) id<MTLBuffer> visibilityResultBuffer;
@property (nonatomic) MTLVisibilityResultType visibilityResultType;
@property (nonatomic) BOOL supportColorAttachmentMapping;
- (void)setSamplePositions:(const MTLSamplePosition *_Nullable)positions count:(NSUInteger)count;
- (NSUInteger)getSamplePositions:(MTLSamplePosition *_Nullable)positions count:(NSUInteger)count;
@end

NS_ASSUME_NONNULL_END
