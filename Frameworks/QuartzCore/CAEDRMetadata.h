/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

/* How extended dynamic range content is to be tone mapped: HDR10 (with
   its mastering display and content light level data, or a luminance
   range) or HLG. Minkar shows every screen in standard range, so no
   metadata is applied: isAvailable is NO. The values are kept. */
@interface CAEDRMetadata : NSObject <NSCopying, NSSecureCoding>
+ (CAEDRMetadata *)HDR10MetadataWithDisplayInfo:(NSData *)displayData
                                     contentInfo:(NSData *)contentData
                              opticalOutputScale:(float)scale;
+ (CAEDRMetadata *)HDR10MetadataWithMinLuminance:(float)minNits
                                    maxLuminance:(float)maxNits
                              opticalOutputScale:(float)scale;
@property (class, readonly, retain) CAEDRMetadata *HLGMetadata;
+ (CAEDRMetadata *)HLGMetadataWithAmbientViewingEnvironment:(NSData *)data;
@property (class, readonly, getter=isAvailable) BOOL available;
- (instancetype)init NS_UNAVAILABLE;
@end
