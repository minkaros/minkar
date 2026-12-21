/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CISampler (CISampler.h). The affine matrix is applied to the image
 * itself (its definition is the transformed image), so that the sampler
 * space a kernel reads in is the working space.
 */

#import <CoreImage/CISampler.h>
#import <CoreImage/CIImage.h>
#import <Foundation/Foundation.h>
#include <stdarg.h>
#include <minkar/stub.h>
#import "CISamplerPrivate.h"

/* MINKAR-INTERFACE-UNSOURCED: the strings of the sampler's options and
   their values; the reference names them without their values. Each holds
   its own name (Docs/Licensing.md). */
NSString *const kCISamplerAffineMatrix = @"kCISamplerAffineMatrix";
NSString *const kCISamplerWrapMode = @"kCISamplerWrapMode";
NSString *const kCISamplerFilterMode = @"kCISamplerFilterMode";
NSString *const kCISamplerWrapBlack = @"kCISamplerWrapBlack";
NSString *const kCISamplerWrapClamp = @"kCISamplerWrapClamp";
NSString *const kCISamplerFilterNearest = @"kCISamplerFilterNearest";
NSString *const kCISamplerFilterLinear = @"kCISamplerFilterLinear";
NSString *const kCISamplerColorSpace = @"kCISamplerColorSpace";

static NSDictionary *optionsOf(id key0, va_list ap) {
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    for (id key = key0; key != nil; key = va_arg(ap, id)) {
        id value = va_arg(ap, id);
        if (value == nil)
            break;
        options[key] = value;
    }
    return options;
}

/* The matrix option: [a b c d tx ty] or an NSAffineTransform. */
static BOOL matrixOf(id value, CGAffineTransform *out) {
    if ([value isKindOfClass:[NSAffineTransform class]]) {
        NSAffineTransformStruct t = [(NSAffineTransform *)value transformStruct];
        *out = CGAffineTransformMake(t.m11, t.m12, t.m21, t.m22, t.tX, t.tY);
        return YES;
    }
    if ([value isKindOfClass:[NSArray class]] && [(NSArray *)value count] == 6) {
        CGFloat m[6];
        for (int i = 0; i < 6; i++) {
            id number = ((NSArray *)value)[i];
            if (![number respondsToSelector:@selector(doubleValue)])
                return NO;
            m[i] = [number doubleValue];
        }
        *out = CGAffineTransformMake(m[0], m[1], m[2], m[3], m[4], m[5]);
        return YES;
    }
    return NO;
}

@implementation CISampler {
    CIImage *_definition;
    BOOL _clampToEdge;
    BOOL _nearest;
}

+ (instancetype)samplerWithImage:(CIImage *)im {
    return [[self alloc] initWithImage:im options:nil];
}

+ (instancetype)samplerWithImage:(CIImage *)im keysAndValues:(id)key0, ... {
    va_list ap;
    va_start(ap, key0);
    NSDictionary *options = optionsOf(key0, ap);
    va_end(ap);
    return [[self alloc] initWithImage:im options:options];
}

+ (instancetype)samplerWithImage:(CIImage *)im options:(NSDictionary *)dict {
    return [[self alloc] initWithImage:im options:dict];
}

- (instancetype)initWithImage:(CIImage *)im {
    return [self initWithImage:im options:nil];
}

- (instancetype)initWithImage:(CIImage *)im keysAndValues:(id)key0, ... {
    va_list ap;
    va_start(ap, key0);
    NSDictionary *options = optionsOf(key0, ap);
    va_end(ap);
    return [self initWithImage:im options:options];
}

- (instancetype)initWithImage:(CIImage *)im options:(NSDictionary *)dict {
    if (im == nil)
        return nil;
    if ((self = [super init]) == nil)
        return nil;
    _definition = im;
    id matrix = dict[kCISamplerAffineMatrix];
    if (matrix != nil) {
        CGAffineTransform t;
        if (matrixOf(matrix, &t))
            _definition = [im imageByApplyingTransform:t];
        else
            NSLog(@"-[CISampler initWithImage:options:]: kCISamplerAffineMatrix is not [a b c d tx ty]; not applied");
    }
    _clampToEdge = [dict[kCISamplerWrapMode] isEqual:kCISamplerWrapClamp];
    _nearest = [dict[kCISamplerFilterMode] isEqual:kCISamplerFilterNearest];
    if (dict[kCISamplerColorSpace] != nil)
        MINKAR_STUB();  /* samplers read in sRGB, whatever colour space is asked */
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;        /* immutable */
}

- (CIImage *)definition {
    return _definition;
}

- (CGRect)extent {
    return [_definition extent];
}

- (BOOL)_clampsToEdge {
    return _clampToEdge;
}

- (BOOL)_samplesNearest {
    return _nearest;
}

@end
