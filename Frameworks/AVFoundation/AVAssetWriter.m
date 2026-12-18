/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See AVAssetWriter.h.
 */

#import <AVFoundation/AVAssetWriter.h>
#import <AVFoundation/AVError.h>
#import <Foundation/NSRaise.h>

@implementation AVAssetWriterInput {
    AVMediaType _mediaType;
    NSDictionary *_outputSettings;
}

@synthesize expectsMediaDataInRealTime = _expectsMediaDataInRealTime;
@synthesize transform = _transform;

+ (instancetype)assetWriterInputWithMediaType:(AVMediaType)mediaType outputSettings:(NSDictionary *)outputSettings {
    return [[self alloc] initWithMediaType:mediaType outputSettings:outputSettings];
}

- (instancetype)initWithMediaType:(AVMediaType)mediaType outputSettings:(NSDictionary *)outputSettings {
    if ((self = [super init]) != nil) {
        _mediaType = [mediaType copy];
        _outputSettings = [outputSettings copy];
        _transform = CGAffineTransformIdentity;
    }
    return self;
}


- (AVMediaType)mediaType { return _mediaType; }
- (NSDictionary *)outputSettings { return _outputSettings; }

/* The writer never starts, so no media is wanted. */
- (BOOL)isReadyForMoreMediaData { return NO; }

- (void)requestMediaDataWhenReadyOnQueue:(dispatch_queue_t)queue usingBlock:(void (^)(void))block {
    NSUnimplementedMethod(); /* never ready: the block is not called */
}

- (BOOL)appendSampleBuffer:(CMSampleBufferRef)sampleBuffer { return NO; }
- (void)markAsFinished {}
@end

@implementation AVAssetWriterInputPixelBufferAdaptor {
    AVAssetWriterInput *_input;
    NSDictionary *_attributes;
}

+ (instancetype)assetWriterInputPixelBufferAdaptorWithAssetWriterInput:(AVAssetWriterInput *)input
                                           sourcePixelBufferAttributes:(NSDictionary *)attributes {
    return [[self alloc] initWithAssetWriterInput:input sourcePixelBufferAttributes:attributes];
}

- (instancetype)initWithAssetWriterInput:(AVAssetWriterInput *)input sourcePixelBufferAttributes:(NSDictionary *)attributes {
    if ((self = [super init]) != nil) {
        _input = input;
        _attributes = [attributes copy];
    }
    return self;
}


- (AVAssetWriterInput *)assetWriterInput { return _input; }
- (NSDictionary *)sourcePixelBufferAttributes { return _attributes; }
- (CVPixelBufferPoolRef)pixelBufferPool { return NULL; }
- (BOOL)appendPixelBuffer:(CVPixelBufferRef)pixelBuffer withPresentationTime:(CMTime)presentationTime { return NO; }
@end

@implementation AVAssetWriter {
    NSURL *_outputURL;
    AVFileType _outputFileType;
    AVAssetWriterStatus _status;
    NSError *_error;
    NSMutableArray *_inputs;
}

@synthesize shouldOptimizeForNetworkUse = _shouldOptimizeForNetworkUse;
@synthesize movieFragmentInterval = _movieFragmentInterval;

+ (instancetype)assetWriterWithURL:(NSURL *)outputURL fileType:(AVFileType)outputFileType error:(NSError **)outError {
    return [[self alloc] initWithURL:outputURL fileType:outputFileType error:outError];
}

- (instancetype)initWithURL:(NSURL *)outputURL fileType:(AVFileType)outputFileType error:(NSError **)outError {
    if (outputURL == nil || ![outputURL isFileURL] || outputFileType == nil) {
        if (outError != NULL)
            *outError = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteInvalidFileNameError userInfo:nil];
        return nil;
    }
    if ((self = [super init]) != nil) {
        _outputURL = [outputURL copy];
        _outputFileType = [outputFileType copy];
        _inputs = [[NSMutableArray alloc] init];
        _movieFragmentInterval = kCMTimeInvalid;
    }
    return self;
}


- (NSURL *)outputURL { return _outputURL; }
- (AVFileType)outputFileType { return _outputFileType; }
- (AVAssetWriterStatus)status { return _status; }
- (NSError *)error { return _error; }
- (NSArray *)inputs { return [_inputs copy]; }

- (BOOL)canAddInput:(AVAssetWriterInput *)input {
    return input != nil && _status == AVAssetWriterStatusUnknown && ![_inputs containsObject:input];
}

- (void)addInput:(AVAssetWriterInput *)input {
    if ([self canAddInput:input])
        [_inputs addObject:input];
}

- (BOOL)startWriting {
    NSUnimplementedMethod(); /* no encoder */
    if (_status != AVAssetWriterStatusUnknown)
        return NO;
    _status = AVAssetWriterStatusFailed;
    _error = [[NSError alloc] initWithDomain:AVFoundationErrorDomain code:AVErrorEncoderNotFound userInfo:nil];
    return NO;
}

- (void)startSessionAtSourceTime:(CMTime)startTime {}
- (void)endSessionAtSourceTime:(CMTime)endTime {}

- (void)cancelWriting {
    if (_status == AVAssetWriterStatusUnknown || _status == AVAssetWriterStatusWriting)
        _status = AVAssetWriterStatusCancelled;
}

- (void)finishWritingWithCompletionHandler:(void (^)(void))handler {
    if (handler != nil)
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), handler);
}
@end
