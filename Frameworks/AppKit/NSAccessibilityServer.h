/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AppKit's accessibility server (Docs/Atlas.md, "Accessibility between
 * processes"): it answers other processes' AXUIElement requests about this
 * app's elements on the main thread, and sends the notifications the app
 * posts to the observers registered for them. Internal to AppKit: nothing
 * here is exported.
 */

#import <Foundation/NSObject.h>
#include <stdatomic.h>

@class NSString, NSDictionary, NSCell, NSWindow, NSArray;

#define NSACCESSIBILITY_HIDDEN __attribute__((visibility("hidden")))

/* How many observer registrations the app holds: 0 means that posting a
   notification has nothing to do. */
NSACCESSIBILITY_HIDDEN extern _Atomic int NSAccessibilityServerRegistrations;

static inline BOOL NSAccessibilityServerListening(void) {
    return atomic_load_explicit(&NSAccessibilityServerRegistrations, memory_order_relaxed) != 0;
}

/* Called once from -[NSApplication finishLaunching], on the main thread. */
NSACCESSIBILITY_HIDDEN void NSAccessibilityServerStart(void);

/* The notification to whoever registered for it on that element or on the
   application. */
NSACCESSIBILITY_HIDDEN void NSAccessibilityServerPost(id element, NSString *notification, NSDictionary *userInfo);

/* A cell's value changed (its setters call this): AXValueChanged when it is
   a control's own cell. */
NSACCESSIBILITY_HIDDEN void NSAccessibilityServerCellValueChanged(NSCell *cell);

/* The window's first responder changed. */
NSACCESSIBILITY_HIDDEN void NSAccessibilityServerFocusChanged(NSWindow *window);

/* From NSAccessibility.m: whether an element is ignored, its first parent
   that is not, its children with the ignored ones replaced by theirs, the
   app's focused element, and whether it holds a password. */
NSACCESSIBILITY_HIDDEN BOOL NSAccessibilityMinkarIsIgnored(id element);
NSACCESSIBILITY_HIDDEN id NSAccessibilityMinkarUnignoredParent(id element);
NSACCESSIBILITY_HIDDEN NSArray *NSAccessibilityMinkarUnignoredChildren(id element);
NSACCESSIBILITY_HIDDEN id NSAccessibilityMinkarFocusedElement(void);
NSACCESSIBILITY_HIDDEN BOOL NSAccessibilityMinkarIsSecure(id element);
