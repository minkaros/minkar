/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The image generator. Each request reads the first video track from the
 * requested time with an AVAssetReader (BGRA frames), keeps the first
 * frame at or after the earliest time the tolerance allows, and makes a
 * CGImage of it: turned by the track's preferred transform when asked,
 * and scaled down to fit maximumSize, keeping its proportions. Requests
 * made asynchronously run one after another on a queue of their own.
 */

#import <AVFoundation/AVAssetImageGenerator.h>
#import <AVFoundation/AVAsset.h>
#import <AVFoundation/AVAssetReader.h>
#import <AVFoundation/AVError.h>
#import <AVFoundation/AVMediaFormat.h>
#import <AVFoundation/AVTime.h>
#import <CoreVideo/CoreVideo.h>

static NSError *generatorError(NSInteger code, CMTime time) {
    return [NSError errorWithDomain:AVFoundationErrorDomain code:code
                           userInfo:@{AVErrorTimeKey : [NSValue valueWithCMTime:time]}];
}

static void releaseBytes(void *info, const void *data, size_t size) {
    (void)info;
    (void)size;
    free((void *)data);
}

/* A CGImage of a BGRA pixel buffer (its own copy of the pixels). */
static CGImageRef imageOfPixelBuffer(CVPixelBufferRef pb) {
    if (CVPixelBufferGetPixelFormatType(pb) != kCVPixelFormatType_32BGRA)
        return NULL;
    if (CVPixelBufferLockBaseAddress(pb, kCVPixelBufferLock_ReadOnly) != kCVReturnSuccess)
        return NULL;
    size_t w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb);
    size_t stride = CVPixelBufferGetBytesPerRow(pb);
    const uint8_t *base = CVPixelBufferGetBaseAddress(pb);
    CGImageRef image = NULL;
    uint8_t *copy = (base != NULL && w > 0 && h > 0) ? malloc(stride * h) : NULL;
    if (copy != NULL) {
        memcpy(copy, base, stride * h);
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, copy, stride * h, releaseBytes);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        image = CGImageCreate(w, h, 8, 32, stride, space,
                              kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst, provider, NULL,
                              false, kCGRenderingIntentDefault);
        CGColorSpaceRelease(space);
        CGDataProviderRelease(provider);
    }
    CVPixelBufferUnlockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
    return image;
}

/* The image turned by a transform and scaled to fit a maximum size (zero:
   no limit). The source image is given back unchanged when neither
   applies. */
static CGImageRef finishImage(CGImageRef image, CGAffineTransform transform, CGSize maximum) {
    CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGRect turned = CGRectApplyAffineTransform(CGRectMake(0, 0, w, h), transform);
    CGFloat tw = fabs(turned.size.width), th = fabs(turned.size.height);
    CGFloat scale = 1;
    if (maximum.width > 0 && tw > maximum.width)
        scale = MIN(scale, maximum.width / tw);
    if (maximum.height > 0 && th > maximum.height)
        scale = MIN(scale, maximum.height / th);
    if (CGAffineTransformIsIdentity(transform) && scale == 1)
        return CGImageRetain(image);
    size_t ow = MAX((size_t)1, (size_t)llround(tw * scale)), oh = MAX((size_t)1, (size_t)llround(th * scale));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, ow, oh, 8, 0, space,
                                                 kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return NULL;
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextScaleCTM(context, scale, scale);
    /* The transform maps the frame (y down) to the display; the context's
       y goes up, so the frame is turned in a flipped space. */
    CGContextTranslateCTM(context, 0, th);
    CGContextScaleCTM(context, 1, -1);
    CGContextTranslateCTM(context, -turned.origin.x, -turned.origin.y);
    CGContextConcatCTM(context, transform);
    CGContextTranslateCTM(context, 0, h);
    CGContextScaleCTM(context, 1, -1);
    CGContextDrawImage(context, CGRectMake(0, 0, w, h), image);
    CGImageRef result = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return result;
}

@implementation AVAssetImageGenerator {
    dispatch_queue_t _queue;
    NSUInteger _generation; /* raised by cancelAllCGImageGeneration */
}

+ (instancetype)assetImageGeneratorWithAsset:(AVAsset *)asset {
    return [[self alloc] initWithAsset:asset];
}

- (instancetype)initWithAsset:(AVAsset *)asset {
    if ((self = [super init]) != nil) {
        _asset = asset;
        _maximumSize = CGSizeZero;
        _requestedTimeToleranceBefore = kCMTimePositiveInfinity;
        _requestedTimeToleranceAfter = kCMTimePositiveInfinity;
        _queue = dispatch_queue_create("org.minkar.AVFoundation.imagegenerator", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (CGImageRef)copyCGImageAtTime:(CMTime)requestedTime actualTime:(CMTime *)actualTime error:(NSError **)outError {
    NSError *error = nil;
    CGImageRef image = NULL;
    AVAssetTrack *track = [self.asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (actualTime != NULL)
        *actualTime = kCMTimeInvalid;
    if (track == nil || !CMTIME_IS_NUMERIC(requestedTime)) {
        error = generatorError(track == nil ? AVErrorOperationNotSupportedForAsset : AVErrorNoImageAtTime,
                               requestedTime);
        goto done;
    }
    {
        /* The earliest frame that may stand for the requested time. */
        CMTime before = self.requestedTimeToleranceBefore;
        CMTime start = CMTIME_IS_NUMERIC(before) ? CMTimeSubtract(requestedTime, before) : kCMTimeZero;
        if (CMTimeCompare(start, kCMTimeZero) < 0)
            start = kCMTimeZero;
        CMTime after = self.requestedTimeToleranceAfter;
        CMTime latest = CMTIME_IS_NUMERIC(after) ? CMTimeAdd(requestedTime, after) : kCMTimePositiveInfinity;

        AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:self.asset error:&error];
        if (reader == nil)
            goto done;
        NSDictionary *settings = @{(__bridge NSString *)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA)};
        AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track
                                                                                       outputSettings:settings];
        if (![reader canAddOutput:output]) {
            error = generatorError(AVErrorDecoderNotFound, requestedTime);
            goto done;
        }
        [reader addOutput:output];
        reader.timeRange = CMTimeRangeMake(start, kCMTimePositiveInfinity);
        if (![reader startReading]) {
            error = reader.error ?: generatorError(AVErrorDecodeFailed, requestedTime);
            goto done;
        }
        CMSampleBufferRef sample;
        while ((sample = [output copyNextSampleBuffer]) != NULL) {
            CMTime pts = CMSampleBufferGetPresentationTimeStamp(sample);
            CVImageBufferRef pixels = CMSampleBufferGetImageBuffer(sample);
            if (pixels != NULL && (!CMTIME_IS_NUMERIC(pts) || CMTimeCompare(pts, start) >= 0)) {
                if (CMTIME_IS_NUMERIC(pts) && CMTimeCompare(pts, latest) > 0) {
                    CFRelease(sample);
                    break;
                }
                CGImageRef frame = imageOfPixelBuffer((CVPixelBufferRef)pixels);
                if (frame != NULL) {
                    CGAffineTransform t = self.appliesPreferredTrackTransform ? track.preferredTransform
                                                                               : CGAffineTransformIdentity;
                    image = finishImage(frame, t, self.maximumSize);
                    CGImageRelease(frame);
                    if (actualTime != NULL)
                        *actualTime = pts;
                }
                CFRelease(sample);
                break;
            }
            CFRelease(sample);
        }
        [reader cancelReading];
        if (image == NULL)
            error = reader.error ?: generatorError(AVErrorNoImageAtTime, requestedTime);
    }
done:
    if (image == NULL && outError != NULL)
        *outError = error;
    return image;
}

- (void)generateCGImagesAsynchronouslyForTimes:(NSArray<NSValue *> *)requestedTimes
                             completionHandler:(AVAssetImageGeneratorCompletionHandler)handler {
    NSArray *times = [requestedTimes copy];
    AVAssetImageGeneratorCompletionHandler done = [handler copy];
    NSUInteger generation;
    @synchronized(self) {
        generation = _generation;
    }
    dispatch_async(_queue, ^{
        for (NSValue *value in times) {
            CMTime requested = value.CMTimeValue;
            BOOL cancelled;
            @synchronized(self) {
                cancelled = self->_generation != generation;
            }
            if (cancelled) {
                done(requested, NULL, kCMTimeInvalid, AVAssetImageGeneratorCancelled, nil);
                continue;
            }
            @autoreleasepool {
                CMTime actual = kCMTimeInvalid;
                NSError *error = nil;
                CGImageRef image = [self copyCGImageAtTime:requested actualTime:&actual error:&error];
                done(requested, image, actual, image != NULL ? AVAssetImageGeneratorSucceeded : AVAssetImageGeneratorFailed,
                     image != NULL ? nil : error);
                CGImageRelease(image);
            }
        }
    });
}

- (void)generateCGImageAsynchronouslyForTime:(CMTime)requestedTime
                           completionHandler:(void (^)(CGImageRef, CMTime, NSError *))handler {
    void (^done)(CGImageRef, CMTime, NSError *) = [handler copy];
    [self generateCGImagesAsynchronouslyForTimes:@[ [NSValue valueWithCMTime:requestedTime] ]
                               completionHandler:^(CMTime requested, CGImageRef image, CMTime actual,
                                                   AVAssetImageGeneratorResult result, NSError *error) {
                                   (void)requested;
                                   if (result == AVAssetImageGeneratorCancelled && error == nil)
                                       error = [NSError errorWithDomain:NSCocoaErrorDomain
                                                                   code:NSUserCancelledError userInfo:nil];
                                   done(image, actual, error);
                               }];
}

- (void)cancelAllCGImageGeneration {
    @synchronized(self) {
        _generation++;
    }
}

@end
