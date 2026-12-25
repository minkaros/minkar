/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The accessibility actions, as C strings for AXUIElement's clients. Each
 * value is the one AppKit's NSAccessibility constant of the same name has
 * (Frameworks/AppKit/NSAccessibility.m: kAXRoleAttribute is
 * NSAccessibilityRoleAttribute's "AXRole"), as their documentation pairs
 * them; only the most used ones are here.
 */

#ifndef _APPLICATIONSERVICES_AXACTIONCONSTANTS_H_
#define _APPLICATIONSERVICES_AXACTIONCONSTANTS_H_

#include <CoreFoundation/CoreFoundation.h>

#define kAXPressAction CFSTR("AXPress")
#define kAXIncrementAction CFSTR("AXIncrement")
#define kAXDecrementAction CFSTR("AXDecrement")
#define kAXConfirmAction CFSTR("AXConfirm")
#define kAXCancelAction CFSTR("AXCancel")
#define kAXShowMenuAction CFSTR("AXShowMenu")
#define kAXRaiseAction CFSTR("AXRaise")
#define kAXPickAction CFSTR("AXPick")

#endif
