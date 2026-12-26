/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * No camera or microphone is driven yet: there are no capture devices, so
 * no input can be made; sessions run with what they have (nothing).
 *
 * Whether the app may record from the microphone is the user's (ADR 0010):
 * asked once, by requestAccessForMediaType: with AVMediaTypeAudio, and kept
 * by permissionsd; audiod gives an app that may not record silence, on any
 * path. There is no camera: a request for video is answered no without
 * asking, and its status stays restricted.
 */

#import <AVFoundation/AVCapture.h>
#define PERMISSIONS_NO_CLIENT
#include "Permissions.h"

/* AVPermission.c. */
extern int _AVMicrophoneStatus(void);
extern int _AVMicrophoneRequest(void);

#define KEY(name) NSString *const name = @#name
KEY(AVCaptureDeviceTypeBuiltInWideAngleCamera);
KEY(AVCaptureDeviceTypeExternalUnknown);
KEY(AVCaptureDeviceTypeExternal);
KEY(AVCaptureDeviceTypeBuiltInMicrophone);
/* MINKAR-INTERFACE-UNSOURCED: the strings of these two (VSCodium reads
   them, 19 Dec 2026); each is its own name, as the keys above. */
KEY(AVCaptureDeviceTypeMicrophone);
KEY(AVCaptureDeviceTypeContinuityCamera);
KEY(AVCaptureDeviceWasConnectedNotification);
KEY(AVCaptureDeviceWasDisconnectedNotification);
KEY(AVCaptureSessionDidStartRunningNotification);
KEY(AVCaptureSessionDidStopRunningNotification);
KEY(AVCaptureSessionRuntimeErrorNotification);
KEY(AVCaptureSessionErrorKey);
KEY(AVCaptureSessionPresetHigh);
KEY(AVCaptureSessionPresetMedium);
KEY(AVCaptureSessionPresetLow);
KEY(AVCaptureSessionPreset352x288);
KEY(AVCaptureSessionPreset640x480);
KEY(AVCaptureSessionPreset1280x720);

@implementation AVCaptureDevice

+ (NSArray<AVCaptureDevice *> *)devices {
    return @[];
}

+ (NSArray<AVCaptureDevice *> *)devicesWithMediaType:(AVMediaType)mediaType {
    return @[];
}

+ (AVCaptureDevice *)defaultDeviceWithMediaType:(AVMediaType)mediaType {
    return nil;
}

+ (AVCaptureDevice *)deviceWithUniqueID:(NSString *)deviceUniqueID {
    return nil;
}

/* Audio: the user's answer about this app. Anything else: no device can be
   used, and nothing can change that. */
+ (AVAuthorizationStatus)authorizationStatusForMediaType:(AVMediaType)mediaType {
    if (![mediaType isEqual:AVMediaTypeAudio])
        return AVAuthorizationStatusRestricted;
    switch (_AVMicrophoneStatus()) {
    case PERMISSION_ALLOWED:
        return AVAuthorizationStatusAuthorized;
    case PERMISSION_DENIED:
        return AVAuthorizationStatusDenied;
    default:
        return AVAuthorizationStatusNotDetermined;
    }
}

/* The user is asked the first time (in the user's session; the app's
   NSMicrophoneUsageDescription is shown as its own words, and without one
   it is not asked); afterwards the answer is what the user chose. One
   question at a time; the handler runs on a queue of its own. */
+ (void)requestAccessForMediaType:(AVMediaType)mediaType completionHandler:(void (^)(BOOL))handler {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    BOOL audio = [mediaType isEqual:AVMediaTypeAudio];

    dispatch_once(&once, ^{
        queue = dispatch_queue_create("org.minkar.AVFoundation.authorization", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(queue, ^{
        BOOL granted = audio && _AVMicrophoneRequest() == PERMISSION_ALLOWED;
        if (handler)
            handler(granted);
    });
}

- (NSArray *)formats {
    return @[];
}

- (BOOL)hasMediaType:(AVMediaType)mediaType {
    return NO;
}

- (BOOL)lockForConfiguration:(NSError **)outError {
    return NO;
}

- (void)unlockForConfiguration {
}

@end

@implementation AVCaptureDeviceDiscoverySession

+ (instancetype)discoverySessionWithDeviceTypes:(NSArray<AVCaptureDeviceType> *)deviceTypes
                                      mediaType:(AVMediaType)mediaType position:(AVCaptureDevicePosition)position {
    return [[self alloc] init];
}

- (NSArray<AVCaptureDevice *> *)devices {
    return @[];
}

@end

@implementation AVCaptureInput
@end

@implementation AVCaptureScreenInput {
    CGDirectDisplayID _displayID;
}

- (instancetype)initWithDisplayID:(CGDirectDisplayID)displayID {
    CGDirectDisplayID displays[32];
    uint32_t count = 0;
    BOOL online = NO;
    if (CGGetOnlineDisplayList(32, displays, &count) == kCGErrorSuccess)
        for (uint32_t i = 0; i < count; i++)
            if (displays[i] == displayID)
                online = YES;
    if (!online || (self = [super init]) == nil)
        return nil;
    _displayID = displayID;
    _minFrameDuration = kCMTimeInvalid;
    _cropRect = CGRectInfinite;
    _scaleFactor = 1;
    _capturesCursor = YES;
    _removesDuplicateFrames = YES;
    return self;
}

@end

@implementation AVCaptureDeviceInput

+ (instancetype)deviceInputWithDevice:(AVCaptureDevice *)device error:(NSError **)outError {
    return [[self alloc] initWithDevice:device error:outError];
}

- (instancetype)initWithDevice:(AVCaptureDevice *)device error:(NSError **)outError {
    if (outError != NULL)
        *outError = [NSError errorWithDomain:@"AVFoundationErrorDomain" code:-11814 /* AVErrorDeviceNotConnected */
                                    userInfo:nil];
    return nil;
}

@end

@implementation AVCaptureOutput
@end

@implementation AVCaptureVideoDataOutput {
    __weak id _delegate;
    dispatch_queue_t _queue;
}

- (void)setSampleBufferDelegate:(id<AVCaptureVideoDataOutputSampleBufferDelegate>)delegate queue:(dispatch_queue_t)queue {
    _delegate = delegate;
    _queue = queue;
}

- (id<AVCaptureVideoDataOutputSampleBufferDelegate>)sampleBufferDelegate {
    return _delegate;
}

- (dispatch_queue_t)sampleBufferCallbackQueue {
    return _queue;
}

- (NSArray<NSNumber *> *)availableVideoCVPixelFormatTypes {
    return @[];
}

@end

/* Like the video output: no microphone is driven yet, so no buffer
   reaches the delegate. */
@implementation AVCaptureAudioDataOutput {
    __weak id _delegate;
    dispatch_queue_t _queue;
}

- (void)setSampleBufferDelegate:(id<AVCaptureAudioDataOutputSampleBufferDelegate>)delegate queue:(dispatch_queue_t)queue {
    _delegate = delegate;
    _queue = queue;
}

- (id<AVCaptureAudioDataOutputSampleBufferDelegate>)sampleBufferDelegate {
    return _delegate;
}

- (dispatch_queue_t)sampleBufferCallbackQueue {
    return _queue;
}

/* The settings the output gives: its own, or none until a device is
   connected. */
- (NSDictionary<NSString *, id> *)recommendedAudioSettingsForAssetWriterWithOutputFileType:(NSString *)outputFileType {
    return self.audioSettings;
}

@end

@implementation AVCaptureSession {
    NSMutableArray *_inputs;
    NSMutableArray *_outputs;
    BOOL _running;
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _inputs = [NSMutableArray array];
        _outputs = [NSMutableArray array];
        _sessionPreset = AVCaptureSessionPresetHigh;
    }
    return self;
}

- (NSArray *)inputs {
    return [_inputs copy];
}

- (NSArray *)outputs {
    return [_outputs copy];
}

- (BOOL)isRunning {
    return _running;
}

- (BOOL)canSetSessionPreset:(AVCaptureSessionPreset)preset {
    return YES;
}

- (BOOL)canAddInput:(AVCaptureInput *)input {
    return input != nil && ![_inputs containsObject:input];
}

- (void)addInput:(AVCaptureInput *)input {
    if ([self canAddInput:input])
        [_inputs addObject:input];
}

- (void)removeInput:(AVCaptureInput *)input {
    [_inputs removeObject:input];
}

- (BOOL)canAddOutput:(AVCaptureOutput *)output {
    return output != nil && ![_outputs containsObject:output];
}

- (void)addOutput:(AVCaptureOutput *)output {
    if ([self canAddOutput:output])
        [_outputs addObject:output];
}

- (void)removeOutput:(AVCaptureOutput *)output {
    [_outputs removeObject:output];
}

- (void)beginConfiguration {
}

- (void)commitConfiguration {
}

- (void)startRunning {
    if (_running)
        return;
    _running = YES;
    [[NSNotificationCenter defaultCenter] postNotificationName:AVCaptureSessionDidStartRunningNotification object:self];
}

- (void)stopRunning {
    if (!_running)
        return;
    _running = NO;
    [[NSNotificationCenter defaultCenter] postNotificationName:AVCaptureSessionDidStopRunningNotification object:self];
}

@end

@implementation AVCapturePhotoSettings

static int64_t nextPhotoID(void) {
    static int64_t last;
    return __atomic_add_fetch(&last, 1, __ATOMIC_RELAXED);
}

+ (instancetype)photoSettings {
    return [self photoSettingsWithFormat:nil];
}

+ (instancetype)photoSettingsWithFormat:(NSDictionary<NSString *, id> *)format {
    AVCapturePhotoSettings *settings = [[self alloc] init];
    settings->_format = [format copy];
    return settings;
}

+ (instancetype)photoSettingsFromPhotoSettings:(AVCapturePhotoSettings *)photoSettings {
    AVCapturePhotoSettings *settings = [self photoSettingsWithFormat:photoSettings.format];
    settings.flashMode = photoSettings.flashMode;
    return settings;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _uniqueID = nextPhotoID();
    return self;
}

/* A copy keeps the unique ID: it is the same photo's settings. */
- (id)copyWithZone:(NSZone *)zone {
    AVCapturePhotoSettings *copy = [[[self class] allocWithZone:zone] init];
    copy->_uniqueID = _uniqueID;
    copy->_format = _format;
    copy->_flashMode = _flashMode;
    return copy;
}

@end

@implementation AVCapturePhotoOutput

- (NSArray<NSNumber *> *)availablePhotoPixelFormatTypes {
    return @[];
}

- (NSArray<AVVideoCodecType> *)availablePhotoCodecTypes {
    return @[];
}

- (NSArray<NSNumber *> *)supportedFlashModes {
    return @[];
}

- (void)capturePhotoWithSettings:(AVCapturePhotoSettings *)settings delegate:(id<AVCapturePhotoCaptureDelegate>)delegate {
    [NSException raise:NSInvalidArgumentException format:@"%@: no active and enabled video connection", self];
}

@end
