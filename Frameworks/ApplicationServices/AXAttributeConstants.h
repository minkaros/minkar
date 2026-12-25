/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The accessibility attributes, as C strings for AXUIElement's clients. Each
 * value is the one AppKit's NSAccessibility constant of the same name has
 * (Frameworks/AppKit/NSAccessibility.m: kAXRoleAttribute is
 * NSAccessibilityRoleAttribute's "AXRole"), as their documentation pairs
 * them; only the most used ones are here.
 */

#ifndef _APPLICATIONSERVICES_AXATTRIBUTECONSTANTS_H_
#define _APPLICATIONSERVICES_AXATTRIBUTECONSTANTS_H_

#include <CoreFoundation/CoreFoundation.h>

#define kAXRoleAttribute CFSTR("AXRole")
#define kAXSubroleAttribute CFSTR("AXSubrole")
#define kAXRoleDescriptionAttribute CFSTR("AXRoleDescription")
#define kAXTitleAttribute CFSTR("AXTitle")
#define kAXDescriptionAttribute CFSTR("AXDescription")
#define kAXHelpAttribute CFSTR("AXHelp")
#define kAXValueAttribute CFSTR("AXValue")
#define kAXMinValueAttribute CFSTR("AXMinValue")
#define kAXMaxValueAttribute CFSTR("AXMaxValue")
#define kAXValueDescriptionAttribute CFSTR("AXValueDescription")
#define kAXParentAttribute CFSTR("AXParent")
#define kAXChildrenAttribute CFSTR("AXChildren")
#define kAXVisibleChildrenAttribute CFSTR("AXVisibleChildren")
#define kAXSelectedChildrenAttribute CFSTR("AXSelectedChildren")
#define kAXWindowAttribute CFSTR("AXWindow")
#define kAXTopLevelUIElementAttribute CFSTR("AXTopLevelUIElement")
#define kAXEnabledAttribute CFSTR("AXEnabled")
#define kAXFocusedAttribute CFSTR("AXFocused")
#define kAXPositionAttribute CFSTR("AXPosition")
#define kAXSizeAttribute CFSTR("AXSize")
#define kAXIdentifierAttribute CFSTR("AXIdentifier")
#define kAXTitleUIElementAttribute CFSTR("AXTitleUIElement")
#define kAXMainAttribute CFSTR("AXMain")
#define kAXMinimizedAttribute CFSTR("AXMinimized")
#define kAXWindowsAttribute CFSTR("AXWindows")
#define kAXMainWindowAttribute CFSTR("AXMainWindow")
#define kAXFocusedWindowAttribute CFSTR("AXFocusedWindow")
#define kAXFocusedUIElementAttribute CFSTR("AXFocusedUIElement")
#define kAXFrontmostAttribute CFSTR("AXFrontmost")
#define kAXHiddenAttribute CFSTR("AXHidden")
#define kAXMenuBarAttribute CFSTR("AXMenuBar")
#define kAXNumberOfCharactersAttribute CFSTR("AXNumberOfCharacters")
#define kAXSelectedTextAttribute CFSTR("AXSelectedText")
#define kAXSelectedTextRangeAttribute CFSTR("AXSelectedTextRange")
#define kAXVisibleCharacterRangeAttribute CFSTR("AXVisibleCharacterRange")
#define kAXRowsAttribute CFSTR("AXRows")
#define kAXColumnsAttribute CFSTR("AXColumns")
#define kAXSelectedRowsAttribute CFSTR("AXSelectedRows")
#define kAXSelectedColumnsAttribute CFSTR("AXSelectedColumns")
#define kAXStringForRangeParameterizedAttribute CFSTR("AXStringForRange")
#define kAXAttributedStringForRangeParameterizedAttribute CFSTR("AXAttributedStringForRange")
#define kAXBoundsForRangeParameterizedAttribute CFSTR("AXBoundsForRange")
#define kAXRangeForPositionParameterizedAttribute CFSTR("AXRangeForPosition")

#endif
