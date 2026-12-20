/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The values a JRSUI control is set to. The framework has no public
 * documentation of them; its one known client, OpenJDK's Aqua look and
 * feel (src/java.desktop/macosx: apple/laf/JRSUIConstants.java and
 * libosxui's JRSUIController.m), passes the numbers of its Java constants
 * straight to the setters below, so those numbers are the interface.
 * They are recalled from that code (GPL; cited for the fact of each value,
 * nothing copied), not checked against a copy of it, which the clean room
 * does not have: every value here carries the open mark of a value
 * without a source, below (Docs/Licensing.md). The constants' names are
 * Minkar's own. Group cr/cyberduck-skim-swift, 19 Dec 2026.
 */

#ifndef JAVARUNTIMESUPPORT_JRSUICONSTANTS_H
#define JAVARUNTIMESUPPORT_JRSUICONSTANTS_H

#include <CoreFoundation/CoreFoundation.h>

CF_EXTERN_C_BEGIN

/* MINKAR-INTERFACE-UNSOURCED: every value of this file (see above). */

typedef int32_t JRSUIWidget;
enum {
    kJRSUIWidgetBackground = 1,
    kJRSUIWidgetButtonBevel = 2,
    kJRSUIWidgetButtonBevelInset = 3,
    kJRSUIWidgetButtonBevelRound = 4,
    kJRSUIWidgetButtonCheckBox = 5,
    kJRSUIWidgetButtonComboBox = 6,
    kJRSUIWidgetButtonComboBoxInset = 7,
    kJRSUIWidgetButtonDisclosure = 8,
    kJRSUIWidgetButtonListHeader = 9,
    kJRSUIWidgetButtonLittleArrows = 10,
    kJRSUIWidgetButtonPopDown = 11,
    kJRSUIWidgetButtonPopDownInset = 12,
    kJRSUIWidgetButtonPopDownSquare = 13,
    kJRSUIWidgetButtonPopUp = 14,
    kJRSUIWidgetButtonPopUpInset = 15,
    kJRSUIWidgetButtonPopUpSquare = 16,
    kJRSUIWidgetButtonPush = 17,
    kJRSUIWidgetButtonPushScope = 18,
    kJRSUIWidgetButtonPushScope2 = 19,
    kJRSUIWidgetButtonPushTextured = 20,
    kJRSUIWidgetButtonPushInset = 21,
    kJRSUIWidgetButtonPushInset2 = 22,
    kJRSUIWidgetButtonRadio = 23,
    kJRSUIWidgetButtonRound = 24,
    kJRSUIWidgetButtonRoundHelp = 25,
    kJRSUIWidgetButtonRoundInset = 26,
    kJRSUIWidgetButtonRoundInset2 = 27,
    kJRSUIWidgetButtonSearchFieldCancel = 28,
    kJRSUIWidgetButtonSearchFieldFind = 29,
    kJRSUIWidgetButtonSegmented = 30,
    kJRSUIWidgetButtonSegmentedInset = 31,
    kJRSUIWidgetButtonSegmentedInset2 = 32,
    kJRSUIWidgetButtonSegmentedSCurve = 33,
    kJRSUIWidgetButtonSegmentedTextured = 34,
    kJRSUIWidgetButtonSegmentedToolbar = 35,
    kJRSUIWidgetDial = 36,
    kJRSUIWidgetDisclosureTriangle = 37,
    kJRSUIWidgetDividerGrabber = 38,
    kJRSUIWidgetDividerSeparatorBar = 39,
    kJRSUIWidgetDividerSplitter = 40,
    kJRSUIWidgetFocus = 41,
    kJRSUIWidgetFrameGroupBox = 42,
    kJRSUIWidgetFrameGroupBoxSecondary = 43,
    kJRSUIWidgetFrameListBox = 44,
    kJRSUIWidgetFramePlacard = 45,
    kJRSUIWidgetFrameTextField = 46,
    kJRSUIWidgetFrameTextFieldRound = 47,
    kJRSUIWidgetFrameWell = 48,
    kJRSUIWidgetGrowBox = 49,
    kJRSUIWidgetGrowBoxTextured = 50,
    kJRSUIWidgetGradient = 51,
    kJRSUIWidgetMenu = 52,
    kJRSUIWidgetMenuItem = 53,
    kJRSUIWidgetMenuBar = 54,
    kJRSUIWidgetMenuTitle = 55,
    kJRSUIWidgetProgressBar = 56,
    kJRSUIWidgetProgressIndeterminateBar = 57,
    kJRSUIWidgetProgressRelevance = 58,
    kJRSUIWidgetProgressSpinner = 59,
    kJRSUIWidgetScrollBar = 60,
    kJRSUIWidgetScrollColumnSizer = 61,
    kJRSUIWidgetSlider = 62,
    kJRSUIWidgetSliderThumb = 63,
    kJRSUIWidgetSynchronization = 64,
    kJRSUIWidgetTab = 65,
    kJRSUIWidgetTitleBarCloseBox = 66,
    kJRSUIWidgetTitleBarCollapseBox = 67,
    kJRSUIWidgetTitleBarZoomBox = 68,
    kJRSUIWidgetTitleBarToolbarButton = 69,
    kJRSUIWidgetToolbarItemWell = 70,
    kJRSUIWidgetWindowFrame = 71
};

typedef int32_t JRSUIState;
enum {
    kJRSUIStateActive = 1,
    kJRSUIStateInactive = 2,
    kJRSUIStateDisabled = 3,
    kJRSUIStatePressed = 4,
    kJRSUIStatePulsed = 5,
    kJRSUIStateRollover = 6,
    kJRSUIStateDrag = 7
};

typedef int32_t JRSUISize;
enum { kJRSUISizeMini = 1, kJRSUISizeSmall = 2, kJRSUISizeRegular = 3, kJRSUISizeLarge = 4 };

typedef int32_t JRSUIDirection;
enum {
    kJRSUIDirectionNone = 1, kJRSUIDirectionUp = 2, kJRSUIDirectionDown = 3, kJRSUIDirectionLeft = 4,
    kJRSUIDirectionRight = 5, kJRSUIDirectionNorth = 6, kJRSUIDirectionSouth = 7, kJRSUIDirectionEast = 8,
    kJRSUIDirectionWest = 9
};

typedef int32_t JRSUIOrientation;
enum { kJRSUIOrientationHorizontal = 1, kJRSUIOrientationVertical = 2 };

typedef int32_t JRSUIAlignmentHorizontal;
enum { kJRSUIAlignmentLeft = 1, kJRSUIAlignmentHorizontalCenter = 2, kJRSUIAlignmentRight = 3 };

typedef int32_t JRSUIAlignmentVertical;
enum { kJRSUIAlignmentTop = 1, kJRSUIAlignmentVerticalCenter = 2, kJRSUIAlignmentBottom = 3 };

typedef int32_t JRSUISegmentPosition;
enum { kJRSUISegmentFirst = 1, kJRSUISegmentMiddle = 2, kJRSUISegmentLast = 3, kJRSUISegmentOnly = 4 };

typedef int32_t JRSUIVariant;
enum {
    kJRSUIVariantMenuGlyph = 1, kJRSUIVariantMenuPopUp = 2, kJRSUIVariantMenuPullDown = 3,
    kJRSUIVariantMenuHierarchical = 4, kJRSUIVariantListBackgroundEven = 5, kJRSUIVariantListBackgroundOdd = 6,
    kJRSUIVariantSidebar = 7, kJRSUIVariantSidebarSelection = 8, kJRSUIVariantSidebarFocusedSelection = 9
};

typedef int32_t JRSUIWindowType;
enum { kJRSUIWindowDocument = 1, kJRSUIWindowUtility = 2, kJRSUIWindowTitlelessUtility = 3 };

/* A scroll bar's parts (JRSUIControlSetScrollBarPart and
   JRSUIControlGetScrollBarPartBounds). */
typedef int32_t JRSUIScrollBarPart;
enum {
    kJRSUIScrollBarPartNone = 0, kJRSUIScrollBarPartThumb = 1, kJRSUIScrollBarPartArrowMin = 2,
    kJRSUIScrollBarPartArrowMax = 3, kJRSUIScrollBarPartArrowMaxInside = 4,
    kJRSUIScrollBarPartArrowMinInside = 5, kJRSUIScrollBarPartTrackMin = 6, kJRSUIScrollBarPartTrackMax = 7
};

/* What JRSUIControlGetHitPart returns. */
enum {
    kJRSUIHitUnknown = -1, kJRSUIHitNone = 0, kJRSUIHit = 1,
    kJRSUIHitScrollBarThumb = 2, kJRSUIHitScrollBarTrackMin = 3, kJRSUIHitScrollBarTrackMax = 4,
    kJRSUIHitScrollBarArrowMin = 5, kJRSUIHitScrollBarArrowMax = 6, kJRSUIHitScrollBarArrowMaxInside = 7,
    kJRSUIHitScrollBarArrowMinInside = 8
};

/* The keys of JRSUIGetKey: the numbers of OpenJDK's Key constants. */
typedef int32_t JRSUIKeyNumber;
enum {
    kJRSUIKeyValue = 20,
    kJRSUIKeyAnimationFrame = 23,
    kJRSUIKeyThumbProportion = 24,
    kJRSUIKeyThumbStart = 25,
    kJRSUIKeyWindowTitleBarHeight = 28
};

CF_EXTERN_C_END

#endif
