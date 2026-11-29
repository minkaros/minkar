/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * WebP images (still, or an animation's first frame) through libwebp,
 * the system's copy that WebKit uses, loaded on first use.
 */

#import <Onyx2D/O2ImageSource.h>

@interface O2ImageSource_WebP : O2ImageSource {
    NSData *_webp;
}

- (unsigned)count;
- (O2Image *)createImageAtIndex:(unsigned)index options:(NSDictionary *)options;

@end
