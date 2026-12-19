/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Drawing an icon reference into a Core Graphics context (Icon Services).
 */

#ifndef _APPLICATIONSERVICES_ICONS_H_
#define _APPLICATIONSERVICES_ICONS_H_

#include <CoreServices/CoreServices.h>
#include <CoreGraphics/CoreGraphics.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef __MINKAR_RGBCOLOR__
#define __MINKAR_RGBCOLOR__
/* A colour of 16 bits per component (QuickDraw's); the same guard as
   Carbon's HITheme.h, which defines it too. */
typedef struct RGBColor {
    unsigned short red;
    unsigned short green;
    unsigned short blue;
} RGBColor;
#endif

typedef SInt16 IconAlignmentType;
typedef SInt16 IconTransformType;
typedef UInt32 PlotIconRefFlags;

/* Draws the icon into the rectangle, the largest square that fits,
   centred. The alignment, the transform, the label colour and the flags
   are taken but not applied yet. */
OSStatus PlotIconRefInContext(CGContextRef inContext, const CGRect *inRect, IconAlignmentType inAlign,
                              IconTransformType inTransform, const RGBColor *_Nullable inLabelColor,
                              PlotIconRefFlags inFlags, IconRef inIconRef);

#ifdef __cplusplus
}
#endif

#endif
