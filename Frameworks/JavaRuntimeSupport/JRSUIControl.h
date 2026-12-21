/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JRSUI: native controls a Java look and feel draws. Each signature is
 * the one OpenJDK's libosxui (src/java.desktop/macosx/native/libosxui/
 * JRSUIController.m, GPL) calls it with: cited for the fact of the
 * signature, recalled from that code, nothing copied (see
 * JRSUIConstants.h and _PROVENANCE). A control draws in Atlas's control
 * style, the one AppKit's controls draw with (NSGraphicsStyle), into the
 * context it is given. Group cr/cyberduck-skim-swift, 19 Dec 2026.
 */

#ifndef JAVARUNTIMESUPPORT_JRSUICONTROL_H
#define JAVARUNTIMESUPPORT_JRSUICONTROL_H

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <JavaRuntimeSupport/JRSUIConstants.h>

CF_EXTERN_C_BEGIN

typedef const struct __JRSUIControl *JRSUIControlRef;
typedef const struct __JRSUIRenderer *JRSUIRendererRef;

/* A renderer: what controls are drawn with (one serves them all). */
JRSUIRendererRef JRSUIRendererCreate(void);

/* A control (a CF object), drawn in a flipped context (the origin at the
   top left) when flipped is true. */
JRSUIControlRef JRSUIControlCreate(Boolean flipped);
void JRSUIControlRelease(JRSUIControlRef control);

void JRSUIControlSetWidget(JRSUIControlRef control, JRSUIWidget widget);
void JRSUIControlSetState(JRSUIControlRef control, JRSUIState state);
void JRSUIControlSetSize(JRSUIControlRef control, JRSUISize size);
void JRSUIControlSetDirection(JRSUIControlRef control, JRSUIDirection direction);
void JRSUIControlSetOrientation(JRSUIControlRef control, JRSUIOrientation orientation);
void JRSUIControlSetAlignmentHorizontal(JRSUIControlRef control, JRSUIAlignmentHorizontal alignment);
void JRSUIControlSetAlignmentVertical(JRSUIControlRef control, JRSUIAlignmentVertical alignment);
void JRSUIControlSetSegmentPosition(JRSUIControlRef control, JRSUISegmentPosition position);
void JRSUIControlSetVariant(JRSUIControlRef control, JRSUIVariant variant);
void JRSUIControlSetWindowType(JRSUIControlRef control, JRSUIWindowType type);
void JRSUIControlSetScrollBarPart(JRSUIControlRef control, JRSUIScrollBarPart part);
void JRSUIControlSetShowArrows(JRSUIControlRef control, Boolean showArrows);
void JRSUIControlSetAnimating(JRSUIControlRef control, Boolean animating);

/* The key of a value (JRSUIKeyNumber): the same object for the same
   number, for as long as the process runs. */
CFTypeRef JRSUIGetKey(JRSUIKeyNumber key);
/* Sets (a CFNumber) or, with NULL, removes the value of a key. */
void JRSUIControlSetValueByKey(JRSUIControlRef control, CFTypeRef key, CFTypeRef value);

/* Draws the control in bounds. */
void JRSUIControlDraw(JRSUIRendererRef renderer, JRSUIControlRef control, CGContextRef context, CGRect bounds);

/* The part of the control drawn in bounds at point (JRSUIConstants.h's
   kJRSUIHit... values). */
CFIndex JRSUIControlGetHitPart(JRSUIRendererRef renderer, JRSUIControlRef control, CGRect bounds, CGPoint point);

/* Whether a click in a scroll bar's track scrolls to the spot clicked
   (the user's AppleScrollerPagingBehavior, as AppKit's scrollers) rather
   than by a page. */
Boolean JRSUIControlShouldScrollToClick(void);

/* Where a part of the scroll bar drawn in frame is. */
CGRect JRSUIControlGetScrollBarPartBounds(JRSUIControlRef control, CGRect frame, JRSUIScrollBarPart part);

/* How far the value moves when the thumb of the scroll bar drawn in frame
   is dragged offset points, for a visible amount of an extent. */
double JRSUIControlGetScrollBarOffsetFor(JRSUIControlRef control, CGRect frame, int offset, int visibleAmount, int extent);

CF_EXTERN_C_END

#endif
