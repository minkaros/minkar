/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The accessibility roles and subroles, as C strings for AXUIElement's clients. Each
 * value is the one AppKit's NSAccessibility constant of the same name has
 * (Frameworks/AppKit/NSAccessibility.m: kAXRoleAttribute is
 * NSAccessibilityRoleAttribute's "AXRole"), as their documentation pairs
 * them; only the most used ones are here.
 */

#ifndef _APPLICATIONSERVICES_AXROLECONSTANTS_H_
#define _APPLICATIONSERVICES_AXROLECONSTANTS_H_

#include <CoreFoundation/CoreFoundation.h>

#define kAXApplicationRole CFSTR("AXApplication")
#define kAXWindowRole CFSTR("AXWindow")
#define kAXButtonRole CFSTR("AXButton")
#define kAXCheckBoxRole CFSTR("AXCheckBox")
#define kAXRadioButtonRole CFSTR("AXRadioButton")
#define kAXPopUpButtonRole CFSTR("AXPopUpButton")
#define kAXTextFieldRole CFSTR("AXTextField")
#define kAXTextAreaRole CFSTR("AXTextArea")
#define kAXStaticTextRole CFSTR("AXStaticText")
#define kAXSliderRole CFSTR("AXSlider")
#define kAXImageRole CFSTR("AXImage")
#define kAXGroupRole CFSTR("AXGroup")
#define kAXMenuBarRole CFSTR("AXMenuBar")
#define kAXMenuRole CFSTR("AXMenu")
#define kAXMenuItemRole CFSTR("AXMenuItem")
#define kAXScrollAreaRole CFSTR("AXScrollArea")
#define kAXTableRole CFSTR("AXTable")
#define kAXRowRole CFSTR("AXRow")
#define kAXColumnRole CFSTR("AXColumn")
#define kAXOutlineRole CFSTR("AXOutline")
#define kAXUnknownRole CFSTR("AXUnknown")
#define kAXStandardWindowSubrole CFSTR("AXStandardWindow")
#define kAXDialogSubrole CFSTR("AXDialog")
#define kAXSecureTextFieldSubrole CFSTR("AXSecureTextField")

#endif
