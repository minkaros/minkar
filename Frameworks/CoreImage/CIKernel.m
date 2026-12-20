/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CIKernel (CIKernel.h) and -[CIFilter apply:...]. A kernel applied to
 * its arguments is an image recipe (CIImagePrivate.h); when a context asks
 * for its pixels, each sampler's image is drawn over its region of
 * interest into linear, premultiplied floats, and the kernel is run for
 * each destination pixel (CIKernelLanguage.c). Group
 * cr/cyberduck-skim-swift, 19 Dec 2026.
 */

#import <CoreImage/CIKernel.h>
#import <CoreImage/CISampler.h>
#import <CoreImage/CIImage.h>
#import <CoreImage/CIFilter.h>
#import <CoreImage/CIColor.h>
#import <CoreImage/CIVector.h>
#import <CoreImage/CIContext.h>
#import <Foundation/Foundation.h>
#import "CIImagePrivate.h"
#import "CISamplerPrivate.h"
#include "CIKernelLanguage.h"
#include <math.h>
#include <stdarg.h>
#include <stdlib.h>
#include <minkar/stub.h>

/* Core Image works in linear light, as CIContext.m. */
static double linearFromSRGB(double v) {
    return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4);
}

static double sRGBFromLinear(double v) {
    if (v <= 0)
        return 0;
    if (v >= 1)
        return 1;
    return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055;
}

@interface CIKernel ()
- (SEL)_roiSelector;
- (CIKLProgram *)_program;
- (int)_index;
- (CIImage *)_imageWithArguments:(NSArray *)args extent:(CGRect)extent roi:(CIKernelROICallback)roi
                          caller:(const char *)caller;
@end

@implementation CIKernel {
    CIKLProgram *_program;
    int _index;
    NSString *_name;
    SEL _roiSelector;
}

- (instancetype)_initWithProgram:(CIKLProgram *)program index:(int)index {
    if ((self = [super init]) == nil)
        return nil;
    CIKLRetain(program);
    _program = program;
    _index = index;
    _name = [NSString stringWithUTF8String:CIKLKernelName(program, index)];
    return self;
}

- (void)dealloc {
    CIKLRelease(_program);
}

+ (NSArray<CIKernel *> *)kernelsWithString:(NSString *)string {
    char error[256];
    const char *source = [string UTF8String];
    CIKLProgram *program = source != NULL ? CIKLCompile(source, error, sizeof(error)) : NULL;

    if (program == NULL) {
        NSLog(@"+[CIKernel kernelsWithString:]: not a kernel Minkar can run: %s", source != NULL ? error : "no source");
        return nil;
    }
    NSMutableArray *kernels = [NSMutableArray array];
    for (int i = 0; i < CIKLKernelCount(program); i++) {
        CIKernel *kernel = [[self alloc] _initWithProgram:program index:i];
        if (kernel != nil)
            [kernels addObject:kernel];
    }
    CIKLRelease(program);
    return kernels;
}

+ (instancetype)kernelWithString:(NSString *)string {
    return [[self kernelsWithString:string] firstObject];
}

- (NSString *)name {
    return _name;
}

- (void)setROISelector:(SEL)method {
    _roiSelector = method;
}

- (SEL)_roiSelector {
    return _roiSelector;
}

/* An argument converted to what the parameter of the width takes: a
   CISampler for a sampler, else the argument; nil when it does not fit. */
static id argumentFor(id argument, int width) {
    if (width == 0) {
        if ([argument isKindOfClass:[CISampler class]])
            return argument;
        if ([argument isKindOfClass:[CIImage class]])
            return [CISampler samplerWithImage:argument];
        return nil;
    }
    if ([argument isKindOfClass:[NSNumber class]])
        return width == 1 ? argument : nil;
    if ([argument isKindOfClass:[CIVector class]])
        return (int)[(CIVector *)argument count] == width ? argument : nil;
    if ([argument isKindOfClass:[CIColor class]])
        return width == 4 ? argument : nil;
    return nil;
}

- (CIImage *)_imageWithArguments:(NSArray *)args extent:(CGRect)extent roi:(CIKernelROICallback)roi
                          caller:(const char *)caller {
    int count = CIKLKernelParameterCount(_program, _index);
    NSMutableArray *converted = [NSMutableArray arrayWithCapacity:count];

    if ((int)[args count] != count) {
        NSLog(@"%s: kernel %@ takes %d arguments, not %lu", caller, _name, count, (unsigned long)[args count]);
        return nil;
    }
    for (int i = 0; i < count; i++) {
        int width = CIKLKernelParameterWidth(_program, _index, i);
        id argument = argumentFor(args[i], width);
        if (argument == nil) {
            NSLog(@"%s: argument %d of kernel %@ is a %@, which its parameter (%s) does not take", caller, i, _name,
                  NSStringFromClass([args[i] class]), width == 0 ? "a sampler" : width == 1 ? "a float" : "a vector");
            return nil;
        }
        [converted addObject:argument];
    }
    return CIImageWithKernel(self, converted, extent, roi);
}

- (CIImage *)applyWithExtent:(CGRect)extent roiCallback:(CIKernelROICallback)callback arguments:(NSArray *)args {
    return [self _imageWithArguments:args ?: @[] extent:extent roi:callback
                              caller:"-[CIKernel applyWithExtent:roiCallback:arguments:]"];
}

- (CIKLProgram *)_program {
    return _program;
}

- (int)_index {
    return _index;
}

@end

/* ---- Drawing ---- */

/* The image's pixels over the rectangle (whole pixels) as linear,
   premultiplied floats, the top row first; NULL when there are none. */
static float *linearPixels(CIContext *context, CIImage *image, CGRect rect, int *width, int *height) {
    CGContextRef bitmap = [context _createBitmap:image rect:rect];
    float toLinear[256];

    *width = *height = 0;
    if (bitmap == NULL)
        return NULL;
    size_t w = CGBitmapContextGetWidth(bitmap), h = CGBitmapContextGetHeight(bitmap);
    size_t row = CGBitmapContextGetBytesPerRow(bitmap);
    const uint8_t *data = CGBitmapContextGetData(bitmap);
    float *pixels = data != NULL ? malloc(w * h * 4 * sizeof(float)) : NULL;
    if (pixels == NULL) {
        CGContextRelease(bitmap);
        return NULL;
    }
    for (int v = 0; v < 256; v++)
        toLinear[v] = (float)linearFromSRGB(v / 255.0);
    for (size_t j = 0; j < h; j++)
        for (size_t i = 0; i < w; i++) {
            const uint8_t *p = data + j * row + i * 4;
            float *out = pixels + (j * w + i) * 4;
            double alpha = p[3] / 255.0;
            for (int c = 0; c < 3; c++) {
                if (p[3] == 255)
                    out[c] = toLinear[p[c]];
                else
                    out[c] = p[3] == 0 ? 0 : (float)(linearFromSRGB(fmin((double)p[c] / p[3], 1)) * alpha);
            }
            out[3] = (float)alpha;
        }
    CGContextRelease(bitmap);
    *width = (int)w;
    *height = (int)h;
    return pixels;
}

void CIKernelDrawRecipe(CIContext *context, _CIImageRecipe *recipe, CGContextRef bitmap, CGRect rect) {
    CIKernel *kernel = recipe->_kernel;
    NSArray *args = recipe->_arguments;
    CIKernelROICallback roi = recipe->_roiCallback;
    CIKLProgram *program = [kernel _program];
    int count = (int)[args count], samplerCount = 0;
    CIKLValue *values = calloc(count ? count : 1, sizeof(CIKLValue));
    CIKLSampler *samplers = calloc(count ? count : 1, sizeof(CIKLSampler));
    uint8_t *out = CGBitmapContextGetData(bitmap);
    size_t width = CGBitmapContextGetWidth(bitmap), height = CGBitmapContextGetHeight(bitmap);
    size_t row = CGBitmapContextGetBytesPerRow(bitmap);

    if (values == NULL || samplers == NULL || out == NULL || program == NULL) {
        free(values);
        free(samplers);
        return;
    }
    for (int i = 0; i < count; i++) {
        id argument = args[i];
        CIKLValue *v = &values[i];
        if ([argument isKindOfClass:[CISampler class]]) {
            CISampler *sampler = argument;
            CIKLSampler *s = &samplers[samplerCount];
            CGRect extent = [sampler extent];
            CGRect region = roi != nil ? roi(samplerCount, rect) : rect;
            if (!CGRectIsInfinite(extent))
                region = CGRectIsInfinite(region) ? extent : CGRectIntersection(region, extent);
            else if (CGRectIsInfinite(region))
                region = rect;
            if (!CGRectIsNull(region) && !CGRectIsEmpty(region)) {
                region = CGRectIntegral(region);
                s->pixels = linearPixels(context, [sampler definition], region, &s->width, &s->height);
            }
            s->originX = region.origin.x;
            s->originY = region.origin.y;
            if (CGRectIsInfinite(extent)) {
                s->extent[0] = s->extent[1] = -1.0e9;
                s->extent[2] = s->extent[3] = 2.0e9;
            } else {
                s->extent[0] = extent.origin.x;
                s->extent[1] = extent.origin.y;
                s->extent[2] = extent.size.width;
                s->extent[3] = extent.size.height;
            }
            s->clampToEdge = [sampler _clampsToEdge];
            s->nearest = [sampler _samplesNearest];
            v->n = 0;
            v->sampler = samplerCount++;
        } else if ([argument isKindOfClass:[NSNumber class]]) {
            v->n = 1;
            v->v[0] = [argument floatValue];
        } else if ([argument isKindOfClass:[CIVector class]]) {
            v->n = (int)[(CIVector *)argument count];
            for (int c = 0; c < v->n && c < 4; c++)
                v->v[c] = (float)[(CIVector *)argument valueAtIndex:c];
        } else if ([argument isKindOfClass:[CIColor class]]) {
            /* A colour is given to the kernel in the working space:
               linear, premultiplied. */
            CIColor *colour = argument;
            double alpha = [colour alpha];
            v->n = 4;
            v->v[0] = (float)(linearFromSRGB([colour red]) * alpha);
            v->v[1] = (float)(linearFromSRGB([colour green]) * alpha);
            v->v[2] = (float)(linearFromSRGB([colour blue]) * alpha);
            v->v[3] = (float)alpha;
        }
    }
    int failed = 0;
    for (size_t j = 0; j < height && !failed; j++) {
        double y = rect.origin.y + (double)(height - 1 - j) + 0.5;
        for (size_t i = 0; i < width; i++) {
            float colour[4];
            if (CIKLRun(program, [kernel _index], values, samplers, samplerCount, rect.origin.x + i + 0.5, y, colour) != 0) {
                NSLog(@"CIKernel %@: stopped at (%g, %g): a loop that does not end, or calls too deep; the rest is left clear",
                      [kernel name], rect.origin.x + i + 0.5, y);
                failed = 1;
                break;
            }
            uint8_t *p = out + j * row + i * 4;
            double alpha = fmin(fmax(colour[3], 0), 1);
            for (int c = 0; c < 3; c++) {
                double straight = alpha > 0 ? fmin(fmax(colour[c] / alpha, 0), 1) : 0;
                p[c] = (uint8_t)lround(sRGBFromLinear(straight) * alpha * 255);
            }
            p[3] = (uint8_t)lround(alpha * 255);
        }
    }
    for (int i = 0; i < samplerCount; i++)
        free((void *)samplers[i].pixels);
    free(samplers);
    free(values);
}

/* ---- -[CIFilter apply:...] ---- */

static CGRect rectOf(id value, BOOL *found) {
    *found = NO;
    if ([value isKindOfClass:[NSArray class]] && [(NSArray *)value count] == 4) {
        NSArray *a = value;
        *found = YES;
        return CGRectMake([a[0] doubleValue], [a[1] doubleValue], [a[2] doubleValue], [a[3] doubleValue]);
    }
    if ([value isKindOfClass:[CIVector class]] && [(CIVector *)value count] == 4) {
        CIVector *v = value;
        *found = YES;
        return CGRectMake([v X], [v Y], [v Z], [v W]);
    }
    return CGRectNull;
}

@implementation CIFilter (CIKernelApply)

/* The result's extent: the extent option, else the definition option's
   extent, else (Minkar's choice) the union of the images', infinite when
   the kernel reads none. */
- (CIImage *)apply:(CIKernel *)k arguments:(NSArray *)args options:(NSDictionary *)dict {
    BOOL found;
    CGRect extent = rectOf(dict[kCIApplyOptionExtent], &found);
    id definition = dict[kCIApplyOptionDefinition];
    id userInfo = dict[kCIApplyOptionUserInfo];

    if (k == nil)
        return nil;
    if (!found && ([definition isKindOfClass:[CIImage class]] || [definition isKindOfClass:[CISampler class]])) {
        extent = [definition extent];
        found = YES;
    }
    if (!found) {
        extent = CGRectNull;
        for (id argument in args)
            if ([argument isKindOfClass:[CIImage class]] || [argument isKindOfClass:[CISampler class]])
                extent = CGRectIsNull(extent) ? [argument extent] : CGRectUnion(extent, [argument extent]);
        if (CGRectIsNull(extent))
            extent = CGRectInfinite;
    }
    if (dict[kCIApplyOptionColorSpace] != nil)
        MINKAR_STUB();  /* the kernel's output is in the working space, whatever colour space is asked */
    CIKernelROICallback roi = nil;
    SEL selector = [k _roiSelector];
    if (selector != NULL) {
        if (![self respondsToSelector:selector]) {
            NSLog(@"-[CIFilter apply:]: %@ does not respond to the kernel's ROI method %@", [self class],
                  NSStringFromSelector(selector));
            return nil;
        }
        CGRect (*method)(id, SEL, int, CGRect, id) = (CGRect (*)(id, SEL, int, CGRect, id))[self methodForSelector:selector];
        CIFilter *filter = self;
        roi = ^CGRect(int index, CGRect destRect) {
            return method(filter, selector, index, destRect, userInfo);
        };
    }
    return [k _imageWithArguments:args ?: @[] extent:extent roi:roi caller:"-[CIFilter apply:]"];
}

/* The arguments, up to nil; when one is an option's name (no kernel
   parameter takes a string), it and what follows are the options, keys
   and values, up to nil. */
- (CIImage *)apply:(CIKernel *)k, ... {
    NSMutableArray *args = [NSMutableArray array];
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    va_list ap;
    id value;

    va_start(ap, k);
    while ((value = va_arg(ap, id)) != nil) {
        if ([value isKindOfClass:[NSString class]]) {
            for (id key = value; key != nil; key = va_arg(ap, id)) {
                id option = va_arg(ap, id);
                if (option == nil)
                    break;
                options[key] = option;
            }
            break;
        }
        [args addObject:value];
    }
    va_end(ap);
    return [self apply:k arguments:args options:options];
}

@end
