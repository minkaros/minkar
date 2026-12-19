/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CAEDRMetadata (VSCodium imports it, 19 Dec 2026): see the header.
 */

#import <QuartzCore/CAEDRMetadata.h>

typedef enum { kindHDR10Info, kindHDR10Luminance, kindHLG } Kind;

@implementation CAEDRMetadata {
    Kind _kind;
    NSData *_displayData;
    NSData *_contentData;
    float _minNits, _maxNits, _scale;
}

- (instancetype)_initWithKind:(Kind)kind {
    if ((self = [super init]) != nil)
        _kind = kind;
    return self;
}

- (void)dealloc {
    [_displayData release];
    [_contentData release];
    [super dealloc];
}

+ (CAEDRMetadata *)HDR10MetadataWithDisplayInfo:(NSData *)displayData
                                     contentInfo:(NSData *)contentData
                              opticalOutputScale:(float)scale {
    CAEDRMetadata *m = [[[self alloc] _initWithKind:kindHDR10Info] autorelease];
    m->_displayData = [displayData copy];
    m->_contentData = [contentData copy];
    m->_scale = scale;
    return m;
}

+ (CAEDRMetadata *)HDR10MetadataWithMinLuminance:(float)minNits
                                    maxLuminance:(float)maxNits
                              opticalOutputScale:(float)scale {
    CAEDRMetadata *m = [[[self alloc] _initWithKind:kindHDR10Luminance] autorelease];
    m->_minNits = minNits;
    m->_maxNits = maxNits;
    m->_scale = scale;
    return m;
}

+ (CAEDRMetadata *)HLGMetadata {
    return [[[self alloc] _initWithKind:kindHLG] autorelease];
}

+ (CAEDRMetadata *)HLGMetadataWithAmbientViewingEnvironment:(NSData *)data {
    CAEDRMetadata *m = [[[self alloc] _initWithKind:kindHLG] autorelease];
    m->_contentData = [data copy];
    return m;
}

+ (BOOL)isAvailable {
    return NO;
}

- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInt:_kind forKey:@"kind"];
    [coder encodeObject:_displayData forKey:@"display"];
    [coder encodeObject:_contentData forKey:@"content"];
    [coder encodeFloat:_minNits forKey:@"min"];
    [coder encodeFloat:_maxNits forKey:@"max"];
    [coder encodeFloat:_scale forKey:@"scale"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init]) != nil) {
        _kind = (Kind)[coder decodeIntForKey:@"kind"];
        _displayData = [[coder decodeObjectOfClass:[NSData class] forKey:@"display"] retain];
        _contentData = [[coder decodeObjectOfClass:[NSData class] forKey:@"content"] retain];
        _minNits = [coder decodeFloatForKey:@"min"];
        _maxNits = [coder decodeFloatForKey:@"max"];
        _scale = [coder decodeFloatForKey:@"scale"];
    }
    return self;
}

@end
