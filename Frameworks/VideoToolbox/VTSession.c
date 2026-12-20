/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * No decoder or encoder is registered yet, so no session can be made.
 * A key's value is its name after "Key_" or "Specification_", and a
 * property value's its name after the property's ("FieldMode_").
 */

#include "VTSession.h"
#include <minkar/stub.h>

#define KEY(name, value) const CFStringRef name = CFSTR(value)

KEY(kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder, "EnableHardwareAcceleratedVideoDecoder");
KEY(kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder, "RequireHardwareAcceleratedVideoDecoder");
KEY(kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder, "EnableHardwareAcceleratedVideoEncoder");
KEY(kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder, "RequireHardwareAcceleratedVideoEncoder");
KEY(kVTVideoEncoderSpecification_EnableLowLatencyRateControl, "EnableLowLatencyRateControl");
KEY(kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder, "UsingHardwareAcceleratedVideoDecoder");
KEY(kVTDecompressionPropertyKey_FieldMode, "FieldMode");
KEY(kVTDecompressionProperty_FieldMode_BothFields, "BothFields");
KEY(kVTDecompressionProperty_FieldMode_TopFieldOnly, "TopFieldOnly");
KEY(kVTDecompressionProperty_FieldMode_BottomFieldOnly, "BottomFieldOnly");
KEY(kVTDecompressionProperty_FieldMode_SingleField, "SingleField");
KEY(kVTDecompressionProperty_FieldMode_DeinterlaceFields, "DeinterlaceFields");
KEY(kVTDecompressionPropertyKey_DeinterlaceMode, "DeinterlaceMode");
KEY(kVTDecompressionProperty_DeinterlaceMode_VerticalFilter, "VerticalFilter");
KEY(kVTDecompressionProperty_DeinterlaceMode_Temporal, "Temporal");
KEY(kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder, "UsingHardwareAcceleratedVideoEncoder");
KEY(kVTCompressionPropertyKey_AllowFrameReordering, "AllowFrameReordering");
KEY(kVTCompressionPropertyKey_AverageBitRate, "AverageBitRate");
KEY(kVTCompressionPropertyKey_ConstantBitRate, "ConstantBitRate");
KEY(kVTCompressionPropertyKey_ExpectedFrameRate, "ExpectedFrameRate");
KEY(kVTCompressionPropertyKey_MaxFrameDelayCount, "MaxFrameDelayCount");
KEY(kVTCompressionPropertyKey_MaxKeyFrameInterval, "MaxKeyFrameInterval");
KEY(kVTCompressionPropertyKey_ProfileLevel, "ProfileLevel");
KEY(kVTCompressionPropertyKey_RealTime, "RealTime");
KEY(kVTCompressionPropertyKey_ColorPrimaries, "ColorPrimaries");
KEY(kVTCompressionPropertyKey_TransferFunction, "TransferFunction");
KEY(kVTCompressionPropertyKey_YCbCrMatrix, "YCbCrMatrix");
KEY(kVTCompressionPropertyKey_BaseLayerFrameRateFraction, "BaseLayerFrameRateFraction");
KEY(kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality, "PrioritizeEncodingSpeedOverQuality");
KEY(kVTCompressionPropertyKey_DataRateLimits, "DataRateLimits");
KEY(kVTEncodeFrameOptionKey_ForceKeyFrame, "ForceKeyFrame");
/* MINKAR-INTERFACE-UNSOURCED: the strings of these four (VSCodium's
   encoder reads them, 19 Dec 2026); no allowed input gives them, so each
   is its own name. */
KEY(kVTCompressionPropertyKey_EncoderID, "kVTCompressionPropertyKey_EncoderID");
KEY(kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, "kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration");
KEY(kVTCompressionPropertyKey_ReferenceBufferCount, "kVTCompressionPropertyKey_ReferenceBufferCount");
KEY(kVTEncodeFrameOptionKey_BaseFrameQP, "kVTEncodeFrameOptionKey_BaseFrameQP");
/* MINKAR-INTERFACE-UNSOURCED: the strings of these keys and profile
   levels (IINA imports them, 19 Dec 2026, group cr/iina-utm-libs); no
   allowed input gives them, so each is its own name. No encoder reads
   them yet. */
KEY(kVTCompressionPropertyKey_MaxH264SliceBytes, "kVTCompressionPropertyKey_MaxH264SliceBytes");
KEY(kVTCompressionPropertyKey_MoreFramesAfterEnd, "kVTCompressionPropertyKey_MoreFramesAfterEnd");
KEY(kVTCompressionPropertyKey_MoreFramesBeforeStart, "kVTCompressionPropertyKey_MoreFramesBeforeStart");
KEY(kVTCompressionPropertyKey_PixelAspectRatio, "kVTCompressionPropertyKey_PixelAspectRatio");
KEY(kVTCompressionPropertyKey_Quality, "kVTCompressionPropertyKey_Quality");
KEY(kVTProfileLevel_H264_Baseline_1_3, "kVTProfileLevel_H264_Baseline_1_3");
KEY(kVTProfileLevel_H264_Baseline_3_0, "kVTProfileLevel_H264_Baseline_3_0");
KEY(kVTProfileLevel_H264_Baseline_3_1, "kVTProfileLevel_H264_Baseline_3_1");
KEY(kVTProfileLevel_H264_Baseline_3_2, "kVTProfileLevel_H264_Baseline_3_2");
KEY(kVTProfileLevel_H264_Baseline_4_1, "kVTProfileLevel_H264_Baseline_4_1");
KEY(kVTProfileLevel_H264_Main_3_0, "kVTProfileLevel_H264_Main_3_0");
KEY(kVTProfileLevel_H264_Main_3_1, "kVTProfileLevel_H264_Main_3_1");
KEY(kVTProfileLevel_H264_Main_3_2, "kVTProfileLevel_H264_Main_3_2");
KEY(kVTProfileLevel_H264_Main_4_0, "kVTProfileLevel_H264_Main_4_0");
KEY(kVTProfileLevel_H264_Main_4_1, "kVTProfileLevel_H264_Main_4_1");
KEY(kVTProfileLevel_H264_Main_5_0, "kVTProfileLevel_H264_Main_5_0");
KEY(kVTProfileLevel_H264_High_5_0, "kVTProfileLevel_H264_High_5_0");
KEY(kVTProfileLevel_H264_Baseline_AutoLevel, "H264_Baseline_AutoLevel");
KEY(kVTProfileLevel_H264_Main_AutoLevel, "H264_Main_AutoLevel");
KEY(kVTProfileLevel_H264_High_AutoLevel, "H264_High_AutoLevel");
KEY(kVTProfileLevel_HEVC_Main_AutoLevel, "HEVC_Main_AutoLevel");

Boolean VTIsHardwareDecodeSupported(CMVideoCodecType codecType) {
    return false;
}

void VTRegisterSupplementalVideoDecoderIfAvailable(CMVideoCodecType codecType) {
}

/* The professional video workflow's decoders and encoders: Minkar has
   none to register, so nothing changes (group cr/iina-utm-libs). */
void VTRegisterProfessionalVideoWorkflowVideoDecoders(void) {
}

void VTRegisterProfessionalVideoWorkflowVideoEncoders(void) {
}

/* No encoder is registered, so none supports any property. */
OSStatus VTCopySupportedPropertyDictionaryForEncoder(int32_t width, int32_t height, CMVideoCodecType codecType,
    CFDictionaryRef encoderSpecification, CFStringRef *encoderIDOut, CFDictionaryRef *supportedPropertiesOut) {
    if (encoderIDOut != NULL)
        *encoderIDOut = NULL;
    if (supportedPropertiesOut != NULL)
        *supportedPropertiesOut = NULL;
    return kVTCouldNotFindVideoEncoderErr;
}

/* No compression session can be made, so there is no pool. */
CVPixelBufferPoolRef VTCompressionSessionGetPixelBufferPool(VTCompressionSessionRef session) {
    return NULL;
}

/* The decompression session is VTDecoder.c's. */

OSStatus VTCompressionSessionCreate(CFAllocatorRef allocator, int32_t width, int32_t height, CMVideoCodecType codecType,
    CFDictionaryRef encoderSpecification, CFDictionaryRef sourceImageBufferAttributes,
    CFAllocatorRef compressedDataAllocator, VTCompressionOutputCallback outputCallback, void *refCon,
    VTCompressionSessionRef *sessionOut) {
    /* No encoder yet: the stub log says so. */
    MINKAR_STUB();
    if (sessionOut != NULL)
        *sessionOut = NULL;
    return kVTCouldNotFindVideoEncoderErr;
}

OSStatus VTCompressionSessionEncodeFrame(VTCompressionSessionRef session, CVImageBufferRef imageBuffer,
    CMTime pts, CMTime duration, CFDictionaryRef frameProperties, void *refCon, VTEncodeInfoFlags *infoFlagsOut) {
    return kVTInvalidSessionErr;
}

/* No session can be made, so none is given. */
OSStatus VTCompressionSessionPrepareToEncodeFrames(VTCompressionSessionRef session) {
    return kVTInvalidSessionErr;
}

OSStatus VTCompressionSessionCompleteFrames(VTCompressionSessionRef session, CMTime until) {
    return kVTInvalidSessionErr;
}

void VTCompressionSessionInvalidate(VTCompressionSessionRef session) {
}

extern Boolean _VTIsDecompressionSession(CFTypeRef cf);
extern OSStatus _VTDecompressionSessionSetProperty(CFTypeRef session, CFStringRef key, CFTypeRef value);
extern OSStatus _VTDecompressionSessionCopyProperty(CFTypeRef session, CFStringRef key, CFTypeRef *value);
extern Boolean _VTIsPixelTransferSession(CFTypeRef cf);
extern OSStatus _VTPixelTransferSessionSetProperty(CFTypeRef session, CFStringRef key, CFTypeRef value);
extern OSStatus _VTPixelTransferSessionCopyProperty(CFTypeRef session, CFStringRef key, CFTypeRef *value);

/* A decompression session's properties: decoding is FFmpeg's, on the
   processor; the field mode and deinterlacing are the session's, the
   rest are taken and have no effect. */
OSStatus VTSessionSetProperty(VTSessionRef session, CFStringRef key, CFTypeRef value) {
    if (_VTIsPixelTransferSession(session))
        return key == NULL ? kVTParameterErr : _VTPixelTransferSessionSetProperty(session, key, value);
    if (!_VTIsDecompressionSession(session))
        return kVTInvalidSessionErr;
    if (key == NULL)
        return kVTParameterErr;
    if (CFEqual(key, kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder))
        return kVTPropertyReadOnlyErr;
    OSStatus status = _VTDecompressionSessionSetProperty(session, key, value);
    return status == kVTPropertyNotSupportedErr ? noErr : status;
}

OSStatus VTSessionCopyProperty(VTSessionRef session, CFStringRef key, CFAllocatorRef allocator, void *valueOut) {
    if (_VTIsPixelTransferSession(session))
        return key == NULL || valueOut == NULL
                   ? kVTParameterErr
                   : _VTPixelTransferSessionCopyProperty(session, key, (CFTypeRef *)valueOut);
    if (!_VTIsDecompressionSession(session))
        return kVTInvalidSessionErr;
    if (key == NULL || valueOut == NULL)
        return kVTParameterErr;
    if (CFEqual(key, kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder)) {
        *(CFTypeRef *)valueOut = CFRetain(kCFBooleanFalse);
        return noErr;
    }
    *(CFTypeRef *)valueOut = NULL;
    return _VTDecompressionSessionCopyProperty(session, key, (CFTypeRef *)valueOut);
}

/* Not written yet for a decompression or pixel transfer session. */
OSStatus VTSessionCopySupportedPropertyDictionary(VTSessionRef session, CFDictionaryRef *dictionaryOut) {
    MINKAR_STUB();
    return kVTInvalidSessionErr;
}
