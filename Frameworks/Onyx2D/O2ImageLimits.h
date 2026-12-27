/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

/* What the image readers allow themselves to make from a file's numbers.
   Private to Onyx2D: not installed. */

#ifndef O2IMAGELIMITS_H
#define O2IMAGELIMITS_H

#include <limits.h>
#include <stddef.h>
#include <stdint.h>

/* Minkar's own limit: the most pixels one decoded image may have. The
   readers give 32-bit RGBA, and the code that walks those bytes (theirs and
   O2Image's) counts them in int, so width * height * 4 stays under INT_MAX:
   about 536 million pixels, 2 GiB. The TIFF reader had it first. */
#define O2ImageMaxPixels ((uint64_t)INT_MAX / 4)

/* YES when an image of width x height pixels may be decoded: neither is
   zero or negative and the pixels are within O2ImageMaxPixels. Computed in
   64 bits, so nothing wraps. */
static inline int O2ImageSizeIsDecodable(int64_t width, int64_t height) {
    if (width <= 0 || height <= 0)
        return 0;
    if ((uint64_t)width > O2ImageMaxPixels || (uint64_t)height > O2ImageMaxPixels)
        return 0;
    return (uint64_t)width * (uint64_t)height <= O2ImageMaxPixels;
}

#endif
