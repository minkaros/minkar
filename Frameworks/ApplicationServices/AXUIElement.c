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
#include <string.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-9 (20 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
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

AXError AXUIElementCopyAttributeNames(AXUIElementRef element, CFArrayRef *names) {
    if (names != NULL)
        *names = NULL;
    return names == NULL ? kAXErrorIllegalArgument : untrusted(element, CFSTR(""));
}

AXError AXUIElementCopyParameterizedAttributeNames(AXUIElementRef element, CFArrayRef *names) {
    if (names != NULL)
        *names = NULL;
    return names == NULL ? kAXErrorIllegalArgument : untrusted(element, CFSTR(""));
}

AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef parameterizedAttribute,
                                                   CFTypeRef parameter, CFTypeRef *result) {
    if (result != NULL)
        *result = NULL;
    if (result == NULL || parameter == NULL)
        return kAXErrorIllegalArgument;
    return untrusted(element, parameterizedAttribute);
}

AXError AXUIElementCopyActionNames(AXUIElementRef element, CFArrayRef *names) {
    if (names != NULL)
        *names = NULL;
    return names == NULL ? kAXErrorIllegalArgument : untrusted(element, CFSTR(""));
}

AXError AXUIElementSetAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef value) {
    if (value == NULL)
        return kAXErrorIllegalArgument;
    return untrusted(element, attribute);
}

/* ---- Observers ---- */

struct __AXObserver {
    CFRuntimeBase base;
    pid_t pid;
    AXObserverInfoCallback callback;
    CFRunLoopSourceRef source;
};

static CFTypeID observerTypeID;

static void observerFinalize(CFTypeRef cf) {
    struct __AXObserver *o = (struct __AXObserver *)cf;
    if (o->source != NULL) {
        CFRunLoopSourceInvalidate(o->source);
        CFRelease(o->source);
    }
}

static const CFRuntimeClass observerClass = {
    0, "AXObserver", NULL, NULL, observerFinalize, NULL, NULL, NULL, NULL,
};

CFTypeID AXObserverGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ observerTypeID = _CFRuntimeRegisterClass(&observerClass); });
    return observerTypeID;
}

/* The source is never signalled: no notification reaches the observer. */
static void observerPerform(void *info) {
    (void)info;
}

AXError AXObserverCreateWithInfoCallback(pid_t application, AXObserverInfoCallback callback, AXObserverRef *outObserver) {
    struct __AXObserver *o;
    CFRunLoopSourceContext context = { 0 };

    if (outObserver != NULL)
        *outObserver = NULL;
    if (outObserver == NULL || callback == NULL || application <= 0)
        return kAXErrorIllegalArgument;
    o = (struct __AXObserver *)_CFRuntimeCreateInstance(kCFAllocatorDefault, AXObserverGetTypeID(),
        sizeof(struct __AXObserver) - sizeof(CFRuntimeBase), NULL);
    if (o == NULL)
        return kAXErrorFailure;
    o->pid = application;
    o->callback = callback;
    context.info = o;
    context.perform = observerPerform;
    o->source = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context);
    *outObserver = o;
    return kAXErrorSuccess;
}

AXError AXObserverAddNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification, void *refcon) {
    (void)refcon;
    if (observer == NULL || CFGetTypeID(observer) != AXObserverGetTypeID())
        return kAXErrorInvalidUIElementObserver;
    return untrusted(element, notification);
}

CFRunLoopSourceRef AXObserverGetRunLoopSource(AXObserverRef observer) {
    if (observer == NULL || CFGetTypeID(observer) != AXObserverGetTypeID())
        return NULL;
    return ((struct __AXObserver *)observer)->source;
}

/* ---- Values ---- */

/* The sizes of the wrapped types, without CoreGraphics' headers: a CGPoint
   and a CGSize are two CGFloats (double on 64 bits), a CGRect four. */
static size_t valueSize(AXValueType type) {
    switch (type) {
    case kAXValueCGPointType: return 2 * sizeof(double);
    case kAXValueCGSizeType: return 2 * sizeof(double);
    case kAXValueCGRectType: return 4 * sizeof(double);
    case kAXValueCFRangeType: return sizeof(CFRange);
    case kAXValueAXErrorType: return sizeof(AXError);
    default: return 0;
    }
}

struct __AXValue {
    CFRuntimeBase base;
    AXValueType type;
    unsigned char bytes[4 * sizeof(double)];
};

static CFTypeID valueTypeID;

static Boolean valueEqual(CFTypeRef a, CFTypeRef b) {
    const struct __AXValue *x = a, *y = b;
    return x->type == y->type && memcmp(x->bytes, y->bytes, valueSize(x->type)) == 0;
}

static CFHashCode valueHash(CFTypeRef cf) {
    const struct __AXValue *v = cf;
    CFHashCode hash = v->type;
    for (size_t i = 0; i < valueSize(v->type); i++)
        hash = hash * 31 + v->bytes[i];
    return hash;
}

static const CFRuntimeClass valueClass = {
    0, "AXValue", NULL, NULL, NULL, valueEqual, valueHash, NULL, NULL,
};

CFTypeID AXValueGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ valueTypeID = _CFRuntimeRegisterClass(&valueClass); });
    return valueTypeID;
}

AXValueRef AXValueCreate(AXValueType theType, const void *valuePtr) {
    size_t size = valueSize(theType);
    struct __AXValue *v;

    if (size == 0 || valuePtr == NULL)
        return NULL;
    v = (struct __AXValue *)_CFRuntimeCreateInstance(kCFAllocatorDefault, AXValueGetTypeID(),
        sizeof(struct __AXValue) - sizeof(CFRuntimeBase), NULL);
    if (v != NULL) {
        v->type = theType;
        memcpy(v->bytes, valuePtr, size);
    }
    return v;
}

AXValueType AXValueGetType(AXValueRef value) {
    if (value == NULL || CFGetTypeID(value) != AXValueGetTypeID())
        return kAXValueIllegalType;
    return ((const struct __AXValue *)value)->type;
}

/* false when the value is not of theType. */
Boolean AXValueGetValue(AXValueRef value, AXValueType theType, void *valuePtr) {
    const struct __AXValue *v = (const struct __AXValue *)value;
    if (v == NULL || valuePtr == NULL || CFGetTypeID(value) != AXValueGetTypeID() || v->type != theType)
        return false;
    memcpy(valuePtr, v->bytes, valueSize(theType));
    return true;
}
