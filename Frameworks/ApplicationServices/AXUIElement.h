/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The accessibility client API. Minkar has no accessibility server yet:
 * no process is a trusted client, so the calls that read or act on
 * another app's elements return kAXErrorAPIDisabled, as the API
 * documents for an untrusted process.
 */

#ifndef _APPLICATIONSERVICES_AXUIELEMENT_H_
#define _APPLICATIONSERVICES_AXUIELEMENT_H_

#include <CoreFoundation/CoreFoundation.h>
#include <sys/types.h>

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

/* The kinds of AXValue, from the AXValueType reference documentation,
   with the same caveat as the errors above. */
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

Boolean AXIsProcessTrustedWithOptions(CFDictionaryRef _Nullable options);

CFTypeID AXUIElementGetTypeID(void);
AXUIElementRef AXUIElementCreateApplication(pid_t pid);
AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute,
                                      CFTypeRef _Nullable * _Nonnull value);
AXError AXUIElementCopyAttributeValues(AXUIElementRef element, CFStringRef attribute, CFIndex index,
                                       CFIndex maxValues, CFArrayRef _Nullable * _Nonnull values);
AXError AXUIElementGetAttributeValueCount(AXUIElementRef element, CFStringRef attribute, CFIndex *count);
AXError AXUIElementPerformAction(AXUIElementRef element, CFStringRef action);

AXError AXUIElementCopyAttributeNames(AXUIElementRef element, CFArrayRef _Nullable * _Nonnull names);
AXError AXUIElementCopyParameterizedAttributeNames(AXUIElementRef element, CFArrayRef _Nullable * _Nonnull names);
AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef parameterizedAttribute,
                                                   CFTypeRef parameter, CFTypeRef _Nullable * _Nonnull result);
AXError AXUIElementCopyActionNames(AXUIElementRef element, CFArrayRef _Nullable * _Nonnull names);
AXError AXUIElementSetAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef value);

/* Observers: one can be made and scheduled, but no notification can be
   registered on another app's element without the server
   (kAXErrorAPIDisabled), so its callback is never called. */
typedef struct CF_BRIDGED_TYPE(id) __AXObserver *AXObserverRef;
typedef void (*AXObserverInfoCallback)(AXObserverRef observer, AXUIElementRef element, CFStringRef notification,
                                       CFDictionaryRef info, void * _Nullable refcon);
CFTypeID AXObserverGetTypeID(void);
AXError AXObserverCreateWithInfoCallback(pid_t application, AXObserverInfoCallback callback,
                                         AXObserverRef _Nullable * _Nonnull outObserver);
AXError AXObserverAddNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification,
                                  void * _Nullable refcon);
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
