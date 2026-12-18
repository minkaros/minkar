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
    kAXErrorAPIDisabled = -25211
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

/* No AXValue is ever handed out (every call above fails), so there is
   nothing to read: false. */
Boolean AXValueGetValue(AXValueRef value, AXValueType theType, void *valuePtr);

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
