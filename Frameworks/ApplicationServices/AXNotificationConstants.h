/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The notifications an observer registers for (AXObserverAddNotification).
 * Each is the same string as AppKit's NSAccessibility notification of the
 * same meaning (Frameworks/AppKit/NSAccessibility.m), which an app posts
 * with NSAccessibilityPostNotification; only those AppKit posts by itself
 * or that the designated apps post are here.
 */

#ifndef _APPLICATIONSERVICES_AXNOTIFICATIONCONSTANTS_H_
#define _APPLICATIONSERVICES_AXNOTIFICATIONCONSTANTS_H_

#define kAXMainWindowChangedNotification CFSTR("AXMainWindowChanged")
#define kAXFocusedWindowChangedNotification CFSTR("AXFocusedWindowChanged")
#define kAXFocusedUIElementChangedNotification CFSTR("AXFocusedUIElementChanged")

#define kAXApplicationActivatedNotification CFSTR("AXApplicationActivated")
#define kAXApplicationDeactivatedNotification CFSTR("AXApplicationDeactivated")
#define kAXApplicationHiddenNotification CFSTR("AXApplicationHidden")
#define kAXApplicationShownNotification CFSTR("AXApplicationShown")

#define kAXWindowCreatedNotification CFSTR("AXWindowCreated")
#define kAXWindowMovedNotification CFSTR("AXWindowMoved")
#define kAXWindowResizedNotification CFSTR("AXWindowResized")
#define kAXWindowMiniaturizedNotification CFSTR("AXWindowMiniaturized")
#define kAXWindowDeminiaturizedNotification CFSTR("AXWindowDeminiaturized")

#define kAXUIElementDestroyedNotification CFSTR("AXUIElementDestroyed")
#define kAXValueChangedNotification CFSTR("AXValueChanged")
#define kAXTitleChangedNotification CFSTR("AXTitleChanged")
#define kAXSelectedTextChangedNotification CFSTR("AXSelectedTextChanged")
#define kAXSelectedRowsChangedNotification CFSTR("AXSelectedRowsChanged")
#define kAXSelectedColumnsChangedNotification CFSTR("AXSelectedColumnsChanged")
#define kAXSelectedChildrenChangedNotification CFSTR("AXSelectedChildrenChanged")
#define kAXRowCountChangedNotification CFSTR("AXRowCountChanged")
#define kAXLayoutChangedNotification CFSTR("AXLayoutChanged")
#define kAXAnnouncementRequestedNotification CFSTR("AXAnnouncementRequested")

/* MINKAR-INTERFACE-UNSOURCED: the strings of kAXMenuOpenedNotification and
   kAXMenuClosedNotification. The documentation gives their names and what
   they mean (a menu opened, closed), not their strings, and nothing in the
   tree uses them (group cr/accessibility, 24 Dec 2026). Each holds its own
   name (decided 16 Dec 2026); AppKit posts them when a menu opens and
   closes. */
#define kAXMenuOpenedNotification CFSTR("kAXMenuOpenedNotification")
#define kAXMenuClosedNotification CFSTR("kAXMenuClosedNotification")

/* The keys of a notification's information: the same strings as AppKit's
   NSAccessibilityAnnouncementKey, NSAccessibilityPriorityKey and
   NSAccessibilityUIElementsKey. */
#define kAXAnnouncementKey CFSTR("AXAnnouncementKey")
#define kAXPriorityKey CFSTR("AXPriorityKey")
#define kAXUIElementsKey CFSTR("AXUIElementsKey")

#endif
