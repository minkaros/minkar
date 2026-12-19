/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CIDetector (VSCodium imports it, 19 Dec 2026): see the header.
 */

#import <CoreImage/CIDetector.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED: the strings of these five; no allowed input
   gives them, so each is its own name. */
NSString *const CIDetectorTypeFace = @"CIDetectorTypeFace";
NSString *const CIDetectorTypeText = @"CIDetectorTypeText";
NSString *const CIDetectorAccuracy = @"CIDetectorAccuracy";
NSString *const CIDetectorAccuracyLow = @"CIDetectorAccuracyLow";
NSString *const CIDetectorAccuracyHigh = @"CIDetectorAccuracyHigh";

@implementation CIFeature
- (NSString *)type {
    return @"";
}
- (CGRect)bounds {
    return CGRectZero;
}
@end

/* No feature is ever made (nothing is detected), so the features' types
   are not given strings of their own. */
@implementation CIFaceFeature
@end

@implementation CITextFeature
- (CGPoint)topLeft {
    return CGPointZero;
}
- (CGPoint)topRight {
    return CGPointZero;
}
- (CGPoint)bottomLeft {
    return CGPointZero;
}
- (CGPoint)bottomRight {
    return CGPointZero;
}
- (NSArray *)subFeatures {
    return nil;
}
@end

@implementation CIDetector {
    NSString *_type;
    NSDictionary *_options;
}

+ (CIDetector *)detectorOfType:(NSString *)type context:(CIContext *)context options:(NSDictionary *)options {
    if (![type isEqualToString:CIDetectorTypeFace] && ![type isEqualToString:CIDetectorTypeText])
        return nil;
    CIDetector *detector = [[self alloc] init];
    detector->_type = [type copy];
    detector->_options = [options copy];
    return detector;
}

- (NSArray *)featuresInImage:(CIImage *)image {
    return [self featuresInImage:image options:nil];
}

- (NSArray *)featuresInImage:(CIImage *)image options:(NSDictionary *)options {
    NSUnimplementedMethod();
    return @[];
}

@end
