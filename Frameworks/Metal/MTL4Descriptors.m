/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MTL4Descriptors.h.
 */
#import "MTLInternal.h"

/* --------------------------------------------------------- argument tables */

@implementation MTL4ArgumentTableDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTL4ArgumentTableDescriptor *copy = [[[self class] alloc] init];
    copy.maxBufferBindCount = _maxBufferBindCount;
    copy.maxTextureBindCount = _maxTextureBindCount;
    copy.maxSamplerStateBindCount = _maxSamplerStateBindCount;
    copy.initializeBindings = _initializeBindings;
    copy.supportAttributeStrides = _supportAttributeStrides;
    copy.label = _label;
    return copy;
}

@end

/* ------------------------------------------------------------- commits */

/* The handlers are kept for the commit they go with; with no device no
   commit happens, so none is called. */
@implementation MTL4CommitOptions {
    NSMutableArray<MTL4CommitFeedbackHandler> *_feedbackHandlers;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _feedbackHandlers = [NSMutableArray array];
    return self;
}

- (void)addFeedbackHandler:(MTL4CommitFeedbackHandler)block {
    if (block != nil)
        [_feedbackHandlers addObject:[block copy]];
}

@end

/* ----------------------------------------------------------- compilers */

@implementation MTL4CompilerDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTL4CompilerDescriptor *copy = [[[self class] alloc] init];
    copy.label = _label;
    copy.pipelineDataSetSerializer = _pipelineDataSetSerializer;
    return copy;
}

@end

@implementation MTL4CounterHeapDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTL4CounterHeapDescriptor *copy = [[[self class] alloc] init];
    copy.type = _type;
    copy.count = _count;
    return copy;
}

@end

/* ------------------------------------------------- libraries, functions */

@implementation MTL4LibraryDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTL4LibraryDescriptor *copy = [[[self class] alloc] init];
    copy.source = _source;
    copy.options = _options;
    copy.name = _name;
    return copy;
}

@end

@implementation MTL4FunctionDescriptor

- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] alloc] init];
}

@end

@implementation MTL4LibraryFunctionDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTL4LibraryFunctionDescriptor *copy = [super copyWithZone:zone];
    copy.name = _name;
    copy.library = _library;
    return copy;
}

@end

@implementation MTL4StaticLinkingDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _functionDescriptors = @[];
        _privateFunctionDescriptors = @[];
        _groups = @{};
    }
    return self;
}

- (void)setFunctionDescriptors:(NSArray<MTL4FunctionDescriptor *> *)descriptors {
    _functionDescriptors = [descriptors copy] ?: @[];
}

- (void)setPrivateFunctionDescriptors:(NSArray<MTL4FunctionDescriptor *> *)descriptors {
    _privateFunctionDescriptors = [descriptors copy] ?: @[];
}

- (void)setGroups:(NSDictionary<NSString *, NSArray<MTL4FunctionDescriptor *> *> *)groups {
    _groups = [groups copy] ?: @{};
}

- (id)copyWithZone:(NSZone *)zone {
    MTL4StaticLinkingDescriptor *copy = [[[self class] alloc] init];
    copy.functionDescriptors = _functionDescriptors;
    copy.privateFunctionDescriptors = _privateFunctionDescriptors;
    copy.groups = _groups;
    return copy;
}

@end

/* ----------------------------------------------------------- pipelines */

@implementation MTL4PipelineOptions

- (id)copyWithZone:(NSZone *)zone {
    MTL4PipelineOptions *copy = [[[self class] alloc] init];
    copy.shaderValidation = _shaderValidation;
    copy.shaderReflection = _shaderReflection;
    return copy;
}

@end

@implementation MTL4PipelineDescriptor

- (id)copyWithZone:(NSZone *)zone {
    MTL4PipelineDescriptor *copy = [[[self class] alloc] init];
    copy.label = _label;
    copy.options = _options;
    return copy;
}

@end

@implementation MTL4ComputePipelineDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        [self reset];
    return self;
}

- (void)reset {
    self.label = nil;
    self.options = nil;
    _computeFunctionDescriptor = nil;
    _threadGroupSizeIsMultipleOfThreadExecutionWidth = NO;
    _maxTotalThreadsPerThreadgroup = 0;
    _requiredThreadsPerThreadgroup = MTLSizeMake(0, 0, 0);
    _supportBinaryLinking = NO;
    _staticLinkingDescriptor = nil;
    _supportIndirectCommandBuffers = 0;
}

- (id)copyWithZone:(NSZone *)zone {
    MTL4ComputePipelineDescriptor *copy = [super copyWithZone:zone];
    copy.computeFunctionDescriptor = _computeFunctionDescriptor;
    copy.threadGroupSizeIsMultipleOfThreadExecutionWidth = _threadGroupSizeIsMultipleOfThreadExecutionWidth;
    copy.maxTotalThreadsPerThreadgroup = _maxTotalThreadsPerThreadgroup;
    copy.requiredThreadsPerThreadgroup = _requiredThreadsPerThreadgroup;
    copy.supportBinaryLinking = _supportBinaryLinking;
    copy.staticLinkingDescriptor = _staticLinkingDescriptor;
    copy.supportIndirectCommandBuffers = _supportIndirectCommandBuffers;
    return copy;
}

@end

@implementation MTL4RenderPipelineColorAttachmentDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _pixelFormat = MTLPixelFormatInvalid;
        _sourceRGBBlendFactor = MTLBlendFactorOne;
        _destinationRGBBlendFactor = MTLBlendFactorZero;
        _rgbBlendOperation = MTLBlendOperationAdd;
        _sourceAlphaBlendFactor = MTLBlendFactorOne;
        _destinationAlphaBlendFactor = MTLBlendFactorZero;
        _alphaBlendOperation = MTLBlendOperationAdd;
        _writeMask = MTLColorWriteMaskAll;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MTL4RenderPipelineColorAttachmentDescriptor *copy = [[[self class] alloc] init];
    copy.pixelFormat = _pixelFormat;
    copy.blendingState = _blendingState;
    copy.sourceRGBBlendFactor = _sourceRGBBlendFactor;
    copy.destinationRGBBlendFactor = _destinationRGBBlendFactor;
    copy.rgbBlendOperation = _rgbBlendOperation;
    copy.sourceAlphaBlendFactor = _sourceAlphaBlendFactor;
    copy.destinationAlphaBlendFactor = _destinationAlphaBlendFactor;
    copy.alphaBlendOperation = _alphaBlendOperation;
    copy.writeMask = _writeMask;
    return copy;
}

@end

/* As Metal's other descriptor arrays (MTLInternal.h), with a copy and a
   reset that forgets every attachment set or made. */
@implementation MTL4RenderPipelineColorAttachmentDescriptorArray {
    NSMutableDictionary<NSNumber *, MTL4RenderPipelineColorAttachmentDescriptor *> *_items;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _items = [NSMutableDictionary dictionary];
    return self;
}

- (MTL4RenderPipelineColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)attachmentIndex {
    MTL4RenderPipelineColorAttachmentDescriptor *item = _items[@(attachmentIndex)];
    if (item == nil)
        _items[@(attachmentIndex)] = item = [[MTL4RenderPipelineColorAttachmentDescriptor alloc] init];
    return item;
}

- (void)setObject:(MTL4RenderPipelineColorAttachmentDescriptor *)attachment atIndexedSubscript:(NSUInteger)attachmentIndex {
    if (attachment != nil)
        _items[@(attachmentIndex)] = [attachment copy];
    else
        [_items removeObjectForKey:@(attachmentIndex)];
}

- (void)reset {
    [_items removeAllObjects];
}

- (id)copyWithZone:(NSZone *)zone {
    MTL4RenderPipelineColorAttachmentDescriptorArray *copy = [[[self class] alloc] init];
    for (NSNumber *key in _items)
        copy[[key unsignedIntegerValue]] = _items[key];
    return copy;
}

@end

/* One sample per pixel, rasterization on and no amplification (a count of
   1), as a render pipeline's. */
@implementation MTL4RenderPipelineDescriptor

- (instancetype)init {
    if ((self = [super init]) != nil)
        [self reset];
    return self;
}

- (void)reset {
    self.label = nil;
    self.options = nil;
    _vertexFunctionDescriptor = nil;
    _fragmentFunctionDescriptor = nil;
    _vertexDescriptor = nil;
    _rasterSampleCount = 1;
    _alphaToCoverageState = 0;
    _alphaToOneState = 0;
    _rasterizationEnabled = YES;
    _maxVertexAmplificationCount = 1;
    _colorAttachments = [[MTL4RenderPipelineColorAttachmentDescriptorArray alloc] init];
    _inputPrimitiveTopology = 0;
    _vertexStaticLinkingDescriptor = nil;
    _fragmentStaticLinkingDescriptor = nil;
    _supportVertexBinaryLinking = NO;
    _supportFragmentBinaryLinking = NO;
    _colorAttachmentMappingState = 0;
    _supportIndirectCommandBuffers = 0;
}

- (id)copyWithZone:(NSZone *)zone {
    MTL4RenderPipelineDescriptor *copy = [super copyWithZone:zone];
    copy.vertexFunctionDescriptor = _vertexFunctionDescriptor;
    copy.fragmentFunctionDescriptor = _fragmentFunctionDescriptor;
    copy.vertexDescriptor = _vertexDescriptor;
    copy.rasterSampleCount = _rasterSampleCount;
    copy.alphaToCoverageState = _alphaToCoverageState;
    copy.alphaToOneState = _alphaToOneState;
    copy.rasterizationEnabled = _rasterizationEnabled;
    copy.maxVertexAmplificationCount = _maxVertexAmplificationCount;
    copy->_colorAttachments = [_colorAttachments copy];
    copy.inputPrimitiveTopology = _inputPrimitiveTopology;
    copy.vertexStaticLinkingDescriptor = _vertexStaticLinkingDescriptor;
    copy.fragmentStaticLinkingDescriptor = _fragmentStaticLinkingDescriptor;
    copy.supportVertexBinaryLinking = _supportVertexBinaryLinking;
    copy.supportFragmentBinaryLinking = _supportFragmentBinaryLinking;
    copy.colorAttachmentMappingState = _colorAttachmentMappingState;
    copy.supportIndirectCommandBuffers = _supportIndirectCommandBuffers;
    return copy;
}

@end

/* --------------------------------------------------------- render passes */

@implementation MTL4RenderPassDescriptor {
    NSData *_samplePositions; /* the custom sample positions set, if any */
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _colorAttachments = [[MTLRenderPassColorAttachmentDescriptorArray alloc] init];
        _depthAttachment = [[MTLRenderPassDepthAttachmentDescriptor alloc] init];
        _stencilAttachment = [[MTLRenderPassStencilAttachmentDescriptor alloc] init];
    }
    return self;
}

- (void)setDepthAttachment:(MTLRenderPassDepthAttachmentDescriptor *)attachment {
    _depthAttachment = attachment != nil ? [attachment copy] : [[MTLRenderPassDepthAttachmentDescriptor alloc] init];
}

- (void)setStencilAttachment:(MTLRenderPassStencilAttachmentDescriptor *)attachment {
    _stencilAttachment = attachment != nil ? [attachment copy] : [[MTLRenderPassStencilAttachmentDescriptor alloc] init];
}

/* A count of 0 (or no positions) goes back to the default positions. */
- (void)setSamplePositions:(const MTLSamplePosition *)positions count:(NSUInteger)count {
    if (positions == NULL || count == 0)
        _samplePositions = nil;
    else
        _samplePositions = [NSData dataWithBytes:positions length:count * sizeof(MTLSamplePosition)];
}

/* How many positions are set; with an array, up to count of them too. */
- (NSUInteger)getSamplePositions:(MTLSamplePosition *)positions count:(NSUInteger)count {
    NSUInteger have = _samplePositions.length / sizeof(MTLSamplePosition);
    if (positions != NULL && count > 0)
        memcpy(positions, _samplePositions.bytes, MIN(count, have) * sizeof(MTLSamplePosition));
    return have;
}

- (id)copyWithZone:(NSZone *)zone {
    MTL4RenderPassDescriptor *copy = [[[self class] alloc] init];
    [_colorAttachments _copyInto:copy->_colorAttachments];
    copy.depthAttachment = _depthAttachment;
    copy.stencilAttachment = _stencilAttachment;
    copy.renderTargetArrayLength = _renderTargetArrayLength;
    copy.imageblockSampleLength = _imageblockSampleLength;
    copy.threadgroupMemoryLength = _threadgroupMemoryLength;
    copy.tileWidth = _tileWidth;
    copy.tileHeight = _tileHeight;
    copy.defaultRasterSampleCount = _defaultRasterSampleCount;
    copy.renderTargetWidth = _renderTargetWidth;
    copy.renderTargetHeight = _renderTargetHeight;
    copy.rasterizationRateMap = _rasterizationRateMap;
    copy.visibilityResultBuffer = _visibilityResultBuffer;
    copy.visibilityResultType = _visibilityResultType;
    copy.supportColorAttachmentMapping = _supportColorAttachmentMapping;
    copy->_samplePositions = _samplePositions;
    return copy;
}

@end
