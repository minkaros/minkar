/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Metal's settings: enums and the descriptor classes.
 */
#import <Foundation/Foundation.h>
#import <Metal/MTLPixelFormat.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, MTLTextureType) {
    MTLTextureType1D = 0, MTLTextureType1DArray = 1, MTLTextureType2D = 2, MTLTextureType2DArray = 3,
    MTLTextureType2DMultisample = 4, MTLTextureTypeCube = 5, MTLTextureTypeCubeArray = 6, MTLTextureType3D = 7,
    MTLTextureType2DMultisampleArray = 8, MTLTextureTypeTextureBuffer = 9,
};
typedef NS_OPTIONS(NSUInteger, MTLTextureUsage) {
    MTLTextureUsageUnknown = 0, MTLTextureUsageShaderRead = 1, MTLTextureUsageShaderWrite = 2,
    MTLTextureUsageRenderTarget = 4, MTLTextureUsagePixelFormatView = 0x10,
};
typedef NS_ENUM(NSUInteger, MTLCPUCacheMode) { MTLCPUCacheModeDefaultCache = 0, MTLCPUCacheModeWriteCombined = 1 };
typedef NS_ENUM(NSUInteger, MTLStorageMode) {
    MTLStorageModeShared = 0, MTLStorageModeManaged = 1, MTLStorageModePrivate = 2, MTLStorageModeMemoryless = 3,
};
typedef NS_OPTIONS(NSUInteger, MTLResourceOptions) {
    MTLResourceCPUCacheModeDefaultCache = 0, MTLResourceCPUCacheModeWriteCombined = 1,
    MTLResourceStorageModeShared = 0 << 4, MTLResourceStorageModeManaged = 1 << 4, MTLResourceStorageModePrivate = 2 << 4,
};
typedef NS_ENUM(NSUInteger, MTLSamplerMinMagFilter) { MTLSamplerMinMagFilterNearest = 0, MTLSamplerMinMagFilterLinear = 1 };
typedef NS_ENUM(NSUInteger, MTLSamplerMipFilter) {
    MTLSamplerMipFilterNotMipmapped = 0, MTLSamplerMipFilterNearest = 1, MTLSamplerMipFilterLinear = 2,
};
typedef NS_ENUM(NSUInteger, MTLSamplerAddressMode) {
    MTLSamplerAddressModeClampToEdge = 0, MTLSamplerAddressModeMirrorClampToEdge = 1, MTLSamplerAddressModeRepeat = 2,
    MTLSamplerAddressModeMirrorRepeat = 3, MTLSamplerAddressModeClampToZero = 4, MTLSamplerAddressModeClampToBorderColor = 5,
};
typedef NS_ENUM(NSUInteger, MTLCompareFunction) {
    MTLCompareFunctionNever = 0, MTLCompareFunctionLess = 1, MTLCompareFunctionEqual = 2, MTLCompareFunctionLessEqual = 3,
    MTLCompareFunctionGreater = 4, MTLCompareFunctionNotEqual = 5, MTLCompareFunctionGreaterEqual = 6, MTLCompareFunctionAlways = 7,
};
typedef NS_ENUM(NSUInteger, MTLStencilOperation) {
    MTLStencilOperationKeep = 0, MTLStencilOperationZero = 1, MTLStencilOperationReplace = 2,
    MTLStencilOperationIncrementClamp = 3, MTLStencilOperationDecrementClamp = 4, MTLStencilOperationInvert = 5,
    MTLStencilOperationIncrementWrap = 6, MTLStencilOperationDecrementWrap = 7,
};
typedef NS_ENUM(NSUInteger, MTLVertexFormat) {
    MTLVertexFormatInvalid = 0, MTLVertexFormatUChar4 = 3, MTLVertexFormatUChar4Normalized = 9,
    MTLVertexFormatFloat = 28, MTLVertexFormatFloat2 = 29, MTLVertexFormatFloat3 = 30, MTLVertexFormatFloat4 = 31,
};
typedef NS_ENUM(NSUInteger, MTLVertexStepFunction) {
    MTLVertexStepFunctionConstant = 0, MTLVertexStepFunctionPerVertex = 1, MTLVertexStepFunctionPerInstance = 2,
};
typedef NS_ENUM(NSUInteger, MTLBlendFactor) {
    MTLBlendFactorZero = 0, MTLBlendFactorOne = 1, MTLBlendFactorSourceColor = 2, MTLBlendFactorOneMinusSourceColor = 3,
    MTLBlendFactorSourceAlpha = 4, MTLBlendFactorOneMinusSourceAlpha = 5, MTLBlendFactorDestinationColor = 6,
    MTLBlendFactorOneMinusDestinationColor = 7, MTLBlendFactorDestinationAlpha = 8, MTLBlendFactorOneMinusDestinationAlpha = 9,
};
typedef NS_ENUM(NSUInteger, MTLBlendOperation) {
    MTLBlendOperationAdd = 0, MTLBlendOperationSubtract = 1, MTLBlendOperationReverseSubtract = 2,
    MTLBlendOperationMin = 3, MTLBlendOperationMax = 4,
};
typedef NS_OPTIONS(NSUInteger, MTLColorWriteMask) {
    MTLColorWriteMaskNone = 0, MTLColorWriteMaskRed = 8, MTLColorWriteMaskGreen = 4, MTLColorWriteMaskBlue = 2,
    MTLColorWriteMaskAlpha = 1, MTLColorWriteMaskAll = 0xf,
};
typedef NS_ENUM(NSUInteger, MTLLanguageVersion) {
    MTLLanguageVersion1_1 = (1 << 16) + 1, MTLLanguageVersion1_2 = (1 << 16) + 2, MTLLanguageVersion2_0 = (2 << 16),
    MTLLanguageVersion2_1 = (2 << 16) + 1, MTLLanguageVersion2_2 = (2 << 16) + 2,
};
typedef NS_ENUM(NSInteger, MTLCaptureDestination) {
    MTLCaptureDestinationDeveloperTools = 1, MTLCaptureDestinationGPUTraceDocument = 2,
};
typedef NS_ENUM(NSUInteger, MTLLoadAction) { MTLLoadActionDontCare = 0, MTLLoadActionLoad = 1, MTLLoadActionClear = 2 };
typedef NS_ENUM(NSUInteger, MTLStoreAction) { MTLStoreActionDontCare = 0, MTLStoreActionStore = 1 };
typedef struct { double red, green, blue, alpha; } MTLClearColor;

@protocol MTLDevice;
@protocol MTLCommandQueue;
@protocol MTLBinaryArchive;
@class MTLPipelineBufferDescriptorArray;
@protocol MTLTexture;
@protocol MTLFunction;

@interface MTLTextureDescriptor : NSObject <NSCopying>
+ (MTLTextureDescriptor *)texture2DDescriptorWithPixelFormat:(MTLPixelFormat)pixelFormat width:(NSUInteger)width
                                                      height:(NSUInteger)height mipmapped:(BOOL)mipmapped;
+ (MTLTextureDescriptor *)textureCubeDescriptorWithPixelFormat:(MTLPixelFormat)pixelFormat size:(NSUInteger)size
                                                     mipmapped:(BOOL)mipmapped;
@property (nonatomic, assign) MTLTextureType textureType;
@property (nonatomic, assign) MTLPixelFormat pixelFormat;
@property (nonatomic, assign) NSUInteger width;
@property (nonatomic, assign) NSUInteger height;
@property (nonatomic, assign) NSUInteger depth;
@property (nonatomic, assign) NSUInteger mipmapLevelCount;
@property (nonatomic, assign) NSUInteger sampleCount;
@property (nonatomic, assign) NSUInteger arrayLength;
@property (nonatomic, assign) MTLResourceOptions resourceOptions;
@property (nonatomic, assign) MTLCPUCacheMode cpuCacheMode;
@property (nonatomic, assign) MTLStorageMode storageMode;
@property (nonatomic, assign) MTLTextureUsage usage;
@property (nonatomic, assign) BOOL allowGPUOptimizedContents;
@end

@interface MTLSamplerDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLSamplerMinMagFilter minFilter;
@property (nonatomic, assign) MTLSamplerMinMagFilter magFilter;
@property (nonatomic, assign) MTLSamplerMipFilter mipFilter;
@property (nonatomic, assign) NSUInteger maxAnisotropy;
@property (nonatomic, assign) MTLSamplerAddressMode sAddressMode;
@property (nonatomic, assign) MTLSamplerAddressMode tAddressMode;
@property (nonatomic, assign) MTLSamplerAddressMode rAddressMode;
@property (nonatomic, assign) BOOL normalizedCoordinates;
@property (nonatomic, assign) float lodMinClamp;
@property (nonatomic, assign) float lodMaxClamp;
@property (nonatomic, assign) MTLCompareFunction compareFunction;
@property (nonatomic, assign) BOOL lodAverage;
@property (nonatomic, assign) BOOL supportArgumentBuffers;
@property (nonatomic, copy, nullable) NSString *label;
@end

@interface MTLStencilDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLCompareFunction stencilCompareFunction;
@property (nonatomic, assign) MTLStencilOperation stencilFailureOperation;
@property (nonatomic, assign) MTLStencilOperation depthFailureOperation;
@property (nonatomic, assign) MTLStencilOperation depthStencilPassOperation;
@property (nonatomic, assign) uint32_t readMask;
@property (nonatomic, assign) uint32_t writeMask;
@end

@interface MTLDepthStencilDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLCompareFunction depthCompareFunction;
@property (nonatomic, getter=isDepthWriteEnabled) BOOL depthWriteEnabled;
@property (nonatomic, copy) MTLStencilDescriptor *frontFaceStencil;
@property (nonatomic, copy) MTLStencilDescriptor *backFaceStencil;
@property (nonatomic, copy, nullable) NSString *label;
@end

@interface MTLVertexAttributeDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLVertexFormat format;
@property (nonatomic, assign) NSUInteger offset;
@property (nonatomic, assign) NSUInteger bufferIndex;
@end

@interface MTLVertexBufferLayoutDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) NSUInteger stride;
@property (nonatomic, assign) MTLVertexStepFunction stepFunction;
@property (nonatomic, assign) NSUInteger stepRate;
@end

@interface MTLRenderPipelineColorAttachmentDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) MTLPixelFormat pixelFormat;
@property (nonatomic, getter=isBlendingEnabled) BOOL blendingEnabled;
@property (nonatomic, assign) MTLBlendFactor sourceRGBBlendFactor;
@property (nonatomic, assign) MTLBlendFactor destinationRGBBlendFactor;
@property (nonatomic, assign) MTLBlendOperation rgbBlendOperation;
@property (nonatomic, assign) MTLBlendFactor sourceAlphaBlendFactor;
@property (nonatomic, assign) MTLBlendFactor destinationAlphaBlendFactor;
@property (nonatomic, assign) MTLBlendOperation alphaBlendOperation;
@property (nonatomic, assign) MTLColorWriteMask writeMask;
@end

/* The floating-point mode and functions a library is compiled with. Their
   cases are not named here: the documentation gives no numbers for them.
   What an app sets is kept as it is, for the compiler to come; until then
   fastMathEnabled does not change them, as it is documented to. */
typedef NSInteger MTLMathMode;
typedef NSInteger MTLMathFloatingPointFunctions;

@interface MTLCompileOptions : NSObject <NSCopying>
@property (nonatomic, assign) MTLMathMode mathMode;
@property (nonatomic, assign) MTLMathFloatingPointFunctions mathFloatingPointFunctions;
@property (nonatomic, assign) BOOL preserveInvariance;
@property (nonatomic, copy, nullable) NSDictionary *preprocessorMacros;
@property (nonatomic, assign) BOOL fastMathEnabled;
@property (nonatomic, assign) MTLLanguageVersion languageVersion;
@end

/* How a command buffer is made: whether it keeps its resources alive, and
   which errors it reports (a set of MTLCommandBufferErrorOption flags; no
   flag is named here yet, so none is set). */
typedef NSUInteger MTLCommandBufferErrorOption;
@interface MTLCommandBufferDescriptor : NSObject <NSCopying>
@property (nonatomic, assign) BOOL retainedReferences;
@property (nonatomic, assign) MTLCommandBufferErrorOption errorOptions;
@end

@interface MTLCaptureDescriptor : NSObject <NSCopying>
@property (nonatomic, strong, nullable) id captureObject;
@property (nonatomic, assign) MTLCaptureDestination destination;
@property (nonatomic, copy, nullable) NSURL *outputURL;
@end

@interface MTLVertexAttributeDescriptorArray : NSObject
- (MTLVertexAttributeDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
- (void)setObject:(nullable MTLVertexAttributeDescriptor *)attribute atIndexedSubscript:(NSUInteger)index;
@end

@interface MTLVertexBufferLayoutDescriptorArray : NSObject
- (MTLVertexBufferLayoutDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
- (void)setObject:(nullable MTLVertexBufferLayoutDescriptor *)layout atIndexedSubscript:(NSUInteger)index;
@end

@interface MTLVertexDescriptor : NSObject <NSCopying>
+ (MTLVertexDescriptor *)vertexDescriptor;
@property (readonly) MTLVertexBufferLayoutDescriptorArray *layouts;
@property (readonly) MTLVertexAttributeDescriptorArray *attributes;
- (void)reset;
@end

@interface MTLRenderPipelineColorAttachmentDescriptorArray : NSObject
- (MTLRenderPipelineColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
- (void)setObject:(nullable MTLRenderPipelineColorAttachmentDescriptor *)attachment atIndexedSubscript:(NSUInteger)index;
@end

@interface MTLRenderPipelineDescriptor : NSObject <NSCopying>
@property (nullable, copy) NSString *label;
@property (nullable, strong) id<MTLFunction> vertexFunction;
@property (nullable, strong) id<MTLFunction> fragmentFunction;
@property (nullable, copy) MTLVertexDescriptor *vertexDescriptor;
@property NSUInteger sampleCount;
@property NSUInteger rasterSampleCount;
@property (getter=isAlphaToCoverageEnabled) BOOL alphaToCoverageEnabled;
@property (getter=isRasterizationEnabled) BOOL rasterizationEnabled;
@property (readonly) MTLRenderPipelineColorAttachmentDescriptorArray *colorAttachments;
@property MTLPixelFormat depthAttachmentPixelFormat;
@property MTLPixelFormat stencilAttachmentPixelFormat;
@property (readonly) MTLPipelineBufferDescriptorArray *vertexBuffers;
@property (readonly) MTLPipelineBufferDescriptorArray *fragmentBuffers;
@property (nullable, copy) NSArray<id<MTLBinaryArchive>> *binaryArchives;
- (void)reset;
@end

@interface MTLRenderPassAttachmentDescriptor : NSObject <NSCopying>
@property (nullable, strong) id<MTLTexture> texture;
@property NSUInteger level;
@property NSUInteger slice;
@property MTLLoadAction loadAction;
@property MTLStoreAction storeAction;
@end

@interface MTLRenderPassColorAttachmentDescriptor : MTLRenderPassAttachmentDescriptor
@property MTLClearColor clearColor;
@end

@interface MTLRenderPassDepthAttachmentDescriptor : MTLRenderPassAttachmentDescriptor
@property double clearDepth;
@end

@interface MTLRenderPassStencilAttachmentDescriptor : MTLRenderPassAttachmentDescriptor
@property uint32_t clearStencil;
@end

@interface MTLRenderPassColorAttachmentDescriptorArray : NSObject
- (MTLRenderPassColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
- (void)setObject:(nullable MTLRenderPassColorAttachmentDescriptor *)attachment atIndexedSubscript:(NSUInteger)index;
@end

@interface MTLRenderPassDescriptor : NSObject <NSCopying>
+ (MTLRenderPassDescriptor *)renderPassDescriptor;
@property (readonly) MTLRenderPassColorAttachmentDescriptorArray *colorAttachments;
@property (copy, null_resettable) MTLRenderPassDepthAttachmentDescriptor *depthAttachment;
@property (copy, null_resettable) MTLRenderPassStencilAttachmentDescriptor *stencilAttachment;
@property NSUInteger renderTargetWidth;
@property NSUInteger renderTargetHeight;
@end

@interface MTLFunctionConstantValues : NSObject <NSCopying>
- (void)setConstantValue:(const void *)value type:(NSUInteger)type atIndex:(NSUInteger)index;
- (void)setConstantValue:(const void *)value type:(NSUInteger)type withName:(NSString *)name;
- (void)reset;
@end

/* The commands a capture takes in, between beginScope and endScope. */
@protocol MTLCaptureScope <NSObject>
- (void)beginScope;
- (void)endScope;
@property (nullable, copy, atomic) NSString *label;
@property (nullable, readonly, nonatomic) id<MTLDevice> device;
@property (nullable, readonly, nonatomic) id<MTLCommandQueue> commandQueue;
@end

@interface MTLCaptureManager : NSObject
- (id<MTLCaptureScope>)newCaptureScopeWithDevice:(id<MTLDevice>)device;
- (id<MTLCaptureScope>)newCaptureScopeWithCommandQueue:(id<MTLCommandQueue>)commandQueue;
@property (nullable, strong) id<MTLCaptureScope> defaultCaptureScope;
- (BOOL)supportsDestination:(MTLCaptureDestination)destination;
+ (MTLCaptureManager *)sharedCaptureManager;
- (BOOL)startCaptureWithDescriptor:(MTLCaptureDescriptor *)descriptor error:(NSError **)error;
- (void)stopCapture;
@property (readonly) BOOL isCapturing;
@end

@interface MTLSharedEventListener : NSObject
- (instancetype)initWithDispatchQueue:(dispatch_queue_t)dispatchQueue;
@property (readonly) dispatch_queue_t dispatchQueue;
@end

/* No Metal device is driven yet (the GPU track brings one). */
FOUNDATION_EXPORT id<MTLDevice> _Nullable MTLCreateSystemDefaultDevice(void);
FOUNDATION_EXPORT NSArray<id<MTLDevice>> *MTLCopyAllDevices(void);

NS_ASSUME_NONNULL_END
