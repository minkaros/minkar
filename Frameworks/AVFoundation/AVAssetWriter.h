/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The asset writer: media written to a file through its inputs. Minkar
 * has no video encoder yet (VideoToolbox makes no compression session), so
 * a writer cannot start: startWriting says so once in the system log and
 * fails with AVErrorEncoderNotFound, and its inputs take no media.
 */

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <AVFoundation/AVMediaFormat.h>

NS_ASSUME_NONNULL_BEGIN

/* The order of the AVAssetWriterStatus reference documentation, written
   from the session's knowledge of that page, without network access to
   fetch it; to be checked by the audit. */
typedef NS_ENUM(NSInteger, AVAssetWriterStatus) {
    AVAssetWriterStatusUnknown = 0,
    AVAssetWriterStatusWriting,
    AVAssetWriterStatusCompleted,
    AVAssetWriterStatusFailed,
    AVAssetWriterStatusCancelled,
};

@interface AVAssetWriterInput : NSObject
+ (instancetype)assetWriterInputWithMediaType:(AVMediaType)mediaType
                               outputSettings:(nullable NSDictionary<NSString *, id> *)outputSettings;
- (instancetype)initWithMediaType:(AVMediaType)mediaType
                   outputSettings:(nullable NSDictionary<NSString *, id> *)outputSettings;
@property (readonly) AVMediaType mediaType;
@property (nullable, readonly) NSDictionary<NSString *, id> *outputSettings;
@property BOOL expectsMediaDataInRealTime;
@property CGAffineTransform transform;
@property (readonly, getter=isReadyForMoreMediaData) BOOL readyForMoreMediaData;
- (void)requestMediaDataWhenReadyOnQueue:(dispatch_queue_t)queue usingBlock:(void (^)(void))block;
- (BOOL)appendSampleBuffer:(CMSampleBufferRef)sampleBuffer;
- (void)markAsFinished;
@end

@interface AVAssetWriterInputPixelBufferAdaptor : NSObject
+ (instancetype)assetWriterInputPixelBufferAdaptorWithAssetWriterInput:(AVAssetWriterInput *)input
    sourcePixelBufferAttributes:(nullable NSDictionary<NSString *, id> *)sourcePixelBufferAttributes;
- (instancetype)initWithAssetWriterInput:(AVAssetWriterInput *)input
             sourcePixelBufferAttributes:(nullable NSDictionary<NSString *, id> *)sourcePixelBufferAttributes;
@property (readonly) AVAssetWriterInput *assetWriterInput;
@property (nullable, readonly) NSDictionary<NSString *, id> *sourcePixelBufferAttributes;
/* NULL until the writer starts, which it cannot yet. */
@property (nullable, readonly) CVPixelBufferPoolRef pixelBufferPool;
- (BOOL)appendPixelBuffer:(CVPixelBufferRef)pixelBuffer withPresentationTime:(CMTime)presentationTime;
@end

@interface AVAssetWriter : NSObject
+ (nullable instancetype)assetWriterWithURL:(NSURL *)outputURL fileType:(AVFileType)outputFileType
                                      error:(NSError * _Nullable * _Nullable)outError;
- (nullable instancetype)initWithURL:(NSURL *)outputURL fileType:(AVFileType)outputFileType
                               error:(NSError * _Nullable * _Nullable)outError;
@property (readonly, copy) NSURL *outputURL;
@property (readonly, copy) AVFileType outputFileType;
@property (readonly) AVAssetWriterStatus status;
@property (nullable, readonly) NSError *error;
@property (readonly) NSArray<AVAssetWriterInput *> *inputs;
@property BOOL shouldOptimizeForNetworkUse;
@property CMTime movieFragmentInterval;
- (BOOL)canAddInput:(AVAssetWriterInput *)input;
- (void)addInput:(AVAssetWriterInput *)input;
- (BOOL)startWriting;
- (void)startSessionAtSourceTime:(CMTime)startTime;
- (void)endSessionAtSourceTime:(CMTime)endTime;
- (void)cancelWriting;
- (void)finishWritingWithCompletionHandler:(void (^)(void))handler;
@end

NS_ASSUME_NONNULL_END
