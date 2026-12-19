/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/NSObject.h>
#import <AppKit/AppKitExport.h>

@class NSColor;

NS_ASSUME_NONNULL_BEGIN

/* Lets the user pick a colour from anywhere on the screens. */
@interface NSColorSampler : NSObject
- (void)showSamplerWithSelectionHandler:(void (^)(NSColor *_Nullable selectedColor))selectionHandler;
@end

NS_ASSUME_NONNULL_END
