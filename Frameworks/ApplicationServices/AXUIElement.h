/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The accessibility client API: reading and acting on the accessibility
 * elements of apps, and observing their notifications. An AppKit app
 * answers about its elements on its main thread; the system service
 * accessibilityd decides, by the caller's code signature, whether it may
 * ask (Docs/Atlas.md, "Accessibility between processes"). A process that
 * the user has not trusted gets kAXErrorAPIDisabled for every other app's
 * element, as the API documents for an untrusted process; a process may
 * always ask about its own.
 */

#ifndef _APPLICATIONSERVICES_AXUIELEMENT_H_
#define _APPLICATIONSERVICES_AXUIELEMENT_H_

#include <CoreFoundation/CoreFoundation.h>
#include <sys/types.h>
#include "AXActionConstants.h"
#include "AXAttributeConstants.h"
#include "AXNotificationConstants.h"
#include "AXRoleConstants.h"

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

typedef int32_t AXError;
/* The values of the AXError reference documentation, written from the
   session's knowledge of that page, without network access to fetch it; to
   be checked by the audit. */
enum {
    kAXErrorSuccess = 0,
    kAXErrorFailure = -25200,
    kAXErrorIllegalArgument = -25201,
    kAXErrorInvalidUIElementObserver = -25203,
    kAXErrorCannotComplete = -25204,
    kAXErrorAPIDisabled = -25211
};
/* MINKAR-INTERFACE-UNSOURCED: the values of the other AXError codes. The
   AXError reference gives each name with its number; the clean room, which
   has no network, wrote them from memory of that page, in its order, and
   did not check them against it (group cr/accessibility, 24 Dec 2026). */
enum {
    kAXErrorInvalidUIElement = -25202,
    kAXErrorAttributeUnsupported = -25205,
    kAXErrorActionUnsupported = -25206,
    kAXErrorNotificationUnsupported = -25207,
    kAXErrorNotImplemented = -25208,
    kAXErrorNotificationAlreadyRegistered = -25209,
    kAXErrorNotificationNotRegistered = -25210,
    kAXErrorNoValue = -25212,
    kAXErrorParameterizedAttributeUnsupported = -25213,
    kAXErrorNotEnoughPrecision = -25214
};

/* The kinds of AXValue, from the AXValueType reference documentation,
   with the same caveat as the first errors above. */
enum {
    kAXValueIllegalType = 0,
    kAXValueCGPointType = 1,
    kAXValueCGSizeType = 2,
    kAXValueCGRectType = 3,
    kAXValueCFRangeType = 4,
    kAXValueAXErrorType = 5
};

typedef const struct CF_BRIDGED_TYPE(id) __AXUIElement *AXUIElementRef;
typedef const struct CF_BRIDGED_TYPE(id) __AXValue *AXValueRef;
typedef uint32_t AXValueType;

/* The key of AXIsProcessTrustedWithOptions' options: a CFBoolean, true to
   ask the user to trust the process. */
extern const CFStringRef kAXTrustedCheckOptionPrompt;

/* Whether the user has trusted this process (by its code signature) to read
   and act on other apps. */
Boolean AXIsProcessTrusted(void);
Boolean AXIsProcessTrustedWithOptions(CFDictionaryRef _Nullable options);

CFTypeID AXUIElementGetTypeID(void);
/* The element of the app with this pid, and the system-wide one (the
   focused app, its focused element, the element at a point on screen). */
AXUIElementRef AXUIElementCreateApplication(pid_t pid);
AXUIElementRef AXUIElementCreateSystemWide(void);
AXError AXUIElementGetPid(AXUIElementRef element, pid_t *pid);

AXError AXUIElementCopyAttributeNames(AXUIElementRef element, CFArrayRef _Nullable * _Nonnull names);
AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute,
                                      CFTypeRef _Nullable * _Nonnull value);
AXError AXUIElementGetAttributeValueCount(AXUIElementRef element, CFStringRef attribute, CFIndex *count);
AXError AXUIElementCopyAttributeValues(AXUIElementRef element, CFStringRef attribute, CFIndex index,
                                       CFIndex maxValues, CFArrayRef _Nullable * _Nonnull values);
AXError AXUIElementIsAttributeSettable(AXUIElementRef element, CFStringRef attribute, Boolean *settable);
AXError AXUIElementSetAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef value);

AXError AXUIElementCopyParameterizedAttributeNames(AXUIElementRef element, CFArrayRef _Nullable * _Nonnull names);
AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef parameterizedAttribute,
                                                   CFTypeRef parameter, CFTypeRef _Nullable * _Nonnull result);

AXError AXUIElementCopyActionNames(AXUIElementRef element, CFArrayRef _Nullable * _Nonnull names);
AXError AXUIElementCopyActionDescription(AXUIElementRef element, CFStringRef action,
                                         CFStringRef _Nullable * _Nonnull description);
AXError AXUIElementPerformAction(AXUIElementRef element, CFStringRef action);

/* The element at a point, in global coordinates whose origin is the top
   left of the main screen: within the app, or, from the system-wide
   element, in whichever app's window is there. */
AXError AXUIElementCopyElementAtPosition(AXUIElementRef application, float x, float y,
                                         AXUIElementRef _Nullable * _Nonnull element);

/* How long a call waits for the app (0: back to the global value, which the
   system-wide element sets). */
AXError AXUIElementSetMessagingTimeout(AXUIElementRef element, float timeoutInSeconds);

/* Observers: notifications from one app's elements, delivered through a
   run loop source. Registering on the application element receives that
   notification from every element of the app. */
typedef struct CF_BRIDGED_TYPE(id) __AXObserver *AXObserverRef;
typedef void (*AXObserverCallback)(AXObserverRef observer, AXUIElementRef element, CFStringRef notification,
                                   void * _Nullable refcon);
typedef void (*AXObserverInfoCallback)(AXObserverRef observer, AXUIElementRef element, CFStringRef notification,
                                       CFDictionaryRef info, void * _Nullable refcon);
CFTypeID AXObserverGetTypeID(void);
AXError AXObserverCreate(pid_t application, AXObserverCallback callback, AXObserverRef _Nullable * _Nonnull outObserver);
AXError AXObserverCreateWithInfoCallback(pid_t application, AXObserverInfoCallback callback,
                                         AXObserverRef _Nullable * _Nonnull outObserver);
AXError AXObserverAddNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification,
                                  void * _Nullable refcon);
AXError AXObserverRemoveNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification);
CFRunLoopSourceRef AXObserverGetRunLoopSource(AXObserverRef observer);

/* Values that wrap a CGPoint, CGSize, CGRect, CFRange or AXError. */
CFTypeID AXValueGetTypeID(void);
AXValueRef _Nullable AXValueCreate(AXValueType theType, const void *valuePtr);
AXValueType AXValueGetType(AXValueRef value);
Boolean AXValueGetValue(AXValueRef value, AXValueType theType, void *valuePtr);

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
