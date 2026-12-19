/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * PlotIconRefInContext: the icon reference's image is AppKit's
 * (-[NSImage initWithIconRef:], the icon of its type), reached through
 * the Objective-C runtime as AppKit loads after this framework, and drawn
 * at the size of the largest square that fits the rectangle, centred.
 * The alignment, transform and label colour are not applied: their
 * values have no source in the tree yet, so none is read (a noisy stub
 * when one is given other than 0).
 */

#include "Icons.h"
#include <CoreServices/MacErrors.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <minkar/stub.h>

extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *pool);

OSStatus PlotIconRefInContext(CGContextRef inContext, const CGRect *inRect, IconAlignmentType inAlign,
                              IconTransformType inTransform, const RGBColor *inLabelColor,
                              PlotIconRefFlags inFlags, IconRef inIconRef) {
    (void)inFlags;
    if (inContext == NULL || inRect == NULL || inIconRef == NULL)
        return paramErr;
    if (inAlign != 0 || inTransform != 0 || inLabelColor != NULL)
        MINKAR_STUB();      /* aligning, transforming or labelling an icon */
    Class cls = objc_getClass("NSImage");
    if (cls == Nil)
        return paramErr;
    void *pool = objc_autoreleasePoolPush();
    id image = ((id (*)(id, SEL))objc_msgSend)((id)cls, sel_registerName("alloc"));
    image = ((id (*)(id, SEL, IconRef))objc_msgSend)(image, sel_registerName("initWithIconRef:"), inIconRef);
    CGImageRef cg = NULL;
    if (image != nil) {
        cg = (CGImageRef)((id (*)(id, SEL, CGRect *, id, id))objc_msgSend)(image,
            sel_registerName("CGImageForProposedRect:context:hints:"), NULL, nil, nil);
        if (cg != NULL)
            CGImageRetain(cg);
        ((void (*)(id, SEL))objc_msgSend)(image, sel_registerName("release"));
    }
    objc_autoreleasePoolPop(pool);
    if (cg == NULL)
        return paramErr;
    CGRect r = CGRectStandardize(*inRect);
    CGFloat side = r.size.width < r.size.height ? r.size.width : r.size.height;
    CGRect square = CGRectMake(r.origin.x + (r.size.width - side) / 2, r.origin.y + (r.size.height - side) / 2,
                               side, side);
    CGContextDrawImage(inContext, square, cg);
    CGImageRelease(cg);
    return noErr;
}
