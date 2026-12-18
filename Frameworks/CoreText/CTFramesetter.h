/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CTFramesetter and CTFrame: an attributed string laid out in lines inside
 * a path, as CoreText documents them. The path's bounding box is the
 * frame; lines are broken by the typesetter and stacked from its top.
 */

#ifndef __CTFRAMESETTER__
#define __CTFRAMESETTER__

#include <CoreText/CoreTextExport.h>
#include <CoreText/CTTypesetter.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef const struct __CTFramesetter *CTFramesetterRef;
typedef const struct __CTFrame *CTFrameRef;

CORETEXT_EXPORT CFTypeID CTFramesetterGetTypeID(void);
CORETEXT_EXPORT CFTypeID CTFrameGetTypeID(void);

CORETEXT_EXPORT CTFramesetterRef CTFramesetterCreateWithAttributedString(CFAttributedStringRef attrString);
/* A frame of the string's range (all of the rest when its length is 0)
   in path; frameAttributes are taken without effect. */
CORETEXT_EXPORT CTFrameRef CTFramesetterCreateFrame(CTFramesetterRef framesetter, CFRange stringRange, CGPathRef path,
    CFDictionaryRef frameAttributes);
/* The size the range needs within constraints (CGFLOAT_MAX for no limit),
   and in fitRange the part of it that fits. */
CORETEXT_EXPORT CGSize CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterRef framesetter, CFRange stringRange,
    CFDictionaryRef frameAttributes, CGSize constraints, CFRange *fitRange);
/* Draws the frame's lines at their origins, in the context's user space. */
CORETEXT_EXPORT void CTFrameDraw(CTFrameRef frame, CGContextRef context);

#ifdef __cplusplus
}
#endif

#endif
