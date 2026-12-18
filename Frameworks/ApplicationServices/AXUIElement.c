/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See AXUIElement.h. The error values are those of the AXError reference
 * documentation; what an untrusted process gets, from the documentation
 * of AXIsProcessTrustedWithOptions and of each AXUIElement function.
 */

#include "AXUIElement.h"
#include <CoreFoundation/CFRuntime.h>
#include <dispatch/dispatch.h>
#include <minkar/stub.h>

/* MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026). */
const CFStringRef kAXTrustedCheckOptionPrompt = CFSTR("kAXTrustedCheckOptionPrompt");

/* Not trusted; asking the user is not possible yet (it says so once). */
Boolean AXIsProcessTrustedWithOptions(CFDictionaryRef options) {
    CFTypeRef prompt = options != NULL ? CFDictionaryGetValue(options, kAXTrustedCheckOptionPrompt) : NULL;
    if (prompt != NULL && CFGetTypeID(prompt) == CFBooleanGetTypeID() && CFBooleanGetValue(prompt))
        MINKAR_STUB();
    return false;
}

struct __AXUIElement {
    CFRuntimeBase base;
    pid_t pid;
};

static CFTypeID elementTypeID;

static Boolean elementEqual(CFTypeRef a, CFTypeRef b) {
    return ((const struct __AXUIElement *)a)->pid == ((const struct __AXUIElement *)b)->pid;
}

static CFHashCode elementHash(CFTypeRef cf) {
    return (CFHashCode)((const struct __AXUIElement *)cf)->pid;
}

static const CFRuntimeClass elementClass = {
    0, "AXUIElement", NULL, NULL, NULL, elementEqual, elementHash, NULL, NULL,
};

CFTypeID AXUIElementGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ elementTypeID = _CFRuntimeRegisterClass(&elementClass); });
    return elementTypeID;
}

AXUIElementRef AXUIElementCreateApplication(pid_t pid) {
    struct __AXUIElement *element = (struct __AXUIElement *)_CFRuntimeCreateInstance(kCFAllocatorDefault,
        AXUIElementGetTypeID(), sizeof(struct __AXUIElement) - sizeof(CFRuntimeBase), NULL);
    if (element != NULL)
        element->pid = pid;
    return element;
}

static AXError untrusted(AXUIElementRef element, CFStringRef name) {
    if (element == NULL || name == NULL || CFGetTypeID(element) != AXUIElementGetTypeID())
        return kAXErrorIllegalArgument;
    return kAXErrorAPIDisabled;
}

AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef *value) {
    if (value != NULL)
        *value = NULL;
    return value == NULL ? kAXErrorIllegalArgument : untrusted(element, attribute);
}

AXError AXUIElementCopyAttributeValues(AXUIElementRef element, CFStringRef attribute, CFIndex index,
                                       CFIndex maxValues, CFArrayRef *values) {
    if (values != NULL)
        *values = NULL;
    if (values == NULL || index < 0 || maxValues < 0)
        return kAXErrorIllegalArgument;
    return untrusted(element, attribute);
}

AXError AXUIElementGetAttributeValueCount(AXUIElementRef element, CFStringRef attribute, CFIndex *count) {
    if (count != NULL)
        *count = 0;
    return count == NULL ? kAXErrorIllegalArgument : untrusted(element, attribute);
}

AXError AXUIElementPerformAction(AXUIElementRef element, CFStringRef action) {
    return untrusted(element, action);
}

Boolean AXValueGetValue(AXValueRef value, AXValueType theType, void *valuePtr) {
    (void)value;
    (void)theType;
    (void)valuePtr;
    return false;
}
