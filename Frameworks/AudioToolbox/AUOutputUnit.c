/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The output units (default, system and HAL output): a device IO procedure
 * that pulls the client's samples through its render callback, in the
 * client's format and rate, converts them to the device's interleaved
 * float, resamples them when the rates differ and applies the unit's
 * volume. The HAL unit also records: with its input enabled (element 1),
 * each cycle's recorded frames are kept, the app's input callback is told,
 * and AudioUnitRender on bus 1 gives them in the app's format (at the
 * device's rate).
 */

#include "AUInternal.h"
#include <CoreAudio/CoreAudio.h>
#include <math.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#include "speexdsp/speex_resampler.h"
#include <dispatch/dispatch.h>
#include "Permissions.h"        /* CoreServices/permissionsd */

#define kOutChannels        2
#define kDefaultMaxFrames   4096
#define kMaxDeviceFrames    8192
#define kResamplerQuality   4

typedef struct {
    AudioDeviceID   device;
    Boolean         deviceSet;          /* CurrentDevice was set */
    Float64         deviceRate;
    AudioStreamBasicDescription client; /* input scope, element 0 */
    AURenderCallbackStruct callback;
    UInt32          maxFrames;
    Float32         volume;
    Boolean         initialized;
    volatile Boolean running;
    Boolean         outputEnabled;
    Boolean         inputEnabled;
    AURenderCallbackStruct inputCallback;
    AudioStreamBasicDescription inputClient;  /* output scope, element 1 */
    float          *recorded;           /* the cycle's input, interleaved stereo */
    float          *mapped;             /* it in the app's channels (up to 8) */
    UInt32          recordedFrames;
    AudioTimeStamp  recordedTime;
    Boolean         allocate;           /* ShouldAllocateBuffer */
    OSStatus        lastRenderError;
    AudioDeviceIOProcID procID;
    /* ChannelMap: for each device channel the client channel it plays,
       or -1 for silence. */
    SInt32          channelMap[kOutChannels];
    Boolean         hasChannelMap;

    /* Built by initialize. */
    SpeexResamplerState *resampler;
    AudioBufferList *buffers;           /* the client's, maxFrames long */
    void           *bufferMemory;
    float          *scratch;            /* client frames as stereo float */
    float          *unmapped;           /* client frames in its channels, for ChannelMap */
    float          *fifo;               /* device-rate stereo float */
    UInt32          fifoCount, fifoCapacity;
    Float64         clientSampleTime;
} OutputState;

#define S(unit) ((OutputState *)(unit)->state)

static void canonicalFormat(AudioStreamBasicDescription *f, Float64 rate) {
    memset(f, 0, sizeof(*f));
    f->mSampleRate = rate;
    f->mFormatID = kAudioFormatLinearPCM;
    f->mFormatFlags = kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved;
    f->mBytesPerPacket = sizeof(float);
    f->mFramesPerPacket = 1;
    f->mBytesPerFrame = sizeof(float);
    f->mChannelsPerFrame = kOutChannels;
    f->mBitsPerChannel = 32;
}

static void deviceFormat(const OutputState *s, AudioStreamBasicDescription *f) {
    canonicalFormat(f, s->deviceRate);
    f->mFormatFlags = kAudioFormatFlagsNativeFloatPacked;
    f->mBytesPerPacket = f->mBytesPerFrame = sizeof(float) * kOutChannels;
}

static AudioDeviceID defaultDeviceFor(AudioObjectPropertySelector which) {
    AudioObjectPropertyAddress a = { which, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioDeviceID d = kAudioObjectUnknown;
    UInt32 size = sizeof(d);

    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &size, &d) != noErr)
        return kAudioObjectUnknown;
    return d;
}

static AudioDeviceID defaultDevice(void) {
    return defaultDeviceFor(kAudioHardwarePropertyDefaultOutputDevice);
}

static Boolean deviceHasInput(AudioDeviceID d) {
    AudioObjectPropertyAddress a = { kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeInput,
                                     kAudioObjectPropertyElementMain };
    return d != kAudioObjectUnknown && AudioObjectHasProperty(d, &a);
}

static Float64 rateOf(AudioDeviceID d) {
    AudioObjectPropertyAddress a = { kAudioDevicePropertyNominalSampleRate,
                                     kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    Float64 rate = 0;
    UInt32 size = sizeof(rate);

    if (d == kAudioObjectUnknown || AudioObjectGetPropertyData(d, &a, 0, NULL, &size, &rate) != noErr)
        return 0;
    return rate;
}

static UInt32 deviceUInt32(AudioDeviceID d, AudioObjectPropertySelector sel, AudioObjectPropertyScope scope) {
    AudioObjectPropertyAddress a = { sel, scope, kAudioObjectPropertyElementMain };
    UInt32 v = 0, size = sizeof(v);

    if (AudioObjectGetPropertyData(d, &a, 0, NULL, &size, &v) != noErr)
        return 0;
    return v;
}

static Boolean isHAL(AudioUnit unit) {
    return unit->component->description.componentSubType == kAudioUnitSubType_HALOutput;
}

/* ---- Life ---------------------------------------------------------------- */

static OSStatus outputCreate(AudioUnit unit) {
    OutputState *s = calloc(1, sizeof(*s));

    if (s == NULL)
        return kAudio_MemFullError;
    s->device = defaultDevice();
    s->deviceRate = rateOf(s->device);
    if (s->deviceRate <= 0)
        s->deviceRate = 48000;
    canonicalFormat(&s->client, s->deviceRate);
    canonicalFormat(&s->inputClient, s->deviceRate);
    s->maxFrames = kDefaultMaxFrames;
    s->volume = 1;
    s->outputEnabled = true;
    s->allocate = true;
    unit->state = s;
    return noErr;
}

static void freeBuffers(OutputState *s) {
    if (s->resampler != NULL)
        speex_resampler_destroy(s->resampler);
    free(s->buffers);
    free(s->bufferMemory);
    free(s->scratch);
    free(s->unmapped);
    s->unmapped = NULL;
    free(s->fifo);
    free(s->recorded);
    free(s->mapped);
    s->recorded = NULL;
    s->mapped = NULL;
    s->resampler = NULL;
    s->buffers = NULL;
    s->bufferMemory = s->scratch = NULL;
    s->fifo = NULL;
    s->fifoCount = s->fifoCapacity = 0;
}

static OSStatus outputIOProc(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *input,
                             const AudioTimeStamp *inputTime, AudioBufferList *output,
                             const AudioTimeStamp *outputTime, void *refCon);

static OSStatus outputInitialize(AudioUnit unit) {
    OutputState *s = S(unit);
    UInt32 planes, planeBytes;
    OSStatus status = noErr;

    pthread_mutex_lock(&unit->lock);
    if (s->initialized)
        goto out;
    if (!s->deviceSet) {
        /* Recording only: the default input. */
        s->device = s->inputEnabled && !s->outputEnabled ? defaultDeviceFor(kAudioHardwarePropertyDefaultInputDevice)
                                                         : defaultDevice();
        s->deviceRate = rateOf(s->device);
    }
    if (s->inputEnabled && !deviceHasInput(s->device)) {
        status = kAudioUnitErr_NoConnection;
        goto out;
    }
    if (s->inputEnabled && fabs(s->inputClient.mSampleRate - s->deviceRate) > 0.5)
        s->inputClient.mSampleRate = s->deviceRate;     /* recorded at the device's rate */
    if (s->device == kAudioObjectUnknown || s->deviceRate <= 0) {
        status = kAudioUnitErr_FailedInitialization;
        goto out;
    }

    /* The client's buffers: one per channel when planar. */
    planes = (s->client.mFormatFlags & kAudioFormatFlagIsNonInterleaved) ? s->client.mChannelsPerFrame : 1;
    planeBytes = s->client.mBytesPerFrame * s->maxFrames;
    s->buffers = calloc(1, offsetof(AudioBufferList, mBuffers) + planes * sizeof(AudioBuffer));
    s->bufferMemory = calloc(planes, planeBytes);
    s->scratch = calloc(s->maxFrames, sizeof(float) * kOutChannels);
    s->unmapped = calloc(s->maxFrames, sizeof(float) * (s->client.mChannelsPerFrame ? s->client.mChannelsPerFrame : 1));
    s->fifoCapacity = (UInt32)ceil(s->maxFrames * s->deviceRate / s->client.mSampleRate) + kMaxDeviceFrames + 64;
    s->fifo = calloc(s->fifoCapacity, sizeof(float) * kOutChannels);
    s->recorded = calloc(kMaxDeviceFrames, sizeof(float) * kOutChannels);
    s->mapped = s->inputEnabled ? calloc(kMaxDeviceFrames, sizeof(float) * 8) : NULL;
    if (s->buffers == NULL || s->bufferMemory == NULL || s->scratch == NULL || s->unmapped == NULL || s->fifo == NULL ||
        s->recorded == NULL || (s->inputEnabled && s->mapped == NULL)) {
        freeBuffers(s);
        status = kAudio_MemFullError;
        goto out;
    }
    s->buffers->mNumberBuffers = planes;
    for (UInt32 i = 0; i < planes; i++) {
        s->buffers->mBuffers[i].mNumberChannels = planes == 1 ? s->client.mChannelsPerFrame : 1;
        s->buffers->mBuffers[i].mData = (char *)s->bufferMemory + i * planeBytes;
    }
    if (fabs(s->client.mSampleRate - s->deviceRate) > 0.5) {
        int err = 0;
        s->resampler = speex_resampler_init(kOutChannels, (spx_uint32_t)lround(s->client.mSampleRate),
                                            (spx_uint32_t)lround(s->deviceRate), kResamplerQuality, &err);
        if (s->resampler == NULL) {
            freeBuffers(s);
            status = kAudioUnitErr_FailedInitialization;
            goto out;
        }
        speex_resampler_skip_zeros(s->resampler);
    }
    if (AudioDeviceCreateIOProcID(s->device, outputIOProc, unit, &s->procID) != noErr) {
        freeBuffers(s);
        status = kAudioUnitErr_FailedInitialization;
        goto out;
    }
    s->clientSampleTime = 0;
    s->initialized = true;
out:
    pthread_mutex_unlock(&unit->lock);
    return status;
}

static OSStatus outputStop(AudioUnit unit);

static OSStatus outputUninitialize(AudioUnit unit) {
    OutputState *s = S(unit);

    outputStop(unit);
    pthread_mutex_lock(&unit->lock);
    if (s->initialized) {
        AudioDeviceDestroyIOProcID(s->device, s->procID);
        s->procID = NULL;
        freeBuffers(s);
        s->initialized = false;
    }
    pthread_mutex_unlock(&unit->lock);
    return noErr;
}

static void outputDispose(AudioUnit unit) {
    outputUninitialize(unit);
    free(unit->state);
    unit->state = NULL;
}

/* Recording: the user is asked whether this app may use the microphone,
   once per process, without waiting for the answer (ADR 0010). Until the
   user says yes, audiod gives the input as silence. */
static void askForMicrophone(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            if (permission_status(PERMISSION_MICROPHONE) == PERMISSION_NOT_ASKED)
                (void)permission_request(PERMISSION_MICROPHONE, 0);
        });
    });
}

static OSStatus outputStart(AudioUnit unit) {
    OutputState *s = S(unit);
    OSStatus status;

    if (!s->initialized)
        return kAudioUnitErr_Uninitialized;
    pthread_mutex_lock(&unit->lock);
    if (s->running) {
        pthread_mutex_unlock(&unit->lock);
        return noErr;
    }
    s->running = true;
    status = AudioDeviceStart(s->device, s->procID);
    if (status != noErr)
        s->running = false;
    else if (s->inputEnabled)
        askForMicrophone();
    pthread_mutex_unlock(&unit->lock);
    if (status == noErr)
        _AUPropertyChanged(unit, kAudioOutputUnitProperty_IsRunning, kAudioUnitScope_Global, 0);
    return status;
}

static OSStatus outputStop(AudioUnit unit) {
    OutputState *s = S(unit);
    Boolean was;

    pthread_mutex_lock(&unit->lock);
    was = s->running;
    if (was) {
        /* Returns once the IO thread is out of the procedure. */
        AudioDeviceStop(s->device, s->procID);
        s->running = false;
    }
    pthread_mutex_unlock(&unit->lock);
    if (was)
        _AUPropertyChanged(unit, kAudioOutputUnitProperty_IsRunning, kAudioUnitScope_Global, 0);
    return noErr;
}

static OSStatus outputReset(AudioUnit unit, AudioUnitScope scope, AudioUnitElement element) {
    OutputState *s = S(unit);

    pthread_mutex_lock(&unit->lock);
    if (s->resampler != NULL && !s->running) {
        speex_resampler_reset_mem(s->resampler);
        speex_resampler_skip_zeros(s->resampler);
    }
    if (!s->running)
        s->fifoCount = 0;
    pthread_mutex_unlock(&unit->lock);
    return noErr;
}

/* ---- Rendering (the device's IO thread) ------------------------------------ */

/* Asks the client for frames into the unit's buffers and returns them as
   stereo float in scratch. */
static void pull(AudioUnit unit, OutputState *s, AURenderCallbackStruct cb, UInt32 frames,
                 const AudioTimeStamp *deviceTime) {
    AudioUnitRenderActionFlags flags = 0;
    AudioTimeStamp t;
    UInt32 planeBytes = s->client.mBytesPerFrame * frames;
    OSStatus status;

    memset(&t, 0, sizeof(t));
    t.mSampleTime = s->clientSampleTime;
    t.mHostTime = deviceTime->mHostTime;
    t.mRateScalar = 1;
    t.mFlags = kAudioTimeStampSampleHostTimeValid | kAudioTimeStampRateScalarValid;
    for (UInt32 i = 0; i < s->buffers->mNumberBuffers; i++) {
        s->buffers->mBuffers[i].mDataByteSize = planeBytes;
        s->buffers->mBuffers[i].mData = (char *)s->bufferMemory + i * s->client.mBytesPerFrame * s->maxFrames;
        memset(s->buffers->mBuffers[i].mData, 0, planeBytes);
    }

    _AURenderNotify(unit, kAudioUnitRenderAction_PreRender, &t, 0, frames, s->buffers);
    status = cb.inputProc != NULL ? cb.inputProc(cb.inputProcRefCon, &flags, &t, 0, frames, s->buffers) : noErr;
    _AURenderNotify(unit, kAudioUnitRenderAction_PostRender, &t, 0, frames, s->buffers);
    s->clientSampleTime += frames;

    if (status != noErr) {
        s->lastRenderError = status;
        memset(s->scratch, 0, frames * sizeof(float) * kOutChannels);
    } else if (cb.inputProc == NULL || (flags & kAudioUnitRenderAction_OutputIsSilence)) {
        memset(s->scratch, 0, frames * sizeof(float) * kOutChannels);
    } else if (s->hasChannelMap) {
        _AUToFloat(&s->client, s->buffers, frames, s->unmapped, s->client.mChannelsPerFrame);
        _AUMapChannels(s->unmapped, s->client.mChannelsPerFrame, s->scratch, kOutChannels, frames, s->channelMap);
    } else {
        _AUToFloat(&s->client, s->buffers, frames, s->scratch, kOutChannels);
    }
}

static OSStatus outputIOProc(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *input,
                             const AudioTimeStamp *inputTime, AudioBufferList *output,
                             const AudioTimeStamp *outputTime, void *refCon) {
    AudioUnit unit = refCon;
    OutputState *s = S(unit);
    AURenderCallbackStruct cb;
    float *out, gain;
    UInt32 channels, frames, guard = 0;

    if (!s->running)
        return noErr;
    if (s->inputEnabled && input != NULL && input->mNumberBuffers > 0 && s->recorded != NULL) {
        /* The cycle's recorded frames, kept for AudioUnitRender on bus 1;
           the app's input callback is told they are there. */
        UInt32 ch = input->mBuffers[0].mNumberChannels, n;
        const float *in = input->mBuffers[0].mData;
        AURenderCallbackStruct icb;
        AudioUnitRenderActionFlags iflags = 0;

        n = ch > 0 ? input->mBuffers[0].mDataByteSize / (ch * sizeof(float)) : 0;
        if (n > kMaxDeviceFrames)
            n = kMaxDeviceFrames;
        for (UInt32 i = 0; i < n; i++) {
            s->recorded[i * 2] = in[i * ch];
            s->recorded[i * 2 + 1] = in[i * ch + (ch > 1 ? 1 : 0)];
        }
        s->recordedFrames = n;
        s->recordedTime = *inputTime;
        if (pthread_mutex_trylock(&unit->lock) == 0) {
            icb = s->inputCallback;
            pthread_mutex_unlock(&unit->lock);
            if (icb.inputProc != NULL && n > 0)
                icb.inputProc(icb.inputProcRefCon, &iflags, &s->recordedTime, 1, n, NULL);
        }
    }
    if (output == NULL || output->mNumberBuffers == 0 || !s->outputEnabled)
        return noErr;
    channels = output->mBuffers[0].mNumberChannels;
    if (channels == 0)
        return noErr;
    out = output->mBuffers[0].mData;
    frames = output->mBuffers[0].mDataByteSize / (channels * sizeof(float));
    if (frames > kMaxDeviceFrames)
        frames = kMaxDeviceFrames;

    /* The callback may change while running: take it under the lock, or
       keep this cycle silent if the lock is busy. */
    if (pthread_mutex_trylock(&unit->lock) != 0)
        return noErr;
    cb = s->callback;
    gain = s->volume;
    pthread_mutex_unlock(&unit->lock);

    while (s->fifoCount < frames && guard++ < 64) {
        UInt32 need = frames - s->fifoCount, chunk;

        if (s->resampler == NULL) {
            chunk = need < s->maxFrames ? need : s->maxFrames;
            pull(unit, s, cb, chunk, outputTime);
            memcpy(s->fifo + s->fifoCount * kOutChannels, s->scratch, chunk * sizeof(float) * kOutChannels);
            s->fifoCount += chunk;
        } else {
            spx_uint32_t inLen, outLen;

            chunk = (UInt32)ceil(need * s->client.mSampleRate / s->deviceRate);
            if (chunk == 0)
                chunk = 1;
            if (chunk > s->maxFrames)
                chunk = s->maxFrames;
            pull(unit, s, cb, chunk, outputTime);
            inLen = chunk;
            outLen = s->fifoCapacity - s->fifoCount;
            speex_resampler_process_interleaved_float(s->resampler, s->scratch, &inLen,
                                                      s->fifo + s->fifoCount * kOutChannels, &outLen);
            s->fifoCount += outLen;
        }
    }

    if (s->fifoCount < frames)  /* the client gave nothing usable */
        return noErr;
    for (UInt32 i = 0; i < frames; i++) {
        float l = s->fifo[i * 2] * gain, r = s->fifo[i * 2 + 1] * gain;
        if (channels == 1) {
            out[i] += (l + r) * 0.5f;
        } else {
            out[i * channels] += l;
            out[i * channels + 1] += r;
        }
    }
    s->fifoCount -= frames;
    memmove(s->fifo, s->fifo + frames * kOutChannels, s->fifoCount * sizeof(float) * kOutChannels);
    return noErr;
}

/* Bus 1: the cycle's recorded frames, in the app's input format. */
static OSStatus outputRender(AudioUnit unit, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time,
                             UInt32 bus, UInt32 frames, AudioBufferList *data) {
    OutputState *s = S(unit);
    Boolean planar = (s->inputClient.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    UInt32 step;

    if (bus != 1 || !isHAL(unit))
        return kAudioUnitErr_InvalidElement;
    if (!s->inputEnabled || !s->running)
        return kAudioUnitErr_NoConnection;
    if (frames > s->recordedFrames)
        return kAudioUnitErr_TooManyFramesToProcess;
    step = planar ? s->inputClient.mBitsPerChannel / 8 : s->inputClient.mBytesPerFrame;
    for (UInt32 b = 0; b < data->mNumberBuffers; b++)
        if (data->mBuffers[b].mData == NULL || data->mBuffers[b].mDataByteSize < frames * step)
            return kAudio_ParamError;   /* the app gives the buffers */
    /* The recorded frames are stereo: as many channels as the app asks for. */
    if (s->mapped == NULL || s->inputClient.mChannelsPerFrame > 8)
        return kAudioUnitErr_FormatNotSupported;
    _AUMapChannels(s->recorded, kOutChannels, s->mapped, s->inputClient.mChannelsPerFrame, frames, NULL);
    _AUFromFloat(&s->inputClient, s->mapped, frames, data, 0);
    for (UInt32 b = 0; b < data->mNumberBuffers; b++)
        data->mBuffers[b].mDataByteSize = frames * step;
    return noErr;
}

/* ---- Properties ------------------------------------------------------------ */

/* A layout of n channels, each described (left and right for two): the
   form an app reading the device's layout takes most easily. */
static UInt32 layoutSize(UInt32 n) {
    return (UInt32)(offsetof(AudioChannelLayout, mChannelDescriptions) + n * sizeof(AudioChannelDescription));
}

static OSStatus putLayout(void *data, UInt32 *ioSize, UInt32 n) {
    AudioChannelLayout *l = data;

    if (*ioSize < layoutSize(n))
        return kAudioUnitErr_InvalidPropertyValue;
    memset(l, 0, layoutSize(n));
    l->mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelDescriptions;
    l->mNumberChannelDescriptions = n;
    for (UInt32 i = 0; i < n; i++)
        l->mChannelDescriptions[i].mChannelLabel = n == 2 ? (i == 0 ? kAudioChannelLabel_Left : kAudioChannelLabel_Right)
                                                          : kAudioChannelLabel_Discrete_0 + i;
    *ioSize = layoutSize(n);
    return noErr;
}

static OSStatus outputGetPropertyInfo(AudioUnit unit, AudioUnitPropertyID id, AudioUnitScope scope,
                                      AudioUnitElement element, UInt32 *size, Boolean *writable) {
    switch (id) {
    case kAudioUnitProperty_StreamFormat:
        *size = sizeof(AudioStreamBasicDescription);
        *writable = true;
        return noErr;
    case kAudioUnitProperty_SampleRate:
        *size = sizeof(Float64);
        *writable = true;
        return noErr;
    case kAudioOutputUnitProperty_ChannelMap:
        *size = kOutChannels * sizeof(SInt32);
        *writable = true;
        return noErr;
    case kAudioUnitProperty_MaximumFramesPerSlice:
    case kAudioUnitProperty_ShouldAllocateBuffer:
    case kAudioOutputUnitProperty_EnableIO:
    case kAudioOutputUnitProperty_StartTimestampsAtZero:
        *size = sizeof(UInt32);
        *writable = true;
        return noErr;
    case kAudioUnitProperty_ElementCount:
    case kAudioOutputUnitProperty_IsRunning:
    case kAudioOutputUnitProperty_HasIO:
        *size = sizeof(UInt32);
        *writable = false;
        return noErr;
    case kAudioUnitProperty_LastRenderError:
        *size = sizeof(OSStatus);
        *writable = false;
        return noErr;
    case kAudioUnitProperty_Latency:
        *size = sizeof(Float64);
        *writable = false;
        return noErr;
    case kAudioUnitProperty_SetRenderCallback:
    case kAudioOutputUnitProperty_SetInputCallback:
        *size = sizeof(AURenderCallbackStruct);
        *writable = true;
        return noErr;
    case kAudioOutputUnitProperty_CurrentDevice:
        *size = sizeof(AudioDeviceID);
        *writable = true;
        return noErr;
    case kAudioDevicePropertyBufferFrameSize:
        *size = sizeof(UInt32);
        *writable = true;
        return noErr;
    case kAudioUnitProperty_AudioChannelLayout:
    case kAudioDevicePropertyPreferredChannelLayout:
        *size = layoutSize(kOutChannels);
        *writable = id == kAudioUnitProperty_AudioChannelLayout && scope == kAudioUnitScope_Input;
        return noErr;
    default:
        return kAudioUnitErr_InvalidProperty;
    }
}

#define PUT(type, value)                          \
    do {                                          \
        if (*ioSize < sizeof(type))               \
            return kAudioUnitErr_InvalidPropertyValue; \
        *(type *)data = (value);                  \
        *ioSize = sizeof(type);                   \
        return noErr;                             \
    } while (0)

static OSStatus outputGetProperty(AudioUnit unit, AudioUnitPropertyID id, AudioUnitScope scope,
                                  AudioUnitElement element, void *data, UInt32 *ioSize) {
    OutputState *s = S(unit);
    AudioStreamBasicDescription f;

    switch (id) {
    case kAudioUnitProperty_StreamFormat:
        if (element != 0 && !(isHAL(unit) && element == 1))
            return kAudioUnitErr_InvalidElement;
        if (scope == kAudioUnitScope_Input && element == 0)
            f = s->client;
        else if (scope == kAudioUnitScope_Output && element == 1)
            f = s->inputClient;
        else
            deviceFormat(s, &f);
        PUT(AudioStreamBasicDescription, f);
    case kAudioUnitProperty_SampleRate:
        PUT(Float64, scope == kAudioUnitScope_Input ? s->client.mSampleRate : s->deviceRate);
    case kAudioUnitProperty_MaximumFramesPerSlice:
        PUT(UInt32, s->maxFrames);
    case kAudioUnitProperty_ShouldAllocateBuffer:
        PUT(UInt32, s->allocate);
    case kAudioUnitProperty_ElementCount:
        PUT(UInt32, scope == kAudioUnitScope_Global ? 1 : (isHAL(unit) ? 2 : 1));
    case kAudioOutputUnitProperty_IsRunning:
        PUT(UInt32, s->running);
    case kAudioOutputUnitProperty_ChannelMap: {
        SInt32 *map = data;
        if (*ioSize < kOutChannels * sizeof(SInt32))
            return kAudioUnitErr_InvalidPropertyValue;
        for (UInt32 c = 0; c < kOutChannels; c++)
            map[c] = s->hasChannelMap ? s->channelMap[c] : (SInt32)c;
        *ioSize = kOutChannels * sizeof(SInt32);
        return noErr;
    }
    case kAudioOutputUnitProperty_EnableIO:
        PUT(UInt32, element == 0 ? s->outputEnabled : s->inputEnabled);
    case kAudioOutputUnitProperty_HasIO:
        PUT(UInt32, element == 0 ? 1 : (isHAL(unit) && deviceHasInput(s->device)));
    case kAudioOutputUnitProperty_SetInputCallback:
        PUT(AURenderCallbackStruct, s->inputCallback);
    case kAudioOutputUnitProperty_StartTimestampsAtZero:
        PUT(UInt32, 1);
    case kAudioUnitProperty_LastRenderError: {
        OSStatus e = s->lastRenderError;
        s->lastRenderError = noErr;
        PUT(OSStatus, e);
    }
    case kAudioUnitProperty_Latency: {
        /* From a render to the speaker: the service runs the safety
           offset and two cycles ahead, and the device adds its own. */
        UInt32 frames = deviceUInt32(s->device, kAudioDevicePropertyLatency, kAudioObjectPropertyScopeOutput) +
                        deviceUInt32(s->device, kAudioDevicePropertySafetyOffset, kAudioObjectPropertyScopeOutput) +
                        2 * deviceUInt32(s->device, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal);
        PUT(Float64, s->deviceRate > 0 ? frames / s->deviceRate : 0);
    }
    case kAudioUnitProperty_SetRenderCallback:
        PUT(AURenderCallbackStruct, s->callback);
    case kAudioOutputUnitProperty_CurrentDevice:
        PUT(AudioDeviceID, s->device);
    case kAudioDevicePropertyBufferFrameSize:
        /* The device's, as a HAL output unit passes it through. */
        PUT(UInt32, deviceUInt32(s->device, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal));
    case kAudioUnitProperty_AudioChannelLayout:
    case kAudioDevicePropertyPreferredChannelLayout:
        /* The unit plays interleaved stereo to the device. */
        return putLayout(data, ioSize, kOutChannels);
    default:
        return kAudioUnitErr_InvalidProperty;
    }
}

static OSStatus outputSetProperty(AudioUnit unit, AudioUnitPropertyID id, AudioUnitScope scope,
                                  AudioUnitElement element, const void *data, UInt32 size) {
    OutputState *s = S(unit);
    OSStatus status = noErr;
    bool reinitialize = false;

    if (data == NULL)
        return kAudio_ParamError;
    pthread_mutex_lock(&unit->lock);
    switch (id) {
    case kAudioUnitProperty_StreamFormat: {
        const AudioStreamBasicDescription *f = data;
        if (size < sizeof(*f)) {
            status = kAudioUnitErr_InvalidPropertyValue;
        } else if (!_AUFormatIsSupported(f)) {
            status = kAudioUnitErr_FormatNotSupported;
        } else if (scope == kAudioUnitScope_Input && element == 0) {
            /* An initialized unit takes the new format while it is not
               running: it is initialized again for it (mpv sets the
               format after initializing). */
            if (s->initialized && s->running)
                status = kAudioUnitErr_Initialized;
            else {
                reinitialize = s->initialized && memcmp(&s->client, f, sizeof(*f)) != 0;
                s->client = *f;
            }
        } else if (scope == kAudioUnitScope_Output && element == 0) {
            /* The device side: its rate is the device's. */
            if (fabs(f->mSampleRate - s->deviceRate) > 0.5)
                status = kAudioUnitErr_FormatNotSupported;
        } else if (scope == kAudioUnitScope_Output && element == 1 && isHAL(unit)) {
            /* What the app gets from the input: at the device's rate. */
            if (fabs(f->mSampleRate - s->deviceRate) > 0.5)
                status = kAudioUnitErr_FormatNotSupported;
            else if (s->initialized)
                status = kAudioUnitErr_Initialized;
            else
                s->inputClient = *f;
        } else if (scope == kAudioUnitScope_Input && element == 1 && isHAL(unit)) {
            if (fabs(f->mSampleRate - s->deviceRate) > 0.5)
                status = kAudioUnitErr_FormatNotSupported;
        } else {
            status = element > 1 ? kAudioUnitErr_InvalidElement : kAudioUnitErr_FormatNotSupported;
        }
        break;
    }
    case kAudioUnitProperty_SampleRate:
        if (size < sizeof(Float64) || *(const Float64 *)data <= 0)
            status = kAudioUnitErr_InvalidPropertyValue;
        else if (scope != kAudioUnitScope_Input)
            status = fabs(*(const Float64 *)data - s->deviceRate) > 0.5 ? kAudioUnitErr_FormatNotSupported : noErr;
        else if (s->initialized && s->running)
            status = kAudioUnitErr_Initialized;
        else {
            reinitialize = s->initialized && s->client.mSampleRate != *(const Float64 *)data;
            s->client.mSampleRate = *(const Float64 *)data;
        }
        break;
    case kAudioUnitProperty_MaximumFramesPerSlice:
        if (size < sizeof(UInt32) || *(const UInt32 *)data == 0 || *(const UInt32 *)data > 65536)
            status = kAudioUnitErr_InvalidPropertyValue;
        else if (s->initialized)
            status = kAudioUnitErr_Initialized;
        else
            s->maxFrames = *(const UInt32 *)data;
        break;
    case kAudioUnitProperty_ShouldAllocateBuffer:
        if (size < sizeof(UInt32))
            status = kAudioUnitErr_InvalidPropertyValue;
        else
            s->allocate = *(const UInt32 *)data != 0;
        break;
    case kAudioUnitProperty_SetRenderCallback:
        if (size < sizeof(AURenderCallbackStruct))
            status = kAudioUnitErr_InvalidPropertyValue;
        else
            s->callback = *(const AURenderCallbackStruct *)data;
        break;
    case kAudioOutputUnitProperty_ChannelMap: {
        /* One entry per device channel (the unit plays stereo: the first
           two count; missing ones are silent). */
        const SInt32 *map = data;
        UInt32 n = size / sizeof(SInt32);
        if (element != 0 || n == 0) {
            status = element != 0 ? kAudioUnitErr_InvalidElement : kAudioUnitErr_InvalidPropertyValue;
            break;
        }
        for (UInt32 c = 0; c < kOutChannels; c++)
            s->channelMap[c] = c < n ? map[c] : -1;
        s->hasChannelMap = true;
        break;
    }
    case kAudioOutputUnitProperty_EnableIO:
        if (size < sizeof(UInt32))
            status = kAudioUnitErr_InvalidPropertyValue;
        else if (s->initialized)
            status = kAudioUnitErr_Initialized;
        else if (element == 0 && scope == kAudioUnitScope_Output)
            s->outputEnabled = *(const UInt32 *)data != 0;
        else if (element == 1 && scope == kAudioUnitScope_Input && isHAL(unit))
            s->inputEnabled = *(const UInt32 *)data != 0;
        else
            status = kAudioUnitErr_InvalidElement;
        break;
    case kAudioOutputUnitProperty_SetInputCallback:
        if (size < sizeof(AURenderCallbackStruct))
            status = kAudioUnitErr_InvalidPropertyValue;
        else
            s->inputCallback = *(const AURenderCallbackStruct *)data;
        break;
    case kAudioOutputUnitProperty_StartTimestampsAtZero:
        break;
    case kAudioOutputUnitProperty_CurrentDevice: {
        AudioDeviceID d;
        if (size < sizeof(AudioDeviceID)) {
            status = kAudioUnitErr_InvalidPropertyValue;
            break;
        }
        d = *(const AudioDeviceID *)data;
        if (s->initialized) {
            status = d == s->device ? noErr : kAudioUnitErr_Initialized;
        } else if (d == kAudioObjectUnknown) {
            s->deviceSet = false;
            s->device = defaultDevice();
            s->deviceRate = rateOf(s->device);
        } else if (rateOf(d) <= 0) {
            status = kAudioUnitErr_InvalidPropertyValue;
        } else {
            s->deviceSet = true;
            s->device = d;
            s->deviceRate = rateOf(d);
        }
        break;
    }
    case kAudioDevicePropertyBufferFrameSize: {
        /* Set on the device; the unit's listeners hear of it. */
        AudioObjectPropertyAddress a = { kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal,
                                         kAudioObjectPropertyElementMain };
        if (size < sizeof(UInt32))
            status = kAudioUnitErr_InvalidPropertyValue;
        else
            status = AudioObjectSetPropertyData(s->device, &a, 0, NULL, sizeof(UInt32), data);
        break;
    }
    case kAudioUnitProperty_AudioChannelLayout: {
        /* The client's layout: stereo, or two channels described, is
           what the unit plays; anything else it would only mix wrongly. */
        const AudioChannelLayout *l = data;
        if (scope != kAudioUnitScope_Input || size < offsetof(AudioChannelLayout, mChannelDescriptions))
            status = kAudioUnitErr_InvalidProperty;
        else if (l->mChannelLayoutTag == kAudioChannelLayoutTag_Stereo ||
                 l->mChannelLayoutTag == kAudioChannelLayoutTag_StereoHeadphones ||
                 (l->mChannelLayoutTag == kAudioChannelLayoutTag_UseChannelDescriptions &&
                  l->mNumberChannelDescriptions == kOutChannels))
            status = noErr;
        else
            status = kAudioUnitErr_FormatNotSupported;
        break;
    }
    default:
        status = kAudioUnitErr_InvalidProperty;
        break;
    }
    pthread_mutex_unlock(&unit->lock);
    if (status == noErr && reinitialize) {
        AudioStreamBasicDescription client = s->client;

        outputUninitialize(unit);
        s->client = client;
        status = outputInitialize(unit);
    }
    return status;
}

/* ---- Parameters ------------------------------------------------------------ */

static OSStatus outputGetParameter(AudioUnit unit, AudioUnitParameterID id, AudioUnitScope scope,
                                   AudioUnitElement element, AudioUnitParameterValue *value) {
    if (id != kHALOutputParam_Volume)
        return kAudioUnitErr_InvalidParameter;
    *value = S(unit)->volume;
    return noErr;
}

static OSStatus outputSetParameter(AudioUnit unit, AudioUnitParameterID id, AudioUnitScope scope,
                                   AudioUnitElement element, AudioUnitParameterValue value) {
    if (id != kHALOutputParam_Volume)
        return kAudioUnitErr_InvalidParameter;
    if (!(value >= 0 && value <= 1))
        return kAudioUnitErr_InvalidPropertyValue;
    pthread_mutex_lock(&unit->lock);
    S(unit)->volume = value;
    pthread_mutex_unlock(&unit->lock);
    return noErr;
}

const AUClass _AUOutputClass = {
    .create = outputCreate,
    .dispose = outputDispose,
    .initialize = outputInitialize,
    .uninitialize = outputUninitialize,
    .getPropertyInfo = outputGetPropertyInfo,
    .getProperty = outputGetProperty,
    .setProperty = outputSetProperty,
    .getParameter = outputGetParameter,
    .setParameter = outputSetParameter,
    .render = outputRender,
    .reset = outputReset,
    .start = outputStart,
    .stop = outputStop,
};
