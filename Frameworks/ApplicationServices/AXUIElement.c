/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See AXUIElement.h. The error values are those of the AXError reference
 * documentation; what each function returns, from the documentation of
 * AXUIElement, AXObserver and AXIsProcessTrustedWithOptions. How a request
 * travels is in AXWire.h: every request about another app's element goes
 * to accessibilityd, which checks this process's code signature and
 * session and forwards it to the app, whose main thread answers here
 * directly. A request about this process's own element, made on its main
 * thread, is answered without messages.
 */

#include "AXUIElement.h"
#include <dispatch/dispatch.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "AXWire.h"
#include "Processes.h"
#include <CoreFoundation/CFRuntime.h>
#include <CoreGraphics/CoreGraphics.h>
#include <dispatch/dispatch.h>
#include <mach/mach.h>
#include <minkar/stub.h>
#include <pthread.h>
#include <servers/bootstrap.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-9 (20 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
const CFStringRef kAXTrustedCheckOptionPrompt = CFSTR("kAXTrustedCheckOptionPrompt");

/* How long a call waits for an app unless told otherwise: Minkar's choice
   (the documentation of AXUIElementSetMessagingTimeout does not give it). */
#define DEFAULT_TIMEOUT 6.0f

static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;
static mach_port_t gService = MACH_PORT_NULL;
static float gTimeout = DEFAULT_TIMEOUT;
static axw_server_fn gLocalServer;

void minkar_ax_set_local_server(axw_server_fn server) {
    gLocalServer = server;
}

/* ---- Elements ---- */

struct __AXUIElement {
    CFRuntimeBase base;
    pid_t pid;
    uint64_t token;
    Boolean systemWide;
    float timeout;      /* 0: the global one */
};

static CFTypeID elementTypeID;

static Boolean elementEqual(CFTypeRef a, CFTypeRef b) {
    const struct __AXUIElement *x = a, *y = b;
    return x->pid == y->pid && x->token == y->token && x->systemWide == y->systemWide;
}

static CFHashCode elementHash(CFTypeRef cf) {
    const struct __AXUIElement *e = cf;
    return (CFHashCode)e->pid * 31 + (CFHashCode)e->token;
}

static CFStringRef elementDescription(CFTypeRef cf) {
    const struct __AXUIElement *e = cf;
    if (e->systemWide)
        return CFStringCreateWithFormat(NULL, NULL, CFSTR("<AXUIElement %p> {system wide}"), cf);
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("<AXUIElement %p> {pid=%d token=%llu}"), cf, (int)e->pid,
                                    (unsigned long long)e->token);
}

static const CFRuntimeClass elementClass = {
    0, "AXUIElement", NULL, NULL, NULL, elementEqual, elementHash, NULL, elementDescription,
};

CFTypeID AXUIElementGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ elementTypeID = _CFRuntimeRegisterClass(&elementClass); });
    return elementTypeID;
}

static AXUIElementRef createElement(pid_t pid, uint64_t token, Boolean systemWide) {
    struct __AXUIElement *element = (struct __AXUIElement *)_CFRuntimeCreateInstance(kCFAllocatorDefault,
        AXUIElementGetTypeID(), sizeof(struct __AXUIElement) - sizeof(CFRuntimeBase), NULL);
    if (element != NULL) {
        element->pid = pid;
        element->token = token;
        element->systemWide = systemWide;
        element->timeout = 0;
    }
    return element;
}

AXUIElementRef AXUIElementCreateApplication(pid_t pid) {
    return createElement(pid, AXW_APPLICATION_TOKEN, false);
}

AXUIElementRef AXUIElementCreateSystemWide(void) {
    return createElement(0, 0, true);
}

static const struct __AXUIElement *asElement(AXUIElementRef element) {
    if (element == NULL || CFGetTypeID(element) != AXUIElementGetTypeID())
        return NULL;
    return (const struct __AXUIElement *)element;
}

/* The system-wide element belongs to no process. */
AXError AXUIElementGetPid(AXUIElementRef element, pid_t *pid) {
    const struct __AXUIElement *e = asElement(element);
    if (pid != NULL)
        *pid = 0;
    if (e == NULL || pid == NULL || e->systemWide)
        return kAXErrorIllegalArgument;
    *pid = e->pid;
    return kAXErrorSuccess;
}

AXError AXUIElementSetMessagingTimeout(AXUIElementRef element, float timeoutInSeconds) {
    struct __AXUIElement *e = (struct __AXUIElement *)asElement(element);
    if (e == NULL || !(timeoutInSeconds >= 0))
        return kAXErrorIllegalArgument;
    if (e->systemWide) {
        pthread_mutex_lock(&gLock);
        gTimeout = timeoutInSeconds > 0 ? timeoutInSeconds : DEFAULT_TIMEOUT;
        pthread_mutex_unlock(&gLock);
    } else
        e->timeout = timeoutInSeconds;
    return kAXErrorSuccess;
}

static float timeoutOf(const struct __AXUIElement *e) {
    float t;
    if (e != NULL && e->timeout > 0)
        return e->timeout;
    pthread_mutex_lock(&gLock);
    t = gTimeout;
    pthread_mutex_unlock(&gLock);
    return t;
}

/* ---- Messages ---- */

static mach_port_t copyService(void) {
    mach_port_t port;
    pthread_mutex_lock(&gLock);
    if (gService == MACH_PORT_NULL &&
        bootstrap_look_up(bootstrap_port, AXW_SERVICE_NAME, &gService) != KERN_SUCCESS)
        gService = MACH_PORT_NULL;
    port = gService;
    if (port != MACH_PORT_NULL)
        mach_port_mod_refs(mach_task_self(), port, MACH_PORT_RIGHT_SEND, 1);
    pthread_mutex_unlock(&gLock);
    return port;
}

/* The service went away (it is started again by launchd): look it up anew. */
static void forgetService(mach_port_t port) {
    pthread_mutex_lock(&gLock);
    if (gService == port) {
        mach_port_deallocate(mach_task_self(), gService);
        gService = MACH_PORT_NULL;
    }
    pthread_mutex_unlock(&gLock);
}

/*
 * One request and its reply. give is a receive right of this process to
 * pass a send right to (an observer's port), or MACH_PORT_NULL. The reply's
 * payload is malloc'ed into *out. The result is the reply's status, or
 * kAXErrorCannotComplete when no reply came in time.
 */
static AXError transact(pid_t pid, uint64_t token, uint32_t op, uint32_t flags, const axw_buf_t *payload,
                        mach_port_t give, float timeout, void **out, size_t *outLength) {
    *out = NULL;
    *outLength = 0;
    if (payload != NULL && payload->failed)
        return kAXErrorIllegalArgument;

    if (op >= AXW_OP_FIRST_REQUEST && pid == getpid() && gLocalServer != NULL && pthread_main_np()) {
        if (give != MACH_PORT_NULL &&
            mach_port_insert_right(mach_task_self(), give, give, MACH_MSG_TYPE_MAKE_SEND) != KERN_SUCCESS)
            return kAXErrorFailure;
        return gLocalServer(op, token, payload != NULL ? payload->bytes : NULL, payload != NULL ? payload->length : 0,
                            give, 0, out, outLength);
    }

    mach_msg_timeout_t ms = (mach_msg_timeout_t)(timeout * 1000.0f);
    for (int attempt = 0; attempt < 2; attempt++) {
        mach_port_t service = copyService(), reply = MACH_PORT_NULL;
        axw_rcv_t buf;
        uint32_t size;
        void *data;
        mach_msg_return_t kr;
        AXError status;

        if (service == MACH_PORT_NULL)
            return kAXErrorCannotComplete;
        if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &reply) != KERN_SUCCESS) {
            mach_port_deallocate(mach_task_self(), service);
            return kAXErrorFailure;
        }
        data = axw_payload(payload, &size);
        axw_msg_init(&buf.msg, op, service, MACH_MSG_TYPE_COPY_SEND, reply, MACH_MSG_TYPE_MAKE_SEND_ONCE, give,
                     MACH_MSG_TYPE_MAKE_SEND, data, size, 1);
        buf.msg.pid = pid;
        buf.msg.token = token;
        buf.msg.flags = flags;
        kr = axw_send(&buf.msg, ms);
        if (kr != MACH_MSG_SUCCESS) {
            mach_port_mod_refs(mach_task_self(), reply, MACH_PORT_RIGHT_RECEIVE, -1);
            if (kr == MACH_SEND_INVALID_DEST && attempt == 0) {
                forgetService(service);
                mach_port_deallocate(mach_task_self(), service);
                continue;
            }
            mach_port_deallocate(mach_task_self(), service);
            return kAXErrorCannotComplete;
        }
        mach_port_deallocate(mach_task_self(), service);

        kr = mach_msg(&buf.msg.head, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, sizeof(buf), reply, ms, MACH_PORT_NULL);
        /* A reply that comes later finds no one: the port goes with this. */
        if (kr != MACH_MSG_SUCCESS) {
            mach_port_mod_refs(mach_task_self(), reply, MACH_PORT_RIGHT_RECEIVE, -1);
            return kAXErrorCannotComplete;
        }
        mach_port_mod_refs(mach_task_self(), reply, MACH_PORT_RIGHT_RECEIVE, -1);
        if (!axw_msg_valid(&buf.msg.head, buf.msg.head.msgh_size) || buf.msg.op != AXW_OP_REPLY) {
            mach_msg_destroy(&buf.msg.head);
            return kAXErrorFailure;
        }
        status = buf.msg.status;
        if (buf.msg.data.size > 0) {
            *out = malloc(buf.msg.data.size);
            if (*out != NULL) {
                memcpy(*out, buf.msg.data.address, buf.msg.data.size);
                *outLength = buf.msg.data.size;
            } else
                status = kAXErrorFailure;
        }
        axw_msg_release_body(&buf.msg);
        return status;
    }
    return kAXErrorCannotComplete;
}

/* ---- Values on the wire ---- */

static void putCFString(axw_buf_t *b, CFStringRef s) {
    CFIndex length = CFStringGetLength(s), used = 0;
    CFRange range = CFRangeMake(0, length);
    char stackBytes[256];
    char *bytes = stackBytes;

    CFStringGetBytes(s, range, kCFStringEncodingUTF8, '?', false, NULL, 0, &used);
    if ((size_t)used > sizeof(stackBytes) && (bytes = malloc((size_t)used)) == NULL) {
        b->failed = 1;
        return;
    }
    CFStringGetBytes(s, range, kCFStringEncodingUTF8, '?', false, (UInt8 *)bytes, used, &used);
    axw_put_string(b, bytes, (size_t)used);
    if (bytes != stackBytes)
        free(bytes);
}

/* false when the value is of no type the wire carries. */
static Boolean putValue(axw_buf_t *b, CFTypeRef v, int depth) {
    CFTypeID type;

    if (depth > AXW_MAX_DEPTH) {
        b->failed = 1;
        return false;
    }
    if (v == NULL || v == kCFNull) {
        axw_put_tag(b, 'N');
        return true;
    }
    type = CFGetTypeID(v);
    if (type == CFStringGetTypeID()) {
        putCFString(b, v);
    } else if (type == CFBooleanGetTypeID()) {
        axw_put_tag(b, 'B');
        uint8_t flag = CFBooleanGetValue(v) ? 1 : 0;
        axw_put(b, &flag, 1);
    } else if (type == CFNumberGetTypeID()) {
        if (CFNumberIsFloatType(v)) {
            double d = 0;
            CFNumberGetValue(v, kCFNumberDoubleType, &d);
            axw_put_tag(b, 'D');
            axw_put_f64(b, d);
        } else {
            int64_t i = 0;
            CFNumberGetValue(v, kCFNumberSInt64Type, &i);
            axw_put_tag(b, 'I');
            axw_put_i64(b, i);
        }
    } else if (type == AXValueGetTypeID()) {
        CGPoint p;
        CGSize s;
        CGRect r;
        CFRange g;
        AXError e;
        switch (AXValueGetType(v)) {
        case kAXValueCGPointType:
            AXValueGetValue(v, kAXValueCGPointType, &p);
            axw_put_tag(b, 'P'); axw_put_f64(b, p.x); axw_put_f64(b, p.y);
            break;
        case kAXValueCGSizeType:
            AXValueGetValue(v, kAXValueCGSizeType, &s);
            axw_put_tag(b, 'Z'); axw_put_f64(b, s.width); axw_put_f64(b, s.height);
            break;
        case kAXValueCGRectType:
            AXValueGetValue(v, kAXValueCGRectType, &r);
            axw_put_tag(b, 'R');
            axw_put_f64(b, r.origin.x); axw_put_f64(b, r.origin.y);
            axw_put_f64(b, r.size.width); axw_put_f64(b, r.size.height);
            break;
        case kAXValueCFRangeType:
            AXValueGetValue(v, kAXValueCFRangeType, &g);
            axw_put_tag(b, 'G'); axw_put_i64(b, g.location); axw_put_i64(b, g.length);
            break;
        case kAXValueAXErrorType:
            AXValueGetValue(v, kAXValueAXErrorType, &e);
            axw_put_tag(b, 'X'); axw_put_i32(b, e);
            break;
        default:
            return false;
        }
    } else if (type == AXUIElementGetTypeID()) {
        const struct __AXUIElement *e = v;
        if (e->systemWide)
            return false;
        axw_put_element(b, e->pid, e->token);
    } else if (type == CFArrayGetTypeID()) {
        CFIndex n = CFArrayGetCount(v);
        axw_put_tag(b, 'A');
        axw_put_u32(b, (uint32_t)n);
        for (CFIndex i = 0; i < n; i++)
            if (!putValue(b, CFArrayGetValueAtIndex(v, i), depth + 1))
                axw_put_tag(b, 'N');
    } else if (type == CFDictionaryGetTypeID()) {
        CFIndex n = CFDictionaryGetCount(v), kept = 0;
        const void **keys = calloc((size_t)n + 1, sizeof(void *)), **values = calloc((size_t)n + 1, sizeof(void *));
        if (keys == NULL || values == NULL) {
            free(keys);
            free(values);
            b->failed = 1;
            return false;
        }
        CFDictionaryGetKeysAndValues(v, keys, values);
        for (CFIndex i = 0; i < n; i++)
            if (keys[i] != NULL && CFGetTypeID(keys[i]) == CFStringGetTypeID())
                kept++;
        axw_put_tag(b, 'M');
        axw_put_u32(b, (uint32_t)kept);
        for (CFIndex i = 0; i < n; i++) {
            if (keys[i] == NULL || CFGetTypeID(keys[i]) != CFStringGetTypeID())
                continue;
            putCFString(b, keys[i]);
            if (!putValue(b, values[i], depth + 1))
                axw_put_tag(b, 'N');
        }
        free(keys);
        free(values);
    } else if (type == CFURLGetTypeID()) {
        CFURLRef absolute = CFURLCopyAbsoluteURL(v);
        axw_put_tag(b, 'U');
        putCFString(b, CFURLGetString(absolute != NULL ? absolute : v));
        if (absolute != NULL)
            CFRelease(absolute);
    } else if (type == CFDataGetTypeID()) {
        axw_put_tag(b, 'T');
        axw_put_u32(b, (uint32_t)CFDataGetLength(v));
        axw_put(b, CFDataGetBytePtr(v), (size_t)CFDataGetLength(v));
    } else if (type == CFAttributedStringGetTypeID()) {
        axw_put_tag(b, 'Q');
        putCFString(b, CFAttributedStringGetString(v));
        axw_put_u32(b, 0);
    } else
        return false;
    return true;
}

static CFStringRef getCFString(axw_reader_t *r) {
    uint32_t n;
    const char *bytes = axw_get_string(r, &n);
    if (bytes == NULL)
        return NULL;
    return CFStringCreateWithBytes(NULL, (const UInt8 *)bytes, n, kCFStringEncodingUTF8, false);
}

/* A value, or NULL for 'N' (*ok tells it from a malformed payload). */
static CFTypeRef getValue(axw_reader_t *r, int depth, Boolean *ok);

static CFDictionaryRef getDictionary(axw_reader_t *r, int depth) {
    uint32_t n = axw_get_u32(r);
    CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                         &kCFTypeDictionaryValueCallBacks);
    for (uint32_t i = 0; i < n && !r->failed; i++) {
        CFStringRef key = getCFString(r);
        Boolean ok = true;
        CFTypeRef value = getValue(r, depth + 1, &ok);
        if (key != NULL && value != NULL)
            CFDictionarySetValue(d, key, value);
        if (key != NULL)
            CFRelease(key);
        if (value != NULL)
            CFRelease(value);
    }
    return d;
}

static CFTypeRef getValue(axw_reader_t *r, int depth, Boolean *ok) {
    char tag = axw_get_tag(r);
    CFTypeRef result = NULL;

    if (depth > AXW_MAX_DEPTH)
        r->failed = 1;
    if (r->failed) {
        *ok = false;
        return NULL;
    }
    switch (tag) {
    case 'N':
        break;
    case 'S': {
        r->p--;
        result = getCFString(r);
        break;
    }
    case 'I': {
        int64_t i = axw_get_i64(r);
        result = CFNumberCreate(NULL, kCFNumberSInt64Type, &i);
        break;
    }
    case 'D': {
        double d = axw_get_f64(r);
        result = CFNumberCreate(NULL, kCFNumberDoubleType, &d);
        break;
    }
    case 'B': {
        uint8_t flag = 0;
        axw_get(r, &flag, 1);
        result = CFRetain(flag ? kCFBooleanTrue : kCFBooleanFalse);
        break;
    }
    case 'P': {
        CGPoint p;
        p.x = axw_get_f64(r);
        p.y = axw_get_f64(r);
        result = AXValueCreate(kAXValueCGPointType, &p);
        break;
    }
    case 'Z': {
        CGSize s;
        s.width = axw_get_f64(r);
        s.height = axw_get_f64(r);
        result = AXValueCreate(kAXValueCGSizeType, &s);
        break;
    }
    case 'R': {
        CGRect rect;
        rect.origin.x = axw_get_f64(r);
        rect.origin.y = axw_get_f64(r);
        rect.size.width = axw_get_f64(r);
        rect.size.height = axw_get_f64(r);
        result = AXValueCreate(kAXValueCGRectType, &rect);
        break;
    }
    case 'G': {
        CFRange g;
        g.location = (CFIndex)axw_get_i64(r);
        g.length = (CFIndex)axw_get_i64(r);
        result = AXValueCreate(kAXValueCFRangeType, &g);
        break;
    }
    case 'X': {
        AXError e = axw_get_i32(r);
        result = AXValueCreate(kAXValueAXErrorType, &e);
        break;
    }
    case 'E': {
        pid_t pid = axw_get_i32(r);
        uint64_t token = axw_get_u64(r);
        result = createElement(pid, token, false);
        break;
    }
    case 'A': {
        uint32_t n = axw_get_u32(r);
        CFMutableArrayRef a = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        for (uint32_t i = 0; i < n && !r->failed; i++) {
            CFTypeRef item = getValue(r, depth + 1, ok);
            CFArrayAppendValue(a, item != NULL ? item : kCFNull);
            if (item != NULL)
                CFRelease(item);
        }
        result = a;
        break;
    }
    case 'M':
        result = getDictionary(r, depth);
        break;
    case 'U': {
        CFStringRef s = getCFString(r);
        if (s != NULL) {
            result = CFURLCreateWithString(NULL, s, NULL);
            CFRelease(s);
        }
        break;
    }
    case 'T': {
        uint32_t n = axw_get_u32(r);
        const uint8_t *bytes = axw_get_bytes(r, n);
        if (bytes != NULL)
            result = CFDataCreate(NULL, bytes, n);
        break;
    }
    case 'Q': {
        CFStringRef s = getCFString(r);
        uint32_t runs = axw_get_u32(r);
        CFMutableAttributedStringRef a = CFAttributedStringCreateMutable(NULL, 0);
        if (s != NULL) {
            CFAttributedStringReplaceString(a, CFRangeMake(0, 0), s);
            for (uint32_t i = 0; i < runs && !r->failed; i++) {
                CFIndex location = (CFIndex)axw_get_i64(r), length = (CFIndex)axw_get_i64(r);
                CFDictionaryRef attributes;
                if (axw_get_tag(r) != 'M') {
                    r->failed = 1;
                    break;
                }
                attributes = getDictionary(r, depth);
                if (location >= 0 && length > 0 && location + length <= CFStringGetLength(s))
                    CFAttributedStringSetAttributes(a, CFRangeMake(location, length), attributes, false);
                CFRelease(attributes);
            }
            CFRelease(s);
        }
        result = a;
        break;
    }
    default:
        r->failed = 1;
        break;
    }
    if (r->failed) {
        *ok = false;
        if (result != NULL)
            CFRelease(result);
        return NULL;
    }
    return result;
}

/* A request whose reply is one value. */
static AXError request(const struct __AXUIElement *e, uint32_t op, const axw_buf_t *payload, CFTypeRef *value) {
    void *out;
    size_t outLength;
    AXError status = transact(e->pid, e->token, op, 0, payload, MACH_PORT_NULL, timeoutOf(e), &out, &outLength);

    *value = NULL;
    if (status == kAXErrorSuccess && out != NULL) {
        axw_reader_t r;
        Boolean ok = true;
        axw_reader_init(&r, out, outLength);
        *value = getValue(&r, 0, &ok);
        if (!ok)
            status = kAXErrorFailure;
    }
    free(out);
    return status;
}

/* A request whose payload is a name (and more, from the caller). */
static void beginNamed(axw_buf_t *b, CFStringRef name) {
    memset(b, 0, sizeof(*b));
    putCFString(b, name);
}

/* ---- The system-wide element ---- */

static Boolean trusted(Boolean prompt);

/* The app whose window is frontmost (as GetFrontProcess finds it). */
static pid_t frontPid(void) {
    ProcessSerialNumber psn;
    pid_t pid = -1;
    if (GetFrontProcess(&psn) != noErr || GetProcessPID(&psn, &pid) != noErr)
        return -1;
    return pid;
}

static AXError systemWideValue(CFStringRef attribute, CFTypeRef *value) {
    *value = NULL;
    if (CFEqual(attribute, CFSTR("AXRole"))) {
        *value = CFRetain(CFSTR("AXSystemWide"));
        return kAXErrorSuccess;
    }
    if (CFEqual(attribute, CFSTR("AXFocusedApplication")) || CFEqual(attribute, CFSTR("AXFocusedUIElement"))) {
        pid_t pid;
        if (!trusted(false))
            return kAXErrorAPIDisabled;
        if ((pid = frontPid()) <= 0)
            return kAXErrorNoValue;
        if (CFEqual(attribute, CFSTR("AXFocusedApplication"))) {
            *value = AXUIElementCreateApplication(pid);
            return kAXErrorSuccess;
        }
        AXUIElementRef app = AXUIElementCreateApplication(pid);
        AXError status = AXUIElementCopyAttributeValue(app, attribute, value);
        CFRelease(app);
        return status;
    }
    return kAXErrorAttributeUnsupported;
}

/* ---- The functions ---- */

AXError AXUIElementCopyAttributeNames(AXUIElementRef element, CFArrayRef *names) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b = { 0 };
    CFTypeRef value;
    AXError status;

    if (names != NULL)
        *names = NULL;
    if (e == NULL || names == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide) {
        const void *list[] = { CFSTR("AXRole"), CFSTR("AXFocusedApplication"), CFSTR("AXFocusedUIElement") };
        *names = CFArrayCreate(NULL, list, 3, &kCFTypeArrayCallBacks);
        return kAXErrorSuccess;
    }
    status = request(e, AXW_OP_ATTRIBUTE_NAMES, &b, &value);
    if (status == kAXErrorSuccess && (value == NULL || CFGetTypeID(value) != CFArrayGetTypeID())) {
        if (value != NULL)
            CFRelease(value);
        return kAXErrorFailure;
    }
    *names = value;
    return status;
}

AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef *value) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    AXError status;

    if (value != NULL)
        *value = NULL;
    if (e == NULL || value == NULL || attribute == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return systemWideValue(attribute, value);
    beginNamed(&b, attribute);
    status = request(e, AXW_OP_ATTRIBUTE_VALUE, &b, value);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess && *value == NULL)
        status = kAXErrorNoValue;
    return status;
}

AXError AXUIElementGetAttributeValueCount(AXUIElementRef element, CFStringRef attribute, CFIndex *count) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    CFTypeRef value;
    AXError status;

    if (count != NULL)
        *count = 0;
    if (e == NULL || count == NULL || attribute == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorAttributeUnsupported;
    beginNamed(&b, attribute);
    status = request(e, AXW_OP_ATTRIBUTE_COUNT, &b, &value);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess) {
        if (value != NULL && CFGetTypeID(value) == CFNumberGetTypeID())
            CFNumberGetValue(value, kCFNumberCFIndexType, count);
        else
            status = kAXErrorFailure;
    }
    if (value != NULL)
        CFRelease(value);
    return status;
}

AXError AXUIElementCopyAttributeValues(AXUIElementRef element, CFStringRef attribute, CFIndex index,
                                       CFIndex maxValues, CFArrayRef *values) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    CFTypeRef value;
    AXError status;

    if (values != NULL)
        *values = NULL;
    if (e == NULL || values == NULL || attribute == NULL || index < 0 || maxValues < 0)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorAttributeUnsupported;
    beginNamed(&b, attribute);
    axw_put_tag(&b, 'I');
    axw_put_i64(&b, index);
    axw_put_tag(&b, 'I');
    axw_put_i64(&b, maxValues);
    status = request(e, AXW_OP_ATTRIBUTE_VALUES, &b, &value);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess && (value == NULL || CFGetTypeID(value) != CFArrayGetTypeID()))
        status = kAXErrorIllegalArgument;
    if (status != kAXErrorSuccess) {
        if (value != NULL)
            CFRelease(value);
        return status;
    }
    *values = value;
    return kAXErrorSuccess;
}

AXError AXUIElementIsAttributeSettable(AXUIElementRef element, CFStringRef attribute, Boolean *settable) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    CFTypeRef value;
    AXError status;

    if (settable != NULL)
        *settable = false;
    if (e == NULL || settable == NULL || attribute == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorSuccess;
    beginNamed(&b, attribute);
    status = request(e, AXW_OP_ATTRIBUTE_SETTABLE, &b, &value);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess && value != NULL && CFGetTypeID(value) == CFBooleanGetTypeID())
        *settable = CFBooleanGetValue(value);
    if (value != NULL)
        CFRelease(value);
    return status;
}

AXError AXUIElementSetAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef value) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    CFTypeRef result;
    AXError status;

    if (e == NULL || attribute == NULL || value == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorAttributeUnsupported;
    beginNamed(&b, attribute);
    if (!putValue(&b, value, 0)) {
        axw_buf_free(&b);
        return kAXErrorIllegalArgument;
    }
    status = request(e, AXW_OP_SET_ATTRIBUTE, &b, &result);
    axw_buf_free(&b);
    if (result != NULL)
        CFRelease(result);
    return status;
}

AXError AXUIElementCopyParameterizedAttributeNames(AXUIElementRef element, CFArrayRef *names) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b = { 0 };
    CFTypeRef value;
    AXError status;

    if (names != NULL)
        *names = NULL;
    if (e == NULL || names == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide) {
        *names = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
        return kAXErrorSuccess;
    }
    status = request(e, AXW_OP_PARAMETERIZED_NAMES, &b, &value);
    if (status == kAXErrorSuccess && (value == NULL || CFGetTypeID(value) != CFArrayGetTypeID())) {
        if (value != NULL)
            CFRelease(value);
        return kAXErrorFailure;
    }
    *names = value;
    return status;
}

AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef parameterizedAttribute,
                                                   CFTypeRef parameter, CFTypeRef *result) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    AXError status;

    if (result != NULL)
        *result = NULL;
    if (e == NULL || result == NULL || parameter == NULL || parameterizedAttribute == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorParameterizedAttributeUnsupported;
    beginNamed(&b, parameterizedAttribute);
    if (!putValue(&b, parameter, 0)) {
        axw_buf_free(&b);
        return kAXErrorIllegalArgument;
    }
    status = request(e, AXW_OP_PARAMETERIZED_VALUE, &b, result);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess && *result == NULL)
        status = kAXErrorNoValue;
    return status;
}

AXError AXUIElementCopyActionNames(AXUIElementRef element, CFArrayRef *names) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b = { 0 };
    CFTypeRef value;
    AXError status;

    if (names != NULL)
        *names = NULL;
    if (e == NULL || names == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide) {
        *names = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
        return kAXErrorSuccess;
    }
    status = request(e, AXW_OP_ACTION_NAMES, &b, &value);
    if (status == kAXErrorSuccess && (value == NULL || CFGetTypeID(value) != CFArrayGetTypeID())) {
        if (value != NULL)
            CFRelease(value);
        return kAXErrorFailure;
    }
    *names = value;
    return status;
}

AXError AXUIElementCopyActionDescription(AXUIElementRef element, CFStringRef action, CFStringRef *description) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    CFTypeRef value;
    AXError status;

    if (description != NULL)
        *description = NULL;
    if (e == NULL || description == NULL || action == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorActionUnsupported;
    beginNamed(&b, action);
    status = request(e, AXW_OP_ACTION_DESCRIPTION, &b, &value);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess && (value == NULL || CFGetTypeID(value) != CFStringGetTypeID()))
        status = kAXErrorNoValue;
    if (status != kAXErrorSuccess) {
        if (value != NULL)
            CFRelease(value);
        return status;
    }
    *description = value;
    return kAXErrorSuccess;
}

AXError AXUIElementPerformAction(AXUIElementRef element, CFStringRef action) {
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    CFTypeRef value;
    AXError status;

    if (e == NULL || action == NULL)
        return kAXErrorIllegalArgument;
    if (e->systemWide)
        return kAXErrorActionUnsupported;
    beginNamed(&b, action);
    status = request(e, AXW_OP_PERFORM_ACTION, &b, &value);
    axw_buf_free(&b);
    if (value != NULL)
        CFRelease(value);
    return status;
}

static AXError elementAtPosition(const struct __AXUIElement *e, pid_t pid, float x, float y, AXUIElementRef *element) {
    axw_buf_t b = { 0 };
    void *out;
    size_t outLength;
    AXError status;

    axw_put_tag(&b, 'D');
    axw_put_f64(&b, x);
    axw_put_tag(&b, 'D');
    axw_put_f64(&b, y);
    status = transact(pid, AXW_APPLICATION_TOKEN, AXW_OP_ELEMENT_AT_POSITION, 0, &b, MACH_PORT_NULL, timeoutOf(e),
                      &out, &outLength);
    axw_buf_free(&b);
    if (status == kAXErrorSuccess) {
        axw_reader_t r;
        Boolean ok = true;
        CFTypeRef value;
        axw_reader_init(&r, out, outLength);
        value = getValue(&r, 0, &ok);
        if (value != NULL && CFGetTypeID(value) == AXUIElementGetTypeID())
            *element = value;
        else {
            if (value != NULL)
                CFRelease(value);
            status = ok ? kAXErrorNoValue : kAXErrorFailure;
        }
    }
    free(out);
    return status;
}

/* From the system-wide element: the frontmost window on screen under the
   point (CGWindowList, front to back, in the same top-left coordinates)
   tells the app, which finds its element there. */
AXError AXUIElementCopyElementAtPosition(AXUIElementRef application, float x, float y, AXUIElementRef *element) {
    const struct __AXUIElement *e = asElement(application);
    CFArrayRef windows;
    pid_t owner = -1;

    if (element != NULL)
        *element = NULL;
    if (e == NULL || element == NULL)
        return kAXErrorIllegalArgument;
    if (!e->systemWide)
        return elementAtPosition(e, e->pid, x, y, element);
    if (!trusted(false))
        return kAXErrorAPIDisabled;
    windows = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
    if (windows != NULL) {
        for (CFIndex i = 0, n = CFArrayGetCount(windows); i < n && owner < 0; i++) {
            CFDictionaryRef w = CFArrayGetValueAtIndex(windows, i);
            CFDictionaryRef boundsDict = CFDictionaryGetValue(w, kCGWindowBounds);
            CFNumberRef pidNumber = CFDictionaryGetValue(w, kCGWindowOwnerPID);
            CGRect bounds;
            int pid = -1;
            if (boundsDict == NULL || pidNumber == NULL || !CGRectMakeWithDictionaryRepresentation(boundsDict, &bounds))
                continue;
            if (!CFNumberGetValue(pidNumber, kCFNumberIntType, &pid) || pid <= 0)
                continue;
            if (CGRectContainsPoint(bounds, CGPointMake(x, y)))
                owner = pid;
        }
        CFRelease(windows);
    }
    if (owner < 0)
        return kAXErrorNoValue;
    return elementAtPosition(e, owner, x, y, element);
}

/* ---- Trust ---- */

static Boolean trusted(Boolean prompt) {
    void *out;
    size_t outLength;
    AXError status = transact(getpid(), 0, AXW_OP_TRUST, prompt ? AXW_FLAG_PROMPT : 0, NULL, MACH_PORT_NULL,
                              timeoutOf(NULL), &out, &outLength);
    free(out);
    return status == 1;
}

Boolean AXIsProcessTrusted(void) {
    return trusted(false);
}

/* Asking records the request with accessibilityd (accessibilityctl
   requests lists them) and has the agent of the user's session show its
   window. As the documentation says, the user is asked meanwhile and the
   answer is the present one: the call does not wait. Without the agent
   (no session: a daemon, a remote shell) nobody is asked. */
static void askUser(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        xpc_pipe_t pipe = xpc_pipe_create(AXW_AGENT_SERVICE_NAME, 0);
        xpc_object_t request, reply = NULL;
        if (pipe == NULL)
            return;
        request = xpc_dictionary_create(NULL, NULL, 0);
        if (xpc_pipe_routine(pipe, request, &reply) == 0 && reply != NULL)
            xpc_release(reply);
        xpc_release(request);
        xpc_release(pipe);
    });
}

Boolean AXIsProcessTrustedWithOptions(CFDictionaryRef options) {
    CFTypeRef prompt = options != NULL ? CFDictionaryGetValue(options, kAXTrustedCheckOptionPrompt) : NULL;
    Boolean ask = prompt != NULL && CFGetTypeID(prompt) == CFBooleanGetTypeID() && CFBooleanGetValue(prompt);
    Boolean result = trusted(ask);

    if (ask && !result)
        askUser();
    return result;
}

/* ---- Observers ---- */

typedef struct {
    uint64_t token;
    CFStringRef notification;
    void *refcon;
} registration_t;

struct __AXObserver {
    CFRuntimeBase base;
    pid_t pid;
    AXObserverCallback callback;
    AXObserverInfoCallback infoCallback;
    mach_port_t port;
    CFMachPortRef machPort;
    CFRunLoopSourceRef source;
    pthread_mutex_t lock;
    registration_t *registrations;
    CFIndex count, capacity;
};

static CFTypeID observerTypeID;

static void observerFinalize(CFTypeRef cf) {
    struct __AXObserver *o = (struct __AXObserver *)cf;
    if (o->source != NULL) {
        CFRunLoopSourceInvalidate(o->source);
        CFRelease(o->source);
    }
    if (o->machPort != NULL) {
        CFMachPortInvalidate(o->machPort);
        CFRelease(o->machPort);
    }
    /* The apps holding a send right to it see it die and forget it. */
    if (o->port != MACH_PORT_NULL)
        mach_port_mod_refs(mach_task_self(), o->port, MACH_PORT_RIGHT_RECEIVE, -1);
    for (CFIndex i = 0; i < o->count; i++)
        CFRelease(o->registrations[i].notification);
    free(o->registrations);
    pthread_mutex_destroy(&o->lock);
}

static const CFRuntimeClass observerClass = {
    0, "AXObserver", NULL, NULL, observerFinalize, NULL, NULL, NULL, NULL,
};

CFTypeID AXObserverGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ observerTypeID = _CFRuntimeRegisterClass(&observerClass); });
    return observerTypeID;
}

static CFIndex findRegistration(struct __AXObserver *o, uint64_t token, CFStringRef notification) {
    for (CFIndex i = 0; i < o->count; i++)
        if (o->registrations[i].token == token && CFEqual(o->registrations[i].notification, notification))
            return i;
    return -1;
}

/* A notice from the app: the registration on that element, or else on the
   application element, gives the refcon. */
static void observerReceive(CFMachPortRef port, void *msg, CFIndex size, void *info) {
    struct __AXObserver *o = info;
    axw_msg_t *m = msg;
    axw_reader_t r;
    CFStringRef notification = NULL;
    CFTypeRef element = NULL, details = NULL;
    Boolean ok = true, found = false;
    void *refcon = NULL;
    CFIndex i;

    (void)port;
    (void)size;
    if (!axw_msg_valid(&m->head, m->head.msgh_size) || m->op != AXW_OP_NOTIFY || m->pid != o->pid) {
        mach_msg_destroy(&m->head);
        return;
    }
    axw_reader_init(&r, m->data.address, m->data.size);
    notification = getCFString(&r);
    element = getValue(&r, 0, &ok);
    details = getValue(&r, 0, &ok);
    if (notification != NULL && element != NULL && CFGetTypeID(element) == AXUIElementGetTypeID()) {
        pthread_mutex_lock(&o->lock);
        if ((i = findRegistration(o, ((const struct __AXUIElement *)element)->token, notification)) >= 0 ||
            (i = findRegistration(o, AXW_APPLICATION_TOKEN, notification)) >= 0) {
            refcon = o->registrations[i].refcon;
            found = true;
        }
        pthread_mutex_unlock(&o->lock);
    }
    if (found) {
        CFDictionaryRef dictionary = (details != NULL && CFGetTypeID(details) == CFDictionaryGetTypeID()) ? details : NULL;
        CFRetain(o);
        if (o->infoCallback != NULL)
            o->infoCallback(o, element, notification, dictionary, refcon);
        else if (o->callback != NULL)
            o->callback(o, element, notification, refcon);
        CFRelease(o);
    }
    if (notification != NULL)
        CFRelease(notification);
    if (element != NULL)
        CFRelease(element);
    if (details != NULL)
        CFRelease(details);
    axw_msg_release_body(m);
}

static AXError createObserver(pid_t application, AXObserverCallback callback, AXObserverInfoCallback infoCallback,
                              AXObserverRef *outObserver) {
    struct __AXObserver *o;
    CFMachPortContext context = { 0 };
    Boolean shouldFree = false;

    if (outObserver != NULL)
        *outObserver = NULL;
    if (outObserver == NULL || (callback == NULL && infoCallback == NULL) || application <= 0)
        return kAXErrorIllegalArgument;
    o = (struct __AXObserver *)_CFRuntimeCreateInstance(kCFAllocatorDefault, AXObserverGetTypeID(),
        sizeof(struct __AXObserver) - sizeof(CFRuntimeBase), NULL);
    if (o == NULL)
        return kAXErrorFailure;
    o->pid = application;
    o->callback = callback;
    o->infoCallback = infoCallback;
    pthread_mutex_init(&o->lock, NULL);
    if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &o->port) != KERN_SUCCESS) {
        o->port = MACH_PORT_NULL;
        CFRelease(o);
        return kAXErrorFailure;
    }
    context.info = o;
    o->machPort = CFMachPortCreateWithPort(kCFAllocatorDefault, o->port, observerReceive, &context, &shouldFree);
    if (o->machPort != NULL)
        o->source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, o->machPort, 0);
    if (o->source == NULL) {
        CFRelease(o);
        return kAXErrorFailure;
    }
    *outObserver = o;
    return kAXErrorSuccess;
}

AXError AXObserverCreate(pid_t application, AXObserverCallback callback, AXObserverRef *outObserver) {
    return createObserver(application, callback, NULL, outObserver);
}

AXError AXObserverCreateWithInfoCallback(pid_t application, AXObserverInfoCallback callback, AXObserverRef *outObserver) {
    return createObserver(application, NULL, callback, outObserver);
}

static struct __AXObserver *asObserver(AXObserverRef observer) {
    if (observer == NULL || CFGetTypeID(observer) != AXObserverGetTypeID())
        return NULL;
    return (struct __AXObserver *)observer;
}

AXError AXObserverAddNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification, void *refcon) {
    struct __AXObserver *o = asObserver(observer);
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    void *out;
    size_t outLength;
    AXError status;

    if (o == NULL)
        return kAXErrorInvalidUIElementObserver;
    if (e == NULL || notification == NULL || e->systemWide || e->pid != o->pid)
        return kAXErrorIllegalArgument;
    pthread_mutex_lock(&o->lock);
    status = findRegistration(o, e->token, notification) >= 0 ? kAXErrorNotificationAlreadyRegistered : kAXErrorSuccess;
    pthread_mutex_unlock(&o->lock);
    if (status != kAXErrorSuccess)
        return status;
    beginNamed(&b, notification);
    status = transact(e->pid, e->token, AXW_OP_ADD_NOTIFICATION, 0, &b, o->port, timeoutOf(e), &out, &outLength);
    axw_buf_free(&b);
    free(out);
    if (status != kAXErrorSuccess)
        return status;
    pthread_mutex_lock(&o->lock);
    if (o->count == o->capacity) {
        CFIndex capacity = o->capacity ? o->capacity * 2 : 8;
        registration_t *grown = realloc(o->registrations, (size_t)capacity * sizeof(registration_t));
        if (grown == NULL) {
            pthread_mutex_unlock(&o->lock);
            return kAXErrorFailure;
        }
        o->registrations = grown;
        o->capacity = capacity;
    }
    o->registrations[o->count].token = e->token;
    o->registrations[o->count].notification = CFStringCreateCopy(NULL, notification);
    o->registrations[o->count].refcon = refcon;
    o->count++;
    pthread_mutex_unlock(&o->lock);
    return kAXErrorSuccess;
}

AXError AXObserverRemoveNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification) {
    struct __AXObserver *o = asObserver(observer);
    const struct __AXUIElement *e = asElement(element);
    axw_buf_t b;
    void *out;
    size_t outLength;
    CFIndex i;
    AXError status;

    if (o == NULL)
        return kAXErrorInvalidUIElementObserver;
    if (e == NULL || notification == NULL || e->systemWide || e->pid != o->pid)
        return kAXErrorIllegalArgument;
    pthread_mutex_lock(&o->lock);
    i = findRegistration(o, e->token, notification);
    if (i >= 0) {
        CFRelease(o->registrations[i].notification);
        o->registrations[i] = o->registrations[--o->count];
    }
    pthread_mutex_unlock(&o->lock);
    if (i < 0)
        return kAXErrorNotificationNotRegistered;
    /* Taken off here at once; the app is told, and a failure to tell it
       only means it sends to a port that no longer matches anything. */
    beginNamed(&b, notification);
    status = transact(e->pid, e->token, AXW_OP_REMOVE_NOTIFICATION, 0, &b, o->port, timeoutOf(e), &out, &outLength);
    axw_buf_free(&b);
    free(out);
    return (status == kAXErrorSuccess || status == kAXErrorNotificationNotRegistered) ? kAXErrorSuccess : status;
}

CFRunLoopSourceRef AXObserverGetRunLoopSource(AXObserverRef observer) {
    struct __AXObserver *o = asObserver(observer);
    return o != NULL ? o->source : NULL;
}

/* ---- Values ---- */

/* The sizes of the wrapped types. */
static size_t valueSize(AXValueType type) {
    switch (type) {
    case kAXValueCGPointType: return sizeof(CGPoint);
    case kAXValueCGSizeType: return sizeof(CGSize);
    case kAXValueCGRectType: return sizeof(CGRect);
    case kAXValueCFRangeType: return sizeof(CFRange);
    case kAXValueAXErrorType: return sizeof(AXError);
    default: return 0;
    }
}

struct __AXValue {
    CFRuntimeBase base;
    AXValueType type;
    unsigned char bytes[sizeof(CGRect)];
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
