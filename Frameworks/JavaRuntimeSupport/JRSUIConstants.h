/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The values a JRSUI control is set to. The framework has no public
 * documentation of them; its one known client, OpenJDK's Aqua look and
 * feel, gives them: apple/laf/JRSUIConstants.java holds its Java
 * constants, and libosxui's JRSUIConstantSync.m refuses to start unless
 * they equal the framework's own (its CONSISTENCY_CHECKs of the widgets,
 * states, sizes, directions, orientations, alignments, segment positions,
 * variants, window types, scroll bar parts and five keys), so those
 * numbers are the interface. Checked on 20 Dec 2026 against OpenJDK tag
 * jdk-25+36: src/java.desktop/macosx/classes/apple/laf/JRSUIConstants.java
 * (SHA-256 3c9bf3e9a1dfbb878cd6d96503a3c5c9b63f683d43bb0c90d7864fc4bc6be961)
 * and src/java.desktop/macosx/native/libosxui/JRSUIConstantSync.m (SHA-256
 * 043ca1632314aa8d3257e460175f8106c2a7bf1bc418f554619fad3874a9422c), both
 * GPL-2.0 with the Classpath exception, cited for the fact of each value,
 * nothing copied. The hit codes are that file's Hit and ScrollBarHit,
 * which it does not check against the framework. The constants' names are
 * Minkar's own. Group cr/cyberduck-skim-swift, 19 Dec 2026.
 */

#ifndef JAVARUNTIMESUPPORT_JRSUICONSTANTS_H
#define JAVARUNTIMESUPPORT_JRSUICONSTANTS_H

#include <CoreFoundation/CoreFoundation.h>

CF_EXTERN_C_BEGIN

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
    kJRSUIScrollBarPartNone = 1, kJRSUIScrollBarPartThumb = 2, kJRSUIScrollBarPartArrowMin = 3,
    kJRSUIScrollBarPartArrowMax = 4, kJRSUIScrollBarPartArrowMaxInside = 5,
    kJRSUIScrollBarPartArrowMinInside = 6, kJRSUIScrollBarPartTrackMin = 7, kJRSUIScrollBarPartTrackMax = 8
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
