/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Screenshots (VSCodium imports SCScreenshotManager, 19 Dec 2026): the
 * filter's content imaged as a stream's frame is, cut to the
 * configuration's source rectangle and drawn at its width and height
 * when they are set. The handler is called on a global queue. A sample
 * buffer of one image is not made yet: that call is a noisy stub and its
 * handler gets SCStreamErrorFailedToStart.
 */

#import <ScreenCaptureKit/SCScreenshotManager.h>
#import <Foundation/NSRaise.h>
#import "SCInternal.h"

static CGImageRef copyScreenshot(SCContentFilter *filter, SCStreamConfiguration *config, NSError **error) {
    CGSize size = CGSizeZero;
    BOOL exists = NO;
    CGImageRef content = [filter _copyContentImageWithSize:&size exists:&exists];

    if (!exists || content == NULL || size.width < 1 || size.height < 1) {
        if (content != NULL)
            CGImageRelease(content);
        *error = SCMakeError(SCStreamErrorNoCaptureSource, @"There is no content to capture.");
        return NULL;
    }
    CGRect source = config.sourceRect;
    if (!CGRectIsEmpty(source) && !CGRectIsNull(source)) {
        CGFloat scale = (CGFloat)CGImageGetWidth(content) / size.width;
        CGRect r = CGRectIntersection(source, CGRectMake(0, 0, size.width, size.height));
        CGImageRef part = CGRectIsEmpty(r) ? NULL : CGImageCreateWithImageInRect(content,
            CGRectIntegral(CGRectMake(r.origin.x * scale, r.origin.y * scale, r.size.width * scale, r.size.height * scale)));
        if (part != NULL) {
            CGImageRelease(content);
            content = part;
        }
    }
    size_t width = config.width, height = config.height;
    if (width == 0 || height == 0 || (width == CGImageGetWidth(content) && height == CGImageGetHeight(content)))
        return content;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, space,
                                                 kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    CGImageRef image = NULL;
    if (context != NULL) {
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), content);
        image = CGBitmapContextCreateImage(context);
        CGContextRelease(context);
    }
    CGImageRelease(content);
    if (image == NULL)
        *error = SCMakeError(SCStreamErrorFailedToStart, @"The screenshot could not be drawn.");
    return image;
}

@implementation SCScreenshotManager

+ (void)captureImageWithFilter:(SCContentFilter *)contentFilter
                 configuration:(SCStreamConfiguration *)config
             completionHandler:(void (^)(CGImageRef, NSError *))completionHandler {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        CGImageRef image = copyScreenshot(contentFilter, config, &error);
        if (completionHandler != nil)
            completionHandler(image, error);
        if (image != NULL)
            CGImageRelease(image);
    });
}

+ (void)captureSampleBufferWithFilter:(SCContentFilter *)contentFilter
                        configuration:(SCStreamConfiguration *)config
                    completionHandler:(void (^)(CMSampleBufferRef, NSError *))completionHandler {
    NSUnimplementedMethod();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (completionHandler != nil)
            completionHandler(NULL, SCMakeError(SCStreamErrorFailedToStart, @"A sample buffer screenshot is not made yet."));
    });
}

@end
