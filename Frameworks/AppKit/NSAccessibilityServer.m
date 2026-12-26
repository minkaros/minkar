/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AppKit's accessibility server (see NSAccessibilityServer.h and
 * Frameworks/ApplicationServices/AXWire.h for the messages).
 *
 * - At launch the app gives accessibilityd a send right to a port of its
 *   own; only accessibilityd holds one. Requests come through it, already
 *   checked, with the client's reply right, and are answered here on the
 *   main thread (a source of the main run loop in its common, tracking and
 *   modal modes). A request about an element of this process made on the
 *   main thread does not travel: ApplicationServices calls serve() itself.
 * - An element is named on the wire by a token: the application is 0, any
 *   other object gets the next number the first time it is named, and an
 *   object associated with it is freed with it, which forgets the token and
 *   tells who observed its destruction.
 * - The observers' registrations are kept here, with the client's key that
 *   accessibilityd gave (so it can take them back when the user withdraws
 *   the permission). Posting with none registered sends nothing.
 * - Positions on the wire are in the top-left global space of
 *   kAXPositionAttribute; AppKit's are bottom-left: converted here, over the
 *   main screen's height.
 */

#import <AppKit/NSAccessibility.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSCell.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSText.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import <ApplicationServices/AXUIElement.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <mach/mach.h>
#include <mach/notify.h>
#include <pthread.h>
#include <servers/bootstrap.h>
#include <string.h>
#include <unistd.h>
#include "AXWire.h"
#import "NSAccessibilityServer.h"

extern BOOL _NSUserInputOnly(void);	/* NSWindow.m */

_Atomic int NSAccessibilityServerRegistrations;

/* Posted by -[NSWindow orderWindow:relativeTo:] when a window shows
   (NSWindow.m; not in the public headers). */
APPKIT_EXPORT NSString *const NSWindowDidOrderOnScreenNotification;

static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;
static mach_port_t gPort = MACH_PORT_NULL;
static mach_port_t gService = MACH_PORT_NULL;
static int32_t gPid;
static CFMutableDictionaryRef gObjects;   /* token -> object, not retained */
static uint64_t gNextToken = 1;

typedef struct {
    mach_port_t port;       /* one user reference of a send right, ours */
    uint64_t token;
    NSString *notification; /* retained */
    uint64_t owner;
} registration_t;

static registration_t *gRegistrations;
static size_t gCount, gCapacity;

static void countChanged(void) {
    atomic_store_explicit(&NSAccessibilityServerRegistrations, (int)gCount, memory_order_relaxed);
}

/* ---- Tokens ---- */

static void elementGone(uint64_t token);

@interface MKAccessibilityToken : NSObject {
@public
    uint64_t _token;
}
@end

@implementation MKAccessibilityToken
- (void)dealloc {
    elementGone(_token);
    [super dealloc];
}
@end

static char gTokenKey;

static uint64_t tokenOf(id object) {
    MKAccessibilityToken *t;
    uint64_t token;

    if (object == NSApp || object == nil)
        return AXW_APPLICATION_TOKEN;
    pthread_mutex_lock(&gLock);
    t = objc_getAssociatedObject(object, &gTokenKey);
    if (t != nil) {
        token = t->_token;
        pthread_mutex_unlock(&gLock);
        return token;
    }
    token = gNextToken++;
    CFDictionarySetValue(gObjects, (const void *)(uintptr_t)token, object);
    t = [[MKAccessibilityToken alloc] init];
    t->_token = token;
    objc_setAssociatedObject(object, &gTokenKey, t, OBJC_ASSOCIATION_RETAIN);
    [t release];
    pthread_mutex_unlock(&gLock);
    return token;
}

static id objectOf(uint64_t token) {
    id object;
    if (token == AXW_APPLICATION_TOKEN)
        return NSApp;
    pthread_mutex_lock(&gLock);
    object = (id)CFDictionaryGetValue(gObjects, (const void *)(uintptr_t)token);
    pthread_mutex_unlock(&gLock);
    return object;
}

/* Forgets the element's token now: it is destroyed for its observers, and
   the object, if it comes back, is a new element. */
static void forgetElement(id object) {
    if (object != nil && object != NSApp && objc_getAssociatedObject(object, &gTokenKey) != nil)
        objc_setAssociatedObject(object, &gTokenKey, nil, OBJC_ASSOCIATION_RETAIN);
}

/* ---- Registrations ---- */

static void releaseRegistration(registration_t *r) {
    mach_port_deallocate(mach_task_self(), r->port);
    [r->notification release];
}

/* Removes those that match; their rights are released after the lock. */
static void removeWhere(BOOL (^match)(registration_t *r)) {
    registration_t *gone = NULL;
    size_t goneCount = 0;

    pthread_mutex_lock(&gLock);
    for (size_t i = 0; i < gCount;) {
        if (match(&gRegistrations[i])) {
            registration_t *grown = realloc(gone, (goneCount + 1) * sizeof(registration_t));
            if (grown != NULL) {
                gone = grown;
                gone[goneCount++] = gRegistrations[i];
            }
            gRegistrations[i] = gRegistrations[--gCount];
        } else
            i++;
    }
    countChanged();
    pthread_mutex_unlock(&gLock);
    for (size_t i = 0; i < goneCount; i++)
        releaseRegistration(&gone[i]);
    free(gone);
}

static int32_t addRegistration(uint64_t token, NSString *notification, mach_port_t port, uint64_t owner) {
    mach_port_t previous = MACH_PORT_NULL;
    BOOL known = NO;

    pthread_mutex_lock(&gLock);
    for (size_t i = 0; i < gCount; i++) {
        registration_t *r = &gRegistrations[i];
        if (r->port == port && r->token == token && [r->notification isEqualToString:notification]) {
            pthread_mutex_unlock(&gLock);
            mach_port_deallocate(mach_task_self(), port);
            return kAXErrorNotificationAlreadyRegistered;
        }
        if (r->port == port)
            known = YES;
    }
    if (gCount == gCapacity) {
        size_t capacity = gCapacity ? gCapacity * 2 : 16;
        registration_t *grown = realloc(gRegistrations, capacity * sizeof(registration_t));
        if (grown == NULL) {
            pthread_mutex_unlock(&gLock);
            mach_port_deallocate(mach_task_self(), port);
            return kAXErrorFailure;
        }
        gRegistrations = grown;
        gCapacity = capacity;
    }
    gRegistrations[gCount].port = port;
    gRegistrations[gCount].token = token;
    gRegistrations[gCount].notification = [notification copy];
    gRegistrations[gCount].owner = owner;
    gCount++;
    countChanged();
    pthread_mutex_unlock(&gLock);
    /* When the observer goes, its port dies: told, every registration on it
       goes too. */
    if (!known &&
        mach_port_request_notification(mach_task_self(), port, MACH_NOTIFY_DEAD_NAME, 0, gPort,
                                       MACH_MSG_TYPE_MAKE_SEND_ONCE, &previous) != KERN_SUCCESS) {
        removeWhere(^BOOL(registration_t *r) { return r->port == port; });
        return kAXErrorCannotComplete;
    }
    if (previous != MACH_PORT_NULL)
        mach_port_deallocate(mach_task_self(), previous);
    return kAXErrorSuccess;
}

static int32_t removeRegistration(uint64_t token, NSString *notification, mach_port_t port) {
    __block BOOL found = NO;
    removeWhere(^BOOL(registration_t *r) {
        if (!found && r->port == port && r->token == token && [r->notification isEqualToString:notification]) {
            found = YES;
            return YES;
        }
        return NO;
    });
    mach_port_deallocate(mach_task_self(), port);
    return found ? kAXErrorSuccess : kAXErrorNotificationNotRegistered;
}

/* The observers to tell, each once, with a user reference of our own. */
static size_t matchingPorts(uint64_t token, NSString *notification, mach_port_t **ports) {
    size_t n = 0;
    *ports = NULL;
    pthread_mutex_lock(&gLock);
    for (size_t i = 0; i < gCount; i++) {
        registration_t *r = &gRegistrations[i];
        BOOL seen = NO;
        if ((r->token != token && r->token != AXW_APPLICATION_TOKEN) || ![r->notification isEqualToString:notification])
            continue;
        for (size_t j = 0; j < n; j++)
            if ((*ports)[j] == r->port)
                seen = YES;
        if (seen)
            continue;
        mach_port_t *grown = realloc(*ports, (n + 1) * sizeof(mach_port_t));
        if (grown == NULL)
            break;
        *ports = grown;
        if (mach_port_mod_refs(mach_task_self(), r->port, MACH_PORT_RIGHT_SEND, 1) == KERN_SUCCESS)
            (*ports)[n++] = r->port;
    }
    pthread_mutex_unlock(&gLock);
    return n;
}

/* ---- Coordinates ---- */

static CGFloat mainScreenHeight(void) {
    NSArray *screens = [NSScreen screens];
    return [screens count] > 0 ? NSHeight([[screens objectAtIndex:0] frame]) : 0;
}

static NSPoint flipPoint(NSPoint p, CGFloat height) {
    CGFloat screen = mainScreenHeight();
    return screen > 0 ? NSMakePoint(p.x, screen - (p.y + height)) : p;
}

static NSRect flipRect(NSRect r) {
    r.origin = flipPoint(r.origin, r.size.height);
    return r;
}

/* ---- Values on the wire ---- */

static void putObject(axw_buf_t *b, id v, int depth);

static void putNSString(axw_buf_t *b, NSString *s) {
    const char *bytes = [s UTF8String];
    if (bytes == NULL)
        bytes = "";
    axw_put_string(b, bytes, strlen(bytes));
}

static void putObject(axw_buf_t *b, id v, int depth) {
    if (depth > AXW_MAX_DEPTH) {
        b->failed = 1;
        return;
    }
    if (v == nil || v == [NSNull null]) {
        axw_put_tag(b, 'N');
    } else if ([v isKindOfClass:[NSString class]]) {
        putNSString(b, v);
    } else if ([v isKindOfClass:[NSAttributedString class]]) {
        axw_put_tag(b, 'Q');
        putNSString(b, [v string]);
        axw_put_u32(b, 0);
    } else if ([v isKindOfClass:[NSNumber class]]) {
        const char *type = [v objCType];
        if (type[0] == 'B' || (type[0] == 'c' && ([v intValue] == 0 || [v intValue] == 1))) {
            uint8_t flag = [v boolValue] ? 1 : 0;
            axw_put_tag(b, 'B');
            axw_put(b, &flag, 1);
        } else if (type[0] == 'f' || type[0] == 'd') {
            axw_put_tag(b, 'D');
            axw_put_f64(b, [v doubleValue]);
        } else {
            axw_put_tag(b, 'I');
            axw_put_i64(b, [v longLongValue]);
        }
    } else if ([v isKindOfClass:[NSValue class]]) {
        const char *type = [v objCType];
        if (strcmp(type, @encode(NSPoint)) == 0) {
            NSPoint p = [v pointValue];
            axw_put_tag(b, 'P'); axw_put_f64(b, p.x); axw_put_f64(b, p.y);
        } else if (strcmp(type, @encode(NSSize)) == 0) {
            NSSize s = [v sizeValue];
            axw_put_tag(b, 'Z'); axw_put_f64(b, s.width); axw_put_f64(b, s.height);
        } else if (strcmp(type, @encode(NSRect)) == 0) {
            NSRect r = [v rectValue];
            axw_put_tag(b, 'R');
            axw_put_f64(b, r.origin.x); axw_put_f64(b, r.origin.y);
            axw_put_f64(b, r.size.width); axw_put_f64(b, r.size.height);
        } else if (strcmp(type, @encode(NSRange)) == 0) {
            NSRange g = [v rangeValue];
            axw_put_tag(b, 'G'); axw_put_i64(b, (int64_t)g.location); axw_put_i64(b, (int64_t)g.length);
        } else
            axw_put_tag(b, 'N');
    } else if ([v isKindOfClass:[NSArray class]]) {
        axw_put_tag(b, 'A');
        axw_put_u32(b, (uint32_t)[v count]);
        for (id item in v)
            putObject(b, item, depth + 1);
    } else if ([v isKindOfClass:[NSDictionary class]]) {
        NSMutableArray *keys = [NSMutableArray array];
        for (id key in v)
            if ([key isKindOfClass:[NSString class]])
                [keys addObject:key];
        axw_put_tag(b, 'M');
        axw_put_u32(b, (uint32_t)[keys count]);
        for (NSString *key in keys) {
            putNSString(b, key);
            putObject(b, [v objectForKey:key], depth + 1);
        }
    } else if ([v isKindOfClass:[NSURL class]]) {
        axw_put_tag(b, 'U');
        putNSString(b, [v absoluteString]);
    } else if ([v isKindOfClass:[NSData class]]) {
        axw_put_tag(b, 'T');
        axw_put_u32(b, (uint32_t)[v length]);
        axw_put(b, [v bytes], [v length]);
    } else {
        /* Any other object is an element. */
        axw_put_element(b, gPid, tokenOf(v));
    }
}

static NSString *getNSString(axw_reader_t *r) {
    uint32_t n;
    const char *bytes = axw_get_string(r, &n);
    if (bytes == NULL)
        return nil;
    return [[[NSString alloc] initWithBytes:bytes length:n encoding:NSUTF8StringEncoding] autorelease];
}

/* A value, autoreleased; nil for 'N' or a malformed payload (r->failed). */
static id getObject(axw_reader_t *r, int depth) {
    char tag = axw_get_tag(r);

    if (depth > AXW_MAX_DEPTH)
        r->failed = 1;
    if (r->failed)
        return nil;
    switch (tag) {
    case 'N':
        return nil;
    case 'S':
        r->p--;
        return getNSString(r);
    case 'I':
        return [NSNumber numberWithLongLong:axw_get_i64(r)];
    case 'D':
        return [NSNumber numberWithDouble:axw_get_f64(r)];
    case 'B': {
        uint8_t flag = 0;
        axw_get(r, &flag, 1);
        return [NSNumber numberWithBool:flag != 0];
    }
    case 'P': {
        double x = axw_get_f64(r), y = axw_get_f64(r);
        return [NSValue valueWithPoint:NSMakePoint(x, y)];
    }
    case 'Z': {
        double w = axw_get_f64(r), h = axw_get_f64(r);
        return [NSValue valueWithSize:NSMakeSize(w, h)];
    }
    case 'R': {
        double x = axw_get_f64(r), y = axw_get_f64(r), w = axw_get_f64(r), h = axw_get_f64(r);
        return [NSValue valueWithRect:NSMakeRect(x, y, w, h)];
    }
    case 'G': {
        int64_t location = axw_get_i64(r), length = axw_get_i64(r);
        if (location < 0 || length < 0) {
            r->failed = 1;
            return nil;
        }
        return [NSValue valueWithRange:NSMakeRange((NSUInteger)location, (NSUInteger)length)];
    }
    case 'X':
        return [NSNumber numberWithInt:axw_get_i32(r)];
    case 'E': {
        int32_t pid = axw_get_i32(r);
        uint64_t token = axw_get_u64(r);
        return pid == gPid ? objectOf(token) : nil;
    }
    case 'A': {
        uint32_t n = axw_get_u32(r);
        NSMutableArray *a = [NSMutableArray array];
        for (uint32_t i = 0; i < n && !r->failed; i++) {
            id item = getObject(r, depth + 1);
            [a addObject:item != nil ? item : [NSNull null]];
        }
        return a;
    }
    case 'M': {
        uint32_t n = axw_get_u32(r);
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (uint32_t i = 0; i < n && !r->failed; i++) {
            NSString *key = getNSString(r);
            id value = getObject(r, depth + 1);
            if (key != nil && value != nil)
                [d setObject:value forKey:key];
        }
        return d;
    }
    case 'U': {
        NSString *s = getNSString(r);
        return s != nil ? [NSURL URLWithString:s] : nil;
    }
    case 'T': {
        uint32_t n = axw_get_u32(r);
        const uint8_t *bytes = axw_get_bytes(r, n);
        return bytes != NULL ? [NSData dataWithBytes:bytes length:n] : nil;
    }
    case 'Q': {
        NSString *s = getNSString(r);
        uint32_t runs = axw_get_u32(r);
        for (uint32_t i = 0; i < runs && !r->failed; i++) {
            axw_get_i64(r);
            axw_get_i64(r);
            /* The runs' attributes are read past: the string is kept. */
            if (axw_peek_tag(r) != 'M') {
                r->failed = 1;
                break;
            }
            getObject(r, depth + 1);
        }
        return s != nil ? [[[NSAttributedString alloc] initWithString:s] autorelease] : nil;
    }
    default:
        r->failed = 1;
        return nil;
    }
}

/* ---- Answers ---- */

/* What a password field does not give. */
static BOOL deniedForSecure(NSString *attribute) {
    static NSSet *denied;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        denied = [[NSSet alloc] initWithObjects:NSAccessibilityValueAttribute, NSAccessibilitySelectedTextAttribute,
                  NSAccessibilityNumberOfCharactersAttribute, NSAccessibilityStringForRangeParameterizedAttribute,
                  NSAccessibilityAttributedStringForRangeParameterizedAttribute,
                  NSAccessibilityRTFForRangeParameterizedAttribute, NSAccessibilityVisibleCharacterRangeAttribute,
                  NSAccessibilitySelectedTextRangeAttribute, NSAccessibilitySelectedTextRangesAttribute, nil];
    });
    return [denied containsObject:attribute];
}

static id unignored(id element) {
    if (element == nil || !NSAccessibilityMinkarIsIgnored(element))
        return element;
    return NSAccessibilityMinkarUnignoredParent(element);
}

static int32_t copyValue(id element, NSString *attribute, id *value) {
    id v;

    *value = nil;
    if (attribute == nil)
        return kAXErrorIllegalArgument;
    if (deniedForSecure(attribute) && NSAccessibilityMinkarIsSecure(element))
        return kAXErrorNoValue;
    if ([attribute isEqualToString:NSAccessibilityChildrenAttribute])
        v = NSAccessibilityMinkarUnignoredChildren(element);
    else if ([attribute isEqualToString:NSAccessibilityVisibleChildrenAttribute]) {
        v = [element accessibilityAttributeValue:attribute];
        if ([v isKindOfClass:[NSArray class]])
            v = NSAccessibilityUnignoredChildren(v);
    } else if ([attribute isEqualToString:NSAccessibilityParentAttribute])
        v = NSAccessibilityMinkarUnignoredParent(element);
    else
        v = [element accessibilityAttributeValue:attribute];

    if ([attribute isEqualToString:NSAccessibilityPositionAttribute] && [v isKindOfClass:[NSValue class]] &&
        strcmp([v objCType], @encode(NSPoint)) == 0) {
        NSValue *size = [element accessibilityAttributeValue:NSAccessibilitySizeAttribute];
        CGFloat height = ([size isKindOfClass:[NSValue class]] && strcmp([size objCType], @encode(NSSize)) == 0) ?
                         [size sizeValue].height : 0;
        v = [NSValue valueWithPoint:flipPoint([v pointValue], height)];
    } else if ([attribute isEqualToString:NSAccessibilityFocusedUIElementAttribute] ||
               [attribute isEqualToString:NSAccessibilityTitleUIElementAttribute])
        v = unignored(v);

    if (v == nil)
        return [[element accessibilityAttributeNames] containsObject:attribute] ? kAXErrorNoValue
                                                                                 : kAXErrorAttributeUnsupported;
    *value = v;
    return kAXErrorSuccess;
}

static int32_t setValue(id element, NSString *attribute, id value) {
    if (attribute == nil || value == nil)
        return kAXErrorIllegalArgument;
    if (![[element accessibilityAttributeNames] containsObject:attribute] ||
        ![element accessibilityIsAttributeSettable:attribute])
        return kAXErrorAttributeUnsupported;
    if ([attribute isEqualToString:NSAccessibilityPositionAttribute]) {
        NSRect frame = [element accessibilityFrame];
        if (![value isKindOfClass:[NSValue class]] || strcmp([value objCType], @encode(NSPoint)) != 0)
            return kAXErrorIllegalArgument;
        /* Top-left in, bottom-left for AppKit. */
        value = [NSValue valueWithPoint:flipPoint([value pointValue], NSHeight(frame))];
    }
    [element accessibilitySetValue:value forAttribute:attribute];
    return kAXErrorSuccess;
}

static int32_t copyParameterized(id element, NSString *attribute, id parameter, id *value) {
    id v;

    *value = nil;
    if (attribute == nil || parameter == nil)
        return kAXErrorIllegalArgument;
    if (deniedForSecure(attribute) && NSAccessibilityMinkarIsSecure(element))
        return kAXErrorNoValue;
    if (![[element accessibilityParameterizedAttributeNames] containsObject:attribute])
        return kAXErrorParameterizedAttributeUnsupported;
    if ([attribute isEqualToString:NSAccessibilityRangeForPositionParameterizedAttribute] &&
        [parameter isKindOfClass:[NSValue class]] && strcmp([parameter objCType], @encode(NSPoint)) == 0)
        parameter = [NSValue valueWithPoint:flipPoint([parameter pointValue], 0)];
    v = [element accessibilityAttributeValue:attribute forParameter:parameter];
    if ([attribute isEqualToString:NSAccessibilityBoundsForRangeParameterizedAttribute] &&
        [v isKindOfClass:[NSValue class]] && strcmp([v objCType], @encode(NSRect)) == 0)
        v = [NSValue valueWithRect:flipRect([v rectValue])];
    if (v == nil)
        return kAXErrorNoValue;
    *value = v;
    return kAXErrorSuccess;
}

/* Whether the object's class has its own method, not NSObject's default. */
static BOOL overrides(id object, SEL selector) {
    return class_getMethodImplementation(object_getClass(object), selector) !=
           class_getMethodImplementation([NSObject class], selector);
}

/* The element under a point of the top-left space: the front window there,
   its deepest view, the view's own answer if it has one, and the first
   element that is not ignored. */
static id elementAtPoint(double x, double y) {
    NSPoint point = NSMakePoint(x, mainScreenHeight() - y);
    NSMutableArray *windows = [NSMutableArray arrayWithArray:[NSApp orderedWindows]];

    for (NSWindow *window in [NSApp windows])
        if (![windows containsObject:window])
            [windows addObject:window];
    for (NSWindow *window in windows) {
        NSView *content, *container, *hit;
        NSPoint inWindow;
        id element;

        if (![window isVisible] || !NSPointInRect(point, [window frame]))
            continue;
        inWindow = [window convertScreenToBase:point];
        content = [window contentView];
        container = [content superview];
        hit = [content hitTest:container != nil ? [container convertPoint:inWindow fromView:nil] : inWindow];
        element = hit != nil ? (id)hit : (id)window;
        if (overrides(element, @selector(accessibilityHitTest:))) {
            id deeper = [element accessibilityHitTest:point];
            if (deeper != nil)
                element = deeper;
        } else if ([element isKindOfClass:[NSControl class]] && [(NSControl *)element cell] != nil)
            element = [(NSControl *)element cell];
        element = unignored(element);
        return element != nil ? element : window;
    }
    return nil;
}

static NSArray *namesOrEmpty(NSArray *names) {
    return [names isKindOfClass:[NSArray class]] ? names : [NSArray array];
}

/* One request about an element; see axw_server_fn in AXWire.h. */
static int32_t serve(uint32_t op, uint64_t token, const void *in, size_t inLength, mach_port_t port, uint64_t owner,
                     void **out, size_t *outLength) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    axw_reader_t r;
    axw_buf_t b = { 0 };
    int32_t status = kAXErrorSuccess;
    id element = objectOf(token), value = nil;
    NSString *name = nil;

    *out = NULL;
    *outLength = 0;
    axw_reader_init(&r, in, inLength);
    @try {
        if (element == nil)
            status = kAXErrorInvalidUIElement;
        else switch (op) {
        case AXW_OP_ATTRIBUTE_NAMES:
            putObject(&b, namesOrEmpty([element accessibilityAttributeNames]), 0);
            break;
        case AXW_OP_ATTRIBUTE_VALUE:
            name = getNSString(&r);
            if ((status = copyValue(element, name, &value)) == kAXErrorSuccess)
                putObject(&b, value, 0);
            break;
        case AXW_OP_ATTRIBUTE_COUNT:
            name = getNSString(&r);
            if ((status = copyValue(element, name, &value)) == kAXErrorSuccess) {
                if ([value isKindOfClass:[NSArray class]]) {
                    axw_put_tag(&b, 'I');
                    axw_put_i64(&b, (int64_t)[value count]);
                } else
                    status = kAXErrorIllegalArgument;
            }
            break;
        case AXW_OP_ATTRIBUTE_VALUES: {
            int64_t index, maximum;
            name = getNSString(&r);
            axw_get_tag(&r);
            index = axw_get_i64(&r);
            axw_get_tag(&r);
            maximum = axw_get_i64(&r);
            if (r.failed || index < 0 || maximum < 0)
                status = kAXErrorIllegalArgument;
            else if ((status = copyValue(element, name, &value)) == kAXErrorSuccess) {
                if (![value isKindOfClass:[NSArray class]] || (NSUInteger)index > [value count])
                    status = kAXErrorIllegalArgument;
                else {
                    NSUInteger count = MIN((NSUInteger)maximum, [value count] - (NSUInteger)index);
                    putObject(&b, [value subarrayWithRange:NSMakeRange((NSUInteger)index, count)], 0);
                }
            }
            break;
        }
        case AXW_OP_ATTRIBUTE_SETTABLE: {
            uint8_t flag;
            name = getNSString(&r);
            if (name == nil) {
                status = kAXErrorIllegalArgument;
                break;
            }
            if (![[element accessibilityAttributeNames] containsObject:name]) {
                status = kAXErrorAttributeUnsupported;
                break;
            }
            flag = [element accessibilityIsAttributeSettable:name] ? 1 : 0;
            axw_put_tag(&b, 'B');
            axw_put(&b, &flag, 1);
            break;
        }
        case AXW_OP_SET_ATTRIBUTE:
            name = getNSString(&r);
            value = getObject(&r, 0);
            status = r.failed ? kAXErrorIllegalArgument :
                _NSUserInputOnly() ? kAXErrorCannotComplete : setValue(element, name, value);
            break;
        case AXW_OP_PARAMETERIZED_NAMES:
            putObject(&b, namesOrEmpty([element accessibilityParameterizedAttributeNames]), 0);
            break;
        case AXW_OP_PARAMETERIZED_VALUE: {
            id parameter;
            name = getNSString(&r);
            parameter = getObject(&r, 0);
            if (r.failed)
                status = kAXErrorIllegalArgument;
            else if ((status = copyParameterized(element, name, parameter, &value)) == kAXErrorSuccess)
                putObject(&b, value, 0);
            break;
        }
        case AXW_OP_ACTION_NAMES:
            putObject(&b, namesOrEmpty([element accessibilityActionNames]), 0);
            break;
        case AXW_OP_ACTION_DESCRIPTION:
            name = getNSString(&r);
            if (name == nil || ![[element accessibilityActionNames] containsObject:name])
                status = kAXErrorActionUnsupported;
            else {
                value = [element accessibilityActionDescription:name];
                putObject(&b, value != nil ? value : NSAccessibilityActionDescription(name), 0);
            }
            break;
        case AXW_OP_PERFORM_ACTION:
            name = getNSString(&r);
            if (name == nil || ![[element accessibilityActionNames] containsObject:name])
                status = kAXErrorActionUnsupported;
            else if (_NSUserInputOnly())
                status = kAXErrorCannotComplete;   /* the user's to do */
            else {
                /* Done on the next turn of the run loop, after the answer:
                   an action that runs a modal panel does not keep the
                   client waiting. */
                CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
                    @try {
                        [element accessibilityPerformAction:name];
                    } @catch (id exception) {
                        NSLog(@"accessibility: %@ raised %@", name, exception);
                    }
                });
                CFRunLoopWakeUp(CFRunLoopGetMain());
            }
            break;
        case AXW_OP_ELEMENT_AT_POSITION: {
            double x, y;
            axw_get_tag(&r);
            x = axw_get_f64(&r);
            axw_get_tag(&r);
            y = axw_get_f64(&r);
            if (r.failed)
                status = kAXErrorIllegalArgument;
            else if ((value = elementAtPoint(x, y)) == nil)
                status = kAXErrorNoValue;
            else
                putObject(&b, value, 0);
            break;
        }
        case AXW_OP_ADD_NOTIFICATION:
            name = getNSString(&r);
            if (name == nil || !MACH_PORT_VALID(port))
                status = kAXErrorIllegalArgument;
            else {
                status = addRegistration(token, name, port, owner);
                port = MACH_PORT_NULL;
            }
            break;
        case AXW_OP_REMOVE_NOTIFICATION:
            name = getNSString(&r);
            if (name == nil || !MACH_PORT_VALID(port))
                status = kAXErrorIllegalArgument;
            else {
                status = removeRegistration(token, name, port);
                port = MACH_PORT_NULL;
            }
            break;
        default:
            status = kAXErrorIllegalArgument;
            break;
        }
    } @catch (id exception) {
        NSLog(@"accessibility: a request about %@ raised %@", element, exception);
        status = kAXErrorFailure;
    }
    if (MACH_PORT_VALID(port))
        mach_port_deallocate(mach_task_self(), port);
    if (b.failed && status == kAXErrorSuccess)
        status = kAXErrorFailure;
    if (status == kAXErrorSuccess && b.length > 0) {
        *out = b.bytes;
        *outLength = b.length;
    } else
        axw_buf_free(&b);
    [pool release];
    return status;
}

/* ---- Notifications ---- */

static void sendNotices(mach_port_t *ports, size_t count, uint64_t token, const axw_buf_t *b) {
    for (size_t i = 0; i < count; i++) {
        uint32_t size;
        void *data = axw_payload(b, &size);
        axw_msg_t m;
        axw_msg_init(&m, AXW_OP_NOTIFY, ports[i], MACH_MSG_TYPE_MOVE_SEND, MACH_PORT_NULL, 0, MACH_PORT_NULL, 0,
                     data, size, 1);
        m.pid = gPid;
        m.token = token;
        /* Never waits: an observer that does not read loses the notice. */
        axw_send(&m, 0);
    }
}

void NSAccessibilityServerPost(id element, NSString *notification, NSDictionary *userInfo) {
    NSAutoreleasePool *pool;
    mach_port_t *ports;
    size_t count;
    uint64_t token;
    axw_buf_t b = { 0 };

    if (!NSAccessibilityServerListening() || element == nil || notification == nil || gObjects == NULL)
        return;
    pool = [[NSAutoreleasePool alloc] init];
    token = tokenOf(element);
    count = matchingPorts(token, notification, &ports);
    if (count > 0) {
        putNSString(&b, notification);
        axw_put_element(&b, gPid, token);
        @try {
            putObject(&b, NSAccessibilityMinkarIsSecure(element) ? nil : userInfo, 0);
        } @catch (id exception) {
            b.failed = 1;
        }
        if (b.failed)
            for (size_t i = 0; i < count; i++)
                mach_port_deallocate(mach_task_self(), ports[i]);
        else
            sendNotices(ports, count, token, &b);
    }
    axw_buf_free(&b);
    free(ports);
    [pool release];
}

/* Its token is forgotten; its observers are told and their registrations
   on it go. Called when the element is freed (or a window closes), on
   whichever thread that is. */
static void elementGone(uint64_t token) {
    mach_port_t *ports = NULL;
    size_t count = 0;
    BOOL known;

    pthread_mutex_lock(&gLock);
    known = gObjects != NULL && CFDictionaryContainsKey(gObjects, (const void *)(uintptr_t)token);
    if (known)
        CFDictionaryRemoveValue(gObjects, (const void *)(uintptr_t)token);
    pthread_mutex_unlock(&gLock);
    if (!known || !NSAccessibilityServerListening())
        return;
    count = matchingPorts(token, NSAccessibilityUIElementDestroyedNotification, &ports);
    removeWhere(^BOOL(registration_t *r) { return r->token == token; });
    if (count > 0) {
        axw_buf_t b = { 0 };
        putNSString(&b, NSAccessibilityUIElementDestroyedNotification);
        axw_put_element(&b, gPid, token);
        axw_put_tag(&b, 'N');
        sendNotices(ports, count, token, &b);
        axw_buf_free(&b);
    }
    free(ports);
}

void NSAccessibilityServerCellValueChanged(NSCell *cell) {
    id control;
    if (!NSAccessibilityServerListening())
        return;
    control = [cell controlView];
    if ([control isKindOfClass:[NSControl class]] && [(NSControl *)control cell] == cell)
        NSAccessibilityServerPost(cell, NSAccessibilityValueChangedNotification, nil);
}

void NSAccessibilityServerFocusChanged(NSWindow *window) {
    id focused;
    if (!NSAccessibilityServerListening() || ![window isKeyWindow])
        return;
    focused = NSAccessibilityMinkarFocusedElement();
    NSAccessibilityServerPost(focused != nil ? focused : window, NSAccessibilityFocusedUIElementChangedNotification, nil);
}

/* The notifications AppKit gives by itself, from those it already posts. */
@interface MKAccessibilityNotifier : NSObject
@end

static char gAnnouncedKey;

@implementation MKAccessibilityNotifier

- (void)post:(NSString *)name for:(id)element {
    if (NSAccessibilityServerListening())
        NSAccessibilityServerPost(element, name, nil);
}

- (void)appActivated:(NSNotification *)note { [self post:NSAccessibilityApplicationActivatedNotification for:NSApp]; }
- (void)appDeactivated:(NSNotification *)note { [self post:NSAccessibilityApplicationDeactivatedNotification for:NSApp]; }
- (void)appHidden:(NSNotification *)note { [self post:NSAccessibilityApplicationHiddenNotification for:NSApp]; }
- (void)appShown:(NSNotification *)note { [self post:NSAccessibilityApplicationShownNotification for:NSApp]; }

/* Created: the first time it shows (until it closes). */
- (void)windowOnScreen:(NSNotification *)note {
    NSWindow *window = [note object];
    if (!NSAccessibilityServerListening() || objc_getAssociatedObject(window, &gAnnouncedKey) != nil)
        return;
    objc_setAssociatedObject(window, &gAnnouncedKey, [NSNumber numberWithBool:YES], OBJC_ASSOCIATION_RETAIN);
    NSAccessibilityServerPost(window, NSAccessibilityWindowCreatedNotification, nil);
}

- (void)windowMoved:(NSNotification *)note { [self post:NSAccessibilityWindowMovedNotification for:[note object]]; }
- (void)windowResized:(NSNotification *)note { [self post:NSAccessibilityWindowResizedNotification for:[note object]]; }
- (void)windowMain:(NSNotification *)note { [self post:NSAccessibilityMainWindowChangedNotification for:[note object]]; }
- (void)windowMiniaturized:(NSNotification *)note { [self post:NSAccessibilityWindowMiniaturizedNotification for:[note object]]; }
- (void)windowDeminiaturized:(NSNotification *)note { [self post:NSAccessibilityWindowDeminiaturizedNotification for:[note object]]; }

- (void)windowKey:(NSNotification *)note {
    [self post:NSAccessibilityFocusedWindowChangedNotification for:[note object]];
    NSAccessibilityServerFocusChanged([note object]);
}

/* A closed window is destroyed for its observers. */
- (void)windowClosing:(NSNotification *)note {
    NSWindow *window = [note object];
    objc_setAssociatedObject(window, &gAnnouncedKey, nil, OBJC_ASSOCIATION_RETAIN);
    forgetElement(window);
}

- (void)menuOpened:(NSNotification *)note { [self post:(NSString *)kAXMenuOpenedNotification for:[note object]]; }
- (void)menuClosed:(NSNotification *)note { [self post:(NSString *)kAXMenuClosedNotification for:[note object]]; }

/* A text field's value while it is edited: the control's notification,
   given for its cell. */
- (void)controlTextChanged:(NSNotification *)note {
    id control = [note object];
    if (!NSAccessibilityServerListening())
        return;
    if ([control isKindOfClass:[NSControl class]] && [(NSControl *)control cell] != nil)
        control = [(NSControl *)control cell];
    NSAccessibilityServerPost(control, NSAccessibilityValueChangedNotification, nil);
}

- (void)textChanged:(NSNotification *)note {
    NSText *text = [note object];
    if (!NSAccessibilityServerListening() || ([text isKindOfClass:[NSText class]] && [text isFieldEditor]))
        return;
    NSAccessibilityServerPost(text, NSAccessibilityValueChangedNotification, nil);
}

- (void)selectionChanged:(NSNotification *)note {
    NSText *text = [note object];
    id element = text;
    if (!NSAccessibilityServerListening())
        return;
    if ([text isKindOfClass:[NSText class]] && [text isFieldEditor]) {
        id delegate = [text delegate];
        element = ([delegate isKindOfClass:[NSControl class]] && [(NSControl *)delegate cell] != nil) ?
                  [(NSControl *)delegate cell] : delegate;
    }
    if (element != nil)
        NSAccessibilityServerPost(element, NSAccessibilitySelectedTextChangedNotification, nil);
}

@end

static void observeAppKit(void) {
    static MKAccessibilityNotifier *notifier;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

    notifier = [[MKAccessibilityNotifier alloc] init];
#define OBSERVE(sel, notificationName, sender) \
    [center addObserver:notifier selector:@selector(sel) name:notificationName object:sender]
    OBSERVE(appActivated:, NSApplicationDidBecomeActiveNotification, NSApp);
    OBSERVE(appDeactivated:, NSApplicationDidResignActiveNotification, NSApp);
    OBSERVE(appHidden:, NSApplicationDidHideNotification, NSApp);
    OBSERVE(appShown:, NSApplicationDidUnhideNotification, NSApp);
    OBSERVE(windowOnScreen:, NSWindowDidOrderOnScreenNotification, nil);
    OBSERVE(windowMoved:, NSWindowDidMoveNotification, nil);
    OBSERVE(windowResized:, NSWindowDidResizeNotification, nil);
    OBSERVE(windowMain:, NSWindowDidBecomeMainNotification, nil);
    OBSERVE(windowKey:, NSWindowDidBecomeKeyNotification, nil);
    OBSERVE(windowMiniaturized:, NSWindowDidMiniaturizeNotification, nil);
    OBSERVE(windowDeminiaturized:, NSWindowDidDeminiaturizeNotification, nil);
    OBSERVE(windowClosing:, NSWindowWillCloseNotification, nil);
    OBSERVE(menuOpened:, NSMenuDidBeginTrackingNotification, nil);
    OBSERVE(menuClosed:, NSMenuDidEndTrackingNotification, nil);
    OBSERVE(controlTextChanged:, NSControlTextDidChangeNotification, nil);
    OBSERVE(textChanged:, NSTextDidChangeNotification, nil);
    OBSERVE(selectionChanged:, NSTextViewDidChangeSelectionNotification, nil);
#undef OBSERVE
}

/* ---- The port ---- */

static void registerWithService(void);

static void serviceGone(void) {
    if (gService != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), gService);
        gService = MACH_PORT_NULL;
    }
    /* launchd starts it again: register with the new one. */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        registerWithService();
    });
}

static void serverReceive(CFMachPortRef machPort, void *message, CFIndex size, void *info) {
    mach_msg_header_t *h = message;
    axw_msg_t *m = message;
    void *out = NULL;
    size_t outLength = 0;
    mach_port_t give, reply;
    int32_t status;

    (void)machPort;
    (void)size;
    (void)info;
    if (h->msgh_id == MACH_NOTIFY_DEAD_NAME && h->msgh_size >= sizeof(mach_dead_name_notification_t) -
                                                                sizeof(mach_msg_format_0_trailer_t)) {
        mach_port_t name = ((mach_dead_name_notification_t *)h)->not_port;
        if (name == gService)
            serviceGone();
        else
            removeWhere(^BOOL(registration_t *r) { return r->port == name; });
        /* The notification's own reference to the dead name. */
        mach_port_deallocate(mach_task_self(), name);
        return;
    }
    if (!axw_msg_valid(h, h->msgh_size)) {
        mach_msg_destroy(h);
        return;
    }
    if (m->op == AXW_OP_DROP_OWNER) {
        uint64_t owner = m->owner;
        if (owner != 0)
            removeWhere(^BOOL(registration_t *r) { return r->owner == owner; });
        mach_msg_destroy(h);
        return;
    }
    if (m->op < AXW_OP_FIRST_REQUEST || m->op > AXW_OP_LAST_REQUEST) {
        mach_msg_destroy(h);
        return;
    }
    give = m->port.name;
    m->port.name = MACH_PORT_NULL;
    status = serve(m->op, m->token, m->data.address, m->data.size, give, m->owner, &out, &outLength);
    axw_msg_release_body(m);

    reply = h->msgh_remote_port;
    if (MACH_PORT_VALID(reply)) {
        axw_buf_t answer = { out, outLength, outLength, 0 };
        uint32_t replySize;
        void *data = axw_payload(&answer, &replySize);
        axw_msg_t r;
        axw_msg_init(&r, AXW_OP_REPLY, reply, MACH_MSGH_BITS_REMOTE(h->msgh_bits), MACH_PORT_NULL, 0,
                     MACH_PORT_NULL, 0, data, replySize, 1);
        r.status = status;
        r.pid = gPid;
        axw_send(&r, 0);
    }
    free(out);
}

static void registerWithService(void) {
    mach_port_t service = MACH_PORT_NULL, previous = MACH_PORT_NULL;
    axw_msg_t m;

    if (gService != MACH_PORT_NULL)
        return;
    if (bootstrap_look_up(bootstrap_port, AXW_SERVICE_NAME, &service) != KERN_SUCCESS)
        return;
    axw_msg_init(&m, AXW_OP_REGISTER, service, MACH_MSG_TYPE_COPY_SEND, MACH_PORT_NULL, 0, gPort,
                 MACH_MSG_TYPE_MAKE_SEND, NULL, 0, 0);
    m.pid = gPid;
    if (axw_send(&m, 1000) != MACH_MSG_SUCCESS) {
        mach_port_deallocate(mach_task_self(), service);
        return;
    }
    gService = service;
    if (mach_port_request_notification(mach_task_self(), service, MACH_NOTIFY_DEAD_NAME, 0, gPort,
                                       MACH_MSG_TYPE_MAKE_SEND_ONCE, &previous) == KERN_SUCCESS &&
        previous != MACH_PORT_NULL)
        mach_port_deallocate(mach_task_self(), previous);
}

void NSAccessibilityServerStart(void) {
    static BOOL started;
    mach_port_limits_t limits = { MACH_PORT_QLIMIT_LARGE };
    CFMachPortContext context = { 0 };
    Boolean shouldFree = false;
    CFMachPortRef machPort;
    CFRunLoopSourceRef source;

    if (started)
        return;
    started = YES;
    gPid = getpid();
    gObjects = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &gPort) != KERN_SUCCESS) {
        gPort = MACH_PORT_NULL;
        return;
    }
    mach_port_set_attributes(mach_task_self(), gPort, MACH_PORT_LIMITS_INFO, (mach_port_info_t)&limits,
                             MACH_PORT_LIMITS_INFO_COUNT);
    machPort = CFMachPortCreateWithPort(NULL, gPort, serverReceive, &context, &shouldFree);
    if (machPort == NULL)
        return;
    source = CFMachPortCreateRunLoopSource(NULL, machPort, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    for (NSString *mode in [NSArray arrayWithObjects:NSDefaultRunLoopMode, NSEventTrackingRunLoopMode,
                            NSModalPanelRunLoopMode, nil])
        CFRunLoopAddSource(CFRunLoopGetMain(), source, (CFStringRef)mode);
    minkar_ax_set_local_server(serve);
    observeAppKit();
    registerWithService();
}
