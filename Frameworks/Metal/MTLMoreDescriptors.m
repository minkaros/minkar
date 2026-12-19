/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MTLMoreDescriptors.h.
 */
#import "MTLInternal.h"

/* MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026). */
NSString *const MTLCommandBufferEncoderInfoErrorKey = @"MTLCommandBufferEncoderInfoErrorKey";

/* ------------------------------------------------------------ functions */

@implementation MTLFunctionDescriptor

+ (MTLFunctionDescriptor *)functionDescriptor {
    return [[self alloc] init];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLFunctionDescriptor *copy = [[[self class] alloc] init];
    copy.name = _name;
    copy.specializedName = _specializedName;
    copy.constantValues = _constantValues;
    copy.options = _options;
    copy.binaryArchives = _binaryArchives;
    return copy;
}

@end

@implementation MTLIntersectionFunctionDescriptor
@end

@implementation MTLLinkedFunctions

+ (MTLLinkedFunctions *)linkedFunctions {
    return [[self alloc] init];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLLinkedFunctions *copy = [[[self class] alloc] init];
    copy.functions = _functions;
    copy.binaryFunctions = _binaryFunctions;
    copy.groups = _groups;
    copy.privateFunctions = _privateFunctions;
    return copy;
}

@end

@implementation MTLBinaryArchiveDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLBinaryArchiveDescriptor *copy = [[[self class] alloc] init];
    copy.url = _url;
    return copy;
}

@end

@implementation MTLIntersectionFunctionTableDescriptor

+ (MTLIntersectionFunctionTableDescriptor *)intersectionFunctionTableDescriptor {
    return [[self alloc] init];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLIntersectionFunctionTableDescriptor *copy = [[[self class] alloc] init];
    copy.functionCount = _functionCount;
    return copy;
}

@end

@implementation MTLVisibleFunctionTableDescriptor

+ (MTLVisibleFunctionTableDescriptor *)visibleFunctionTableDescriptor {
    return [[self alloc] init];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLVisibleFunctionTableDescriptor *copy = [[[self class] alloc] init];
    copy.functionCount = _functionCount;
    return copy;
}

@end

/* ------------------------------------------------------------ resources */

/* MTLResourceOptions' CPU cache mode is its low four bits and its storage
   mode the four above (MTLDescriptors.h). */
#define CPU_CACHE_MASK ((MTLResourceOptions)0xf)
#define STORAGE_SHIFT 4
#define STORAGE_MASK ((MTLResourceOptions)0xf << STORAGE_SHIFT)

@implementation MTLHeapDescriptor {
    MTLResourceOptions _otherOptions; /* the bits given besides those two */
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _storageMode = MTLStorageModePrivate;
        _cpuCacheMode = MTLCPUCacheModeDefaultCache;
    }
    return self;
}

- (MTLResourceOptions)resourceOptions {
    return _otherOptions | ((MTLResourceOptions)_storageMode << STORAGE_SHIFT) | (MTLResourceOptions)_cpuCacheMode;
}

- (void)setResourceOptions:(MTLResourceOptions)options {
    _cpuCacheMode = (MTLCPUCacheMode)(options & CPU_CACHE_MASK);
    _storageMode = (MTLStorageMode)((options & STORAGE_MASK) >> STORAGE_SHIFT);
    _otherOptions = options & ~(CPU_CACHE_MASK | STORAGE_MASK);
}

- (id)copyWithZone:(NSZone *)zone {
    MTLHeapDescriptor *copy = [[[self class] alloc] init];
    copy.size = _size;
    copy.resourceOptions = self.resourceOptions;
    copy.sparsePageSize = _sparsePageSize;
    copy.hazardTrackingMode = _hazardTrackingMode;
    copy.type = _type;
    copy.maxCompatiblePlacementSparsePageSize = _maxCompatiblePlacementSparsePageSize;
    return copy;
}

@end

@implementation MTLResidencySetDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLResidencySetDescriptor *copy = [[[self class] alloc] init];
    copy.label = _label;
    copy.initialCapacity = _initialCapacity;
    return copy;
}

@end

@implementation MTLResourceViewPoolDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLResourceViewPoolDescriptor *copy = [[[self class] alloc] init];
    copy.resourceViewCount = _resourceViewCount;
    copy.label = _label;
    return copy;
}

@end

@implementation MTLTextureViewDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLTextureViewDescriptor *copy = [[[self class] alloc] init];
    copy.pixelFormat = _pixelFormat;
    copy.textureType = _textureType;
    copy.levelRange = _levelRange;
    copy.sliceRange = _sliceRange;
    return copy;
}

@end

/* The coder keeps the label only: what would name the texture belongs to
   a device, and there is none. */
@implementation MTLSharedTextureHandle {
    NSString *_label;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (id<MTLDevice>)device {
    return nil;
}

- (NSString *)label {
    return _label;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_label forKey:@"label"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init]) != nil) {
        id label = [coder decodeObjectForKey:@"label"];
        _label = [label isKindOfClass:[NSString class]] ? [label copy] : nil;
    }
    return self;
}

@end

/* ------------------------------------------------ acceleration structures */

@implementation MTLAccelerationStructureDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLAccelerationStructureDescriptor *copy = [[[self class] alloc] init];
    copy.usage = _usage;
    return copy;
}

@end

/* Duplicate invocations of an intersection function are allowed unless a
   program says otherwise, as the documentation says. */
@implementation MTLAccelerationStructureGeometryDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        _allowDuplicateIntersectionFunctionInvocation = YES;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLAccelerationStructureGeometryDescriptor *copy = [[[self class] alloc] init];
    copy.intersectionFunctionTableOffset = _intersectionFunctionTableOffset;
    copy.opaque = _opaque;
    copy.allowDuplicateIntersectionFunctionInvocation = _allowDuplicateIntersectionFunctionInvocation;
    copy.label = _label;
    copy.primitiveDataBuffer = _primitiveDataBuffer;
    copy.primitiveDataBufferOffset = _primitiveDataBufferOffset;
    copy.primitiveDataStride = _primitiveDataStride;
    copy.primitiveDataElementSize = _primitiveDataElementSize;
    return copy;
}

@end

/* Motion runs from time 0 to time 1 over one keyframe by default. */
@implementation MTLPrimitiveAccelerationStructureDescriptor

+ (instancetype)descriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _motionStartTime = 0.0f;
        _motionEndTime = 1.0f;
        _motionKeyframeCount = 1;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLPrimitiveAccelerationStructureDescriptor *copy = [super copyWithZone:zone];
    copy.geometryDescriptors = _geometryDescriptors;
    copy.motionStartBorderMode = _motionStartBorderMode;
    copy.motionEndBorderMode = _motionEndBorderMode;
    copy.motionStartTime = _motionStartTime;
    copy.motionEndTime = _motionEndTime;
    copy.motionKeyframeCount = _motionKeyframeCount;
    return copy;
}

@end

/* Vertices are three floats, tightly packed (a stride of 0), by default. */
@implementation MTLAccelerationStructureTriangleGeometryDescriptor

+ (instancetype)descriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _vertexFormat = MTLAttributeFormatFloat3;
        _indexType = MTLIndexTypeUInt16;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLAccelerationStructureTriangleGeometryDescriptor *copy = [super copyWithZone:zone];
    copy.vertexBuffer = _vertexBuffer;
    copy.vertexBufferOffset = _vertexBufferOffset;
    copy.vertexFormat = _vertexFormat;
    copy.vertexStride = _vertexStride;
    copy.indexBuffer = _indexBuffer;
    copy.indexBufferOffset = _indexBufferOffset;
    copy.indexType = _indexType;
    copy.triangleCount = _triangleCount;
    copy.transformationMatrixBuffer = _transformationMatrixBuffer;
    copy.transformationMatrixBufferOffset = _transformationMatrixBufferOffset;
    return copy;
}

@end

/* A bounding box is six floats (its minimum and maximum corners), 24
   bytes: the documented default stride. */
@implementation MTLAccelerationStructureBoundingBoxGeometryDescriptor

+ (instancetype)descriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _boundingBoxStride = 24;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLAccelerationStructureBoundingBoxGeometryDescriptor *copy = [super copyWithZone:zone];
    copy.boundingBoxBuffer = _boundingBoxBuffer;
    copy.boundingBoxBufferOffset = _boundingBoxBufferOffset;
    copy.boundingBoxStride = _boundingBoxStride;
    copy.boundingBoxCount = _boundingBoxCount;
    return copy;
}

@end

@implementation MTLInstanceAccelerationStructureDescriptor

+ (instancetype)descriptor {
    return [[self alloc] init];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLInstanceAccelerationStructureDescriptor *copy = [super copyWithZone:zone];
    copy.instanceDescriptorBuffer = _instanceDescriptorBuffer;
    copy.instanceDescriptorBufferOffset = _instanceDescriptorBufferOffset;
    copy.instanceDescriptorStride = _instanceDescriptorStride;
    copy.instanceCount = _instanceCount;
    copy.instancedAccelerationStructures = _instancedAccelerationStructures;
    copy.instanceDescriptorType = _instanceDescriptorType;
    copy.motionTransformBuffer = _motionTransformBuffer;
    copy.motionTransformBufferOffset = _motionTransformBufferOffset;
    copy.motionTransformCount = _motionTransformCount;
    return copy;
}

@end

@implementation MTLAccelerationStructurePassSampleBufferAttachmentDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLAccelerationStructurePassSampleBufferAttachmentDescriptor *copy = [[[self class] alloc] init];
    copy.sampleBuffer = _sampleBuffer;
    copy.startOfEncoderSampleIndex = _startOfEncoderSampleIndex;
    copy.endOfEncoderSampleIndex = _endOfEncoderSampleIndex;
    return copy;
}

@end

@interface MTLAccelerationStructurePassSampleBufferAttachmentDescriptorArray ()
- (void)_copyInto:(MTLAccelerationStructurePassSampleBufferAttachmentDescriptorArray *)other;
@end

MTL_MINKAR_DESCRIPTOR_ARRAY(MTLAccelerationStructurePassSampleBufferAttachmentDescriptorArray,
                            MTLAccelerationStructurePassSampleBufferAttachmentDescriptor)

@implementation MTLAccelerationStructurePassDescriptor

+ (MTLAccelerationStructurePassDescriptor *)accelerationStructurePassDescriptor {
    return [[self alloc] init];
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _sampleBufferAttachments = [[MTLAccelerationStructurePassSampleBufferAttachmentDescriptorArray alloc] init];
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTLAccelerationStructurePassDescriptor *copy = [[[self class] alloc] init];
    [_sampleBufferAttachments _copyInto:copy->_sampleBufferAttachments];
    return copy;
}

@end

/* ----------------------------------------------------- render pipelines */

@implementation MTLTileRenderPipelineColorAttachmentDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTLTileRenderPipelineColorAttachmentDescriptor *copy = [[[self class] alloc] init];
    copy.pixelFormat = _pixelFormat;
    return copy;
}

@end

@interface MTLTileRenderPipelineColorAttachmentDescriptorArray ()
- (void)_copyInto:(MTLTileRenderPipelineColorAttachmentDescriptorArray *)other;
@end

MTL_MINKAR_DESCRIPTOR_ARRAY(MTLTileRenderPipelineColorAttachmentDescriptorArray,
                            MTLTileRenderPipelineColorAttachmentDescriptor)

/* One sample per pixel and a call stack one deep by default, as a render
   pipeline's and a compute pipeline's. */
@implementation MTLTileRenderPipelineDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        [self reset];
    return self;
}

- (void)reset {
    _label = nil;
    _tileFunction = nil;
    _rasterSampleCount = 1;
    _colorAttachments = [[MTLTileRenderPipelineColorAttachmentDescriptorArray alloc] init];
    _threadgroupSizeMatchesTileSize = NO;
    _tileBuffers = [[MTLPipelineBufferDescriptorArray alloc] init];
    _maxTotalThreadsPerThreadgroup = 0;
    _binaryArchives = nil;
    _preloadedLibraries = @[];
    _linkedFunctions = [[MTLLinkedFunctions alloc] init];
    _supportAddingBinaryFunctions = NO;
    _maxCallStackDepth = 1;
}

- (void)setLinkedFunctions:(MTLLinkedFunctions *)linkedFunctions {
    _linkedFunctions = linkedFunctions != nil ? [linkedFunctions copy] : [[MTLLinkedFunctions alloc] init];
}

- (void)setPreloadedLibraries:(NSArray<id<MTLDynamicLibrary>> *)libraries {
    _preloadedLibraries = [libraries copy] ?: @[];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLTileRenderPipelineDescriptor *copy = [[[self class] alloc] init];
    copy.label = _label;
    copy.tileFunction = _tileFunction;
    copy.rasterSampleCount = _rasterSampleCount;
    [_colorAttachments _copyInto:copy->_colorAttachments];
    copy.threadgroupSizeMatchesTileSize = _threadgroupSizeMatchesTileSize;
    [_tileBuffers _copyInto:copy->_tileBuffers];
    copy.maxTotalThreadsPerThreadgroup = _maxTotalThreadsPerThreadgroup;
    copy.binaryArchives = _binaryArchives;
    copy.preloadedLibraries = _preloadedLibraries;
    copy.linkedFunctions = _linkedFunctions;
    copy.supportAddingBinaryFunctions = _supportAddingBinaryFunctions;
    copy.maxCallStackDepth = _maxCallStackDepth;
    return copy;
}

@end

/* As a render pipeline: one sample, rasterization on, no amplification
   (a count of 1). */
@implementation MTLMeshRenderPipelineDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        [self reset];
    return self;
}

- (void)reset {
    _label = nil;
    _objectFunction = nil;
    _meshFunction = nil;
    _fragmentFunction = nil;
    _maxTotalThreadsPerObjectThreadgroup = 0;
    _maxTotalThreadsPerMeshThreadgroup = 0;
    _objectThreadgroupSizeIsMultipleOfThreadExecutionWidth = NO;
    _meshThreadgroupSizeIsMultipleOfThreadExecutionWidth = NO;
    _payloadMemoryLength = 0;
    _maxTotalThreadgroupsPerMeshGrid = 0;
    _objectBuffers = [[MTLPipelineBufferDescriptorArray alloc] init];
    _meshBuffers = [[MTLPipelineBufferDescriptorArray alloc] init];
    _fragmentBuffers = [[MTLPipelineBufferDescriptorArray alloc] init];
    _rasterSampleCount = 1;
    _alphaToCoverageEnabled = NO;
    _alphaToOneEnabled = NO;
    _rasterizationEnabled = YES;
    _maxVertexAmplificationCount = 1;
    _colorAttachments = [[MTLRenderPipelineColorAttachmentDescriptorArray alloc] init];
    _depthAttachmentPixelFormat = MTLPixelFormatInvalid;
    _stencilAttachmentPixelFormat = MTLPixelFormatInvalid;
    _supportIndirectCommandBuffers = NO;
    _objectLinkedFunctions = [[MTLLinkedFunctions alloc] init];
    _meshLinkedFunctions = [[MTLLinkedFunctions alloc] init];
    _fragmentLinkedFunctions = [[MTLLinkedFunctions alloc] init];
}

- (void)setObjectLinkedFunctions:(MTLLinkedFunctions *)functions {
    _objectLinkedFunctions = functions != nil ? [functions copy] : [[MTLLinkedFunctions alloc] init];
}

- (void)setMeshLinkedFunctions:(MTLLinkedFunctions *)functions {
    _meshLinkedFunctions = functions != nil ? [functions copy] : [[MTLLinkedFunctions alloc] init];
}

- (void)setFragmentLinkedFunctions:(MTLLinkedFunctions *)functions {
    _fragmentLinkedFunctions = functions != nil ? [functions copy] : [[MTLLinkedFunctions alloc] init];
}

- (id)copyWithZone:(NSZone *)zone {
    MTLMeshRenderPipelineDescriptor *copy = [[[self class] alloc] init];
    copy.label = _label;
    copy.objectFunction = _objectFunction;
    copy.meshFunction = _meshFunction;
    copy.fragmentFunction = _fragmentFunction;
    copy.maxTotalThreadsPerObjectThreadgroup = _maxTotalThreadsPerObjectThreadgroup;
    copy.maxTotalThreadsPerMeshThreadgroup = _maxTotalThreadsPerMeshThreadgroup;
    copy.objectThreadgroupSizeIsMultipleOfThreadExecutionWidth = _objectThreadgroupSizeIsMultipleOfThreadExecutionWidth;
    copy.meshThreadgroupSizeIsMultipleOfThreadExecutionWidth = _meshThreadgroupSizeIsMultipleOfThreadExecutionWidth;
    copy.payloadMemoryLength = _payloadMemoryLength;
    copy.maxTotalThreadgroupsPerMeshGrid = _maxTotalThreadgroupsPerMeshGrid;
    [_objectBuffers _copyInto:copy->_objectBuffers];
    [_meshBuffers _copyInto:copy->_meshBuffers];
    [_fragmentBuffers _copyInto:copy->_fragmentBuffers];
    copy.rasterSampleCount = _rasterSampleCount;
    copy.alphaToCoverageEnabled = _alphaToCoverageEnabled;
    copy.alphaToOneEnabled = _alphaToOneEnabled;
    copy.rasterizationEnabled = _rasterizationEnabled;
    copy.maxVertexAmplificationCount = _maxVertexAmplificationCount;
    [_colorAttachments _copyInto:copy->_colorAttachments];
    copy.depthAttachmentPixelFormat = _depthAttachmentPixelFormat;
    copy.stencilAttachmentPixelFormat = _stencilAttachmentPixelFormat;
    copy.supportIndirectCommandBuffers = _supportIndirectCommandBuffers;
    copy.objectLinkedFunctions = _objectLinkedFunctions;
    copy.meshLinkedFunctions = _meshLinkedFunctions;
    copy.fragmentLinkedFunctions = _fragmentLinkedFunctions;
    return copy;
}

@end
