/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * No camera or microphone is driven yet: there are no capture devices, so
 * no input can be made; sessions run with what they have (nothing).
 */

#import <AVFoundation/AVCapture.h>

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

/* Nothing to ask permission for: no device can be used. */
+ (AVAuthorizationStatus)authorizationStatusForMediaType:(AVMediaType)mediaType {
    return AVAuthorizationStatusRestricted;
}

+ (void)requestAccessForMediaType:(AVMediaType)mediaType completionHandler:(void (^)(BOOL))handler {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        handler(NO);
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
