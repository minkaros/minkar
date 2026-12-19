/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#ifndef __VTSESSION__
#define __VTSESSION__

#include <CoreFoundation/CoreFoundation.h>
#include <CoreMedia/CoreMedia.h>
#include <CoreVideo/CoreVideo.h>

CF_EXTERN_C_BEGIN

typedef CFTypeRef VTSessionRef;
typedef struct OpaqueVTDecompressionSession *VTDecompressionSessionRef;
typedef struct OpaqueVTCompressionSession *VTCompressionSessionRef;

typedef UInt32 VTDecodeFrameFlags;
typedef UInt32 VTDecodeInfoFlags;
typedef UInt32 VTEncodeInfoFlags;

enum {
    kVTDecodeFrame_EnableAsynchronousDecompression = 1 << 0,
    kVTDecodeFrame_DoNotOutputFrame = 1 << 1,
    kVTDecodeFrame_1xRealTimePlayback = 1 << 2,
    kVTDecodeFrame_EnableTemporalProcessing = 1 << 3,
};

enum {
    kVTDecodeInfo_Asynchronous = 1UL << 0,
    kVTDecodeInfo_FrameDropped = 1UL << 1,
    kVTDecodeInfo_ImageBufferModifiable = 1UL << 2,
};

enum {
    kVTPropertyNotSupportedErr = -12900,
    kVTPropertyReadOnlyErr = -12901,
    kVTParameterErr = -12902,
    kVTInvalidSessionErr = -12903,
    kVTAllocationFailedErr = -12904,
    kVTPixelTransferNotSupportedErr = -12905,
    kVTCouldNotFindVideoDecoderErr = -12906,
    kVTCouldNotCreateInstanceErr = -12907,
    kVTCouldNotFindVideoEncoderErr = -12908,
    kVTVideoDecoderBadDataErr = -12909,
    kVTVideoDecoderUnsupportedDataFormatErr = -12910,
    kVTVideoDecoderMalfunctionErr = -12911,
    kVTVideoEncoderMalfunctionErr = -12912,
};

typedef void (*VTDecompressionOutputCallback)(void *decompressionOutputRefCon, void *sourceFrameRefCon,
    OSStatus status, VTDecodeInfoFlags infoFlags, CVImageBufferRef imageBuffer,
    CMTime presentationTimeStamp, CMTime presentationDuration);
typedef struct {
    VTDecompressionOutputCallback decompressionOutputCallback;
    void *decompressionOutputRefCon;
} VTDecompressionOutputCallbackRecord;

typedef void (*VTCompressionOutputCallback)(void *outputCallbackRefCon, void *sourceFrameRefCon,
    OSStatus status, VTEncodeInfoFlags infoFlags, CMSampleBufferRef sampleBuffer);

/* Decoder and encoder specifications. */
CM_EXPORT const CFStringRef kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder;
CM_EXPORT const CFStringRef kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder;
CM_EXPORT const CFStringRef kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder;
CM_EXPORT const CFStringRef kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder;
CM_EXPORT const CFStringRef kVTVideoEncoderSpecification_EnableLowLatencyRateControl;

/* Session properties. */
CM_EXPORT const CFStringRef kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder;
/* How a decoder gives interlaced frames: with DeinterlaceFields, as
 * progressive images. */
CM_EXPORT const CFStringRef kVTDecompressionPropertyKey_FieldMode;
CM_EXPORT const CFStringRef kVTDecompressionProperty_FieldMode_BothFields;
CM_EXPORT const CFStringRef kVTDecompressionProperty_FieldMode_TopFieldOnly;
CM_EXPORT const CFStringRef kVTDecompressionProperty_FieldMode_BottomFieldOnly;
CM_EXPORT const CFStringRef kVTDecompressionProperty_FieldMode_SingleField;
CM_EXPORT const CFStringRef kVTDecompressionProperty_FieldMode_DeinterlaceFields;
CM_EXPORT const CFStringRef kVTDecompressionPropertyKey_DeinterlaceMode;
CM_EXPORT const CFStringRef kVTDecompressionProperty_DeinterlaceMode_VerticalFilter;
CM_EXPORT const CFStringRef kVTDecompressionProperty_DeinterlaceMode_Temporal;

/* Copies an image into another pixel buffer: another pixel format, size
 * or color range. */
typedef struct OpaqueVTPixelTransferSession *VTPixelTransferSessionRef;
CM_EXPORT CFTypeID VTPixelTransferSessionGetTypeID(void);
CM_EXPORT OSStatus VTPixelTransferSessionCreate(CFAllocatorRef allocator, VTPixelTransferSessionRef *pixelTransferSessionOut);
CM_EXPORT OSStatus VTPixelTransferSessionTransferImage(VTPixelTransferSessionRef session, CVPixelBufferRef sourceBuffer,
                                                       CVPixelBufferRef destinationBuffer);
CM_EXPORT void VTPixelTransferSessionInvalidate(VTPixelTransferSessionRef session);
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_AllowFrameReordering;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_AverageBitRate;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_ConstantBitRate;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_ExpectedFrameRate;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_MaxFrameDelayCount;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_MaxKeyFrameInterval;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_ProfileLevel;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_RealTime;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_ColorPrimaries;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_TransferFunction;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_YCbCrMatrix;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_BaseLayerFrameRateFraction;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_DataRateLimits;
CM_EXPORT const CFStringRef kVTEncodeFrameOptionKey_ForceKeyFrame;
/* MINKAR-INTERFACE-UNSOURCED: the strings of these four (VTSession.c). */
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_EncoderID;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_MaxH264SliceBytes;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_MoreFramesAfterEnd;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_MoreFramesBeforeStart;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_PixelAspectRatio;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_Quality;
/* A pixel transfer session's properties (VTPixelTransfer.c). */
CM_EXPORT const CFStringRef kVTPixelTransferPropertyKey_ScalingMode;
CM_EXPORT const CFStringRef kVTPixelTransferPropertyKey_DestinationColorPrimaries;
CM_EXPORT const CFStringRef kVTPixelTransferPropertyKey_DestinationTransferFunction;
CM_EXPORT const CFStringRef kVTPixelTransferPropertyKey_DestinationYCbCrMatrix;
CM_EXPORT const CFStringRef kVTScalingMode_CropSourceToCleanAperture;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration;
CM_EXPORT const CFStringRef kVTCompressionPropertyKey_ReferenceBufferCount;
CM_EXPORT const CFStringRef kVTEncodeFrameOptionKey_BaseFrameQP;

/* kVTCompressionPropertyKey_ProfileLevel's values. */
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Baseline_1_3;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Baseline_3_0;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Baseline_3_1;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Baseline_3_2;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Baseline_4_1;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_3_0;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_3_1;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_3_2;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_4_0;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_4_1;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_5_0;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_High_5_0;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Baseline_AutoLevel;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_Main_AutoLevel;
CM_EXPORT const CFStringRef kVTProfileLevel_H264_High_AutoLevel;
CM_EXPORT const CFStringRef kVTProfileLevel_HEVC_Main_AutoLevel;

Boolean VTIsHardwareDecodeSupported(CMVideoCodecType codecType);
void VTRegisterSupplementalVideoDecoderIfAvailable(CMVideoCodecType codecType);
void VTRegisterProfessionalVideoWorkflowVideoDecoders(void);
void VTRegisterProfessionalVideoWorkflowVideoEncoders(void);
OSStatus VTCopySupportedPropertyDictionaryForEncoder(int32_t width, int32_t height, CMVideoCodecType codecType,
    CFDictionaryRef encoderSpecification, CFStringRef *encoderIDOut, CFDictionaryRef *supportedPropertiesOut);
CVPixelBufferPoolRef VTCompressionSessionGetPixelBufferPool(VTCompressionSessionRef session);

OSStatus VTDecompressionSessionCreate(CFAllocatorRef allocator, CMVideoFormatDescriptionRef videoFormatDescription,
    CFDictionaryRef videoDecoderSpecification, CFDictionaryRef destinationImageBufferAttributes,
    const VTDecompressionOutputCallbackRecord *outputCallback, VTDecompressionSessionRef *decompressionSessionOut);
OSStatus VTDecompressionSessionDecodeFrame(VTDecompressionSessionRef session, CMSampleBufferRef sampleBuffer,
    VTDecodeFrameFlags decodeFlags, void *sourceFrameRefCon, VTDecodeInfoFlags *infoFlagsOut);
OSStatus VTDecompressionSessionWaitForAsynchronousFrames(VTDecompressionSessionRef session);
OSStatus VTDecompressionSessionFinishDelayedFrames(VTDecompressionSessionRef session);
Boolean VTDecompressionSessionCanAcceptFormatDescription(VTDecompressionSessionRef session,
    CMFormatDescriptionRef newFormatDesc);
void VTDecompressionSessionInvalidate(VTDecompressionSessionRef session);
CFTypeID VTDecompressionSessionGetTypeID(void);

OSStatus VTCompressionSessionCreate(CFAllocatorRef allocator, int32_t width, int32_t height, CMVideoCodecType codecType,
    CFDictionaryRef encoderSpecification, CFDictionaryRef sourceImageBufferAttributes,
    CFAllocatorRef compressedDataAllocator, VTCompressionOutputCallback outputCallback, void *outputCallbackRefCon,
    VTCompressionSessionRef *compressionSessionOut);
OSStatus VTCompressionSessionEncodeFrame(VTCompressionSessionRef session, CVImageBufferRef imageBuffer,
    CMTime presentationTimeStamp, CMTime duration, CFDictionaryRef frameProperties, void *sourceFrameRefcon,
    VTEncodeInfoFlags *infoFlagsOut);
OSStatus VTCompressionSessionPrepareToEncodeFrames(VTCompressionSessionRef session);
OSStatus VTCompressionSessionCompleteFrames(VTCompressionSessionRef session, CMTime completeUntilPresentationTimeStamp);
void VTCompressionSessionInvalidate(VTCompressionSessionRef session);

OSStatus VTSessionSetProperty(VTSessionRef session, CFStringRef propertyKey, CFTypeRef propertyValue);
OSStatus VTSessionCopyProperty(VTSessionRef session, CFStringRef propertyKey, CFAllocatorRef allocator, void *propertyValueOut);
OSStatus VTSessionCopySupportedPropertyDictionary(VTSessionRef session, CFDictionaryRef *supportedPropertyDictionaryOut);

CF_EXTERN_C_END

#endif
