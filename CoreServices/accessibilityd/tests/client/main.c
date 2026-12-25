/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ax-client: the client of the accessibility tests (ax-test.sh), with
 * ApplicationServices' public functions only. Each command prints one line
 * per result; a failed call prints "error CALL CODE".
 *
 *   trusted | prompt                 AXIsProcessTrusted(WithOptions)
 *   tree PID                         the hierarchy: role, subrole, title
 *   title PID                        the focused window's title
 *   value PID | secure PID           the text field's value | the password
 *                                    field's text (it must give none)
 *   set PID TEXT                     sets the text field's value
 *   press PID TITLE                  presses the button with that title
 *   center PID TITLE                 the button's center, top-left space
 *   at PID X Y | at-sys X Y          the element at a point
 *   timed PID                        one request with a 1 s timeout
 *   observe PID SECONDS NAME...      the notifications, from the app's
 *                                    element and the text field's
 */

#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static char *cstring(CFTypeRef s) {
    static char buf[1024];
    if (s == NULL || CFGetTypeID(s) != CFStringGetTypeID() ||
        !CFStringGetCString(s, buf, sizeof(buf), kCFStringEncodingUTF8))
        return "-";
    return buf;
}

static CFTypeRef copyAttribute(AXUIElementRef e, CFStringRef name, AXError *error) {
    CFTypeRef v = NULL;
    AXError err = AXUIElementCopyAttributeValue(e, name, &v);
    if (error != NULL)
        *error = err;
    return err == kAXErrorSuccess ? v : NULL;
}

static void printString(const char *label, AXUIElementRef e, CFStringRef name) {
    CFTypeRef v = copyAttribute(e, name, NULL);
    printf(" %s=%s", label, cstring(v));
    if (v != NULL)
        CFRelease(v);
}

static AXUIElementRef app(const char *pid) {
    AXUIElementRef e = AXUIElementCreateApplication((pid_t)atoi(pid));
    AXUIElementSetMessagingTimeout(e, 3.0f);
    return e;
}

static void tree(AXUIElementRef e, int depth) {
    AXError err;
    CFTypeRef children;
    CFTypeRef role;

    if (depth > 12)
        return;
    role = copyAttribute(e, kAXRoleAttribute, &err);
    if (role == NULL) {
        printf("%*serror AXRole %d\n", depth * 2, "", (int)err);
        return;
    }
    printf("%*srole=%s", depth * 2, "", cstring(role));
    CFRelease(role);
    printString("subrole", e, kAXSubroleAttribute);
    printString("title", e, kAXTitleAttribute);
    printf("\n");
    children = copyAttribute(e, kAXChildrenAttribute, NULL);
    if (children != NULL && CFGetTypeID(children) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(children); i++)
            tree((AXUIElementRef)CFArrayGetValueAtIndex(children, i), depth + 1);
    if (children != NULL)
        CFRelease(children);
}

/* The first element under e whose attribute equals the value (retained). */
static AXUIElementRef find(AXUIElementRef e, CFStringRef attribute, CFStringRef value, int depth) {
    CFTypeRef v, children;
    AXUIElementRef found = NULL;

    if (depth > 12)
        return NULL;
    v = copyAttribute(e, attribute, NULL);
    if (v != NULL) {
        Boolean equal = CFEqual(v, value);
        CFRelease(v);
        if (equal)
            return (AXUIElementRef)CFRetain(e);
    }
    children = copyAttribute(e, kAXChildrenAttribute, NULL);
    if (children != NULL && CFGetTypeID(children) == CFArrayGetTypeID())
        for (CFIndex i = 0; found == NULL && i < CFArrayGetCount(children); i++)
            found = find((AXUIElementRef)CFArrayGetValueAtIndex(children, i), attribute, value, depth + 1);
    if (children != NULL)
        CFRelease(children);
    return found;
}

static AXUIElementRef textField(AXUIElementRef a) {
    /* The first AXTextField that is not the password field. */
    AXUIElementRef f = find(a, kAXRoleAttribute, kAXTextFieldRole, 0);
    CFTypeRef subrole = f != NULL ? copyAttribute(f, kAXSubroleAttribute, NULL) : NULL;
    if (subrole != NULL) {
        CFRelease(subrole);
        printf("error find-text-field secure-first\n");
    }
    return f;
}

static CFStringRef str(const char *s) {
    return CFStringCreateWithCString(NULL, s, kCFStringEncodingUTF8);
}

static void elementLine(const char *label, AXUIElementRef e) {
    printf("%s", label);
    printString("role", e, kAXRoleAttribute);
    printString("title", e, kAXTitleAttribute);
    printf("\n");
}

static void observed(AXObserverRef observer, AXUIElementRef element, CFStringRef notification, CFDictionaryRef info,
                     void *refcon) {
    printf("notification %s", cstring(notification));
    printString("role", element, kAXRoleAttribute);
    if (info != NULL && CFGetTypeID(info) == CFDictionaryGetTypeID()) {
        CFIndex n = CFDictionaryGetCount(info);
        const void **keys = calloc((size_t)n + 1, sizeof(void *));
        CFDictionaryGetKeysAndValues(info, keys, NULL);
        printf(" info=");
        for (CFIndex i = 0; i < n; i++) {
            CFTypeRef value = CFDictionaryGetValue(info, keys[i]);
            printf("%s%s", i ? "," : "", cstring(keys[i]));
            if (value != NULL && CFGetTypeID(value) == CFStringGetTypeID())
                printf(":%s", cstring(value));
            else if (value != NULL && CFGetTypeID(value) == CFArrayGetTypeID())
                printf(":[%ld]", (long)CFArrayGetCount(value));
        }
        free(keys);
    } else
        printf(" info=none");
    printf("\n");
    fflush(stdout);
}

int main(int argc, char **argv) {
    const char *cmd = argc > 1 ? argv[1] : "";
    AXError err;

    setvbuf(stdout, NULL, _IOLBF, 0);
    if (strcmp(cmd, "trusted") == 0) {
        printf("trusted %s\n", AXIsProcessTrusted() ? "yes" : "no");
    } else if (strcmp(cmd, "prompt") == 0) {
        const void *k = kAXTrustedCheckOptionPrompt, *v = kCFBooleanTrue;
        CFDictionaryRef options = CFDictionaryCreate(NULL, &k, &v, 1, &kCFTypeDictionaryKeyCallBacks,
                                                     &kCFTypeDictionaryValueCallBacks);
        printf("trusted %s\n", AXIsProcessTrustedWithOptions(options) ? "yes" : "no");
    } else if (strcmp(cmd, "tree") == 0 && argc == 3) {
        tree(app(argv[2]), 0);
    } else if (strcmp(cmd, "title") == 0 && argc == 3) {
        CFTypeRef window = copyAttribute(app(argv[2]), kAXFocusedWindowAttribute, &err);
        if (window == NULL)
            printf("error AXFocusedWindow %d\n", (int)err);
        else {
            CFTypeRef title = copyAttribute(window, kAXTitleAttribute, &err);
            if (title == NULL)
                printf("error AXTitle %d\n", (int)err);
            else
                printf("title %s\n", cstring(title));
        }
    } else if (strcmp(cmd, "value") == 0 && argc == 3) {
        AXUIElementRef f = textField(app(argv[2]));
        CFTypeRef v = f != NULL ? copyAttribute(f, kAXValueAttribute, &err) : NULL;
        if (f == NULL)
            printf("error find-text-field\n");
        else if (v == NULL)
            printf("error AXValue %d\n", (int)err);
        else
            printf("value %s\n", cstring(v));
    } else if (strcmp(cmd, "secure") == 0 && argc == 3) {
        AXUIElementRef f = find(app(argv[2]), kAXSubroleAttribute, kAXSecureTextFieldSubrole, 0);
        CFStringRef names[] = { kAXValueAttribute, kAXSelectedTextAttribute, kAXNumberOfCharactersAttribute };
        if (f == NULL) {
            printf("error find-secure-field\n");
            return 0;
        }
        printf("secure found\n");
        for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
            CFTypeRef v = copyAttribute(f, names[i], &err);
            if (v == NULL)
                printf("secure %s error %d\n", cstring(names[i]), (int)err);
            else
                printf("secure %s GAVE %s\n", cstring(names[i]), CFGetTypeID(v) == CFStringGetTypeID() ? cstring(v) : "a value");
        }
        {
            CFRange range = CFRangeMake(0, 3);
            AXValueRef r = AXValueCreate(kAXValueCFRangeType, &range);
            CFTypeRef v = NULL;
            err = AXUIElementCopyParameterizedAttributeValue(f, kAXStringForRangeParameterizedAttribute, r, &v);
            if (err != kAXErrorSuccess)
                printf("secure AXStringForRange error %d\n", (int)err);
            else
                printf("secure AXStringForRange GAVE %s\n", cstring(v));
        }
    } else if (strcmp(cmd, "set") == 0 && argc == 4) {
        AXUIElementRef f = textField(app(argv[2]));
        CFStringRef text = str(argv[3]);
        err = f != NULL ? AXUIElementSetAttributeValue(f, kAXValueAttribute, text) : kAXErrorFailure;
        printf(err == kAXErrorSuccess ? "set ok\n" : "error set %d\n", (int)err);
    } else if ((strcmp(cmd, "press") == 0 || strcmp(cmd, "center") == 0) && argc == 4) {
        AXUIElementRef a = app(argv[2]);
        CFStringRef title = str(argv[3]);
        AXUIElementRef b = find(a, kAXTitleAttribute, title, 0);
        if (b == NULL) {
            CFTypeRef probe = copyAttribute(a, kAXRoleAttribute, &err);
            printf("error find-button %d\n", probe != NULL ? 0 : (int)err);
        } else if (strcmp(cmd, "press") == 0) {
            err = AXUIElementPerformAction(b, kAXPressAction);
            printf(err == kAXErrorSuccess ? "press ok\n" : "error press %d\n", (int)err);
        } else {
            CFTypeRef p = copyAttribute(b, kAXPositionAttribute, NULL), s = copyAttribute(b, kAXSizeAttribute, NULL);
            CGPoint point;
            CGSize size;
            if (p == NULL || s == NULL || !AXValueGetValue(p, kAXValueCGPointType, &point) ||
                !AXValueGetValue(s, kAXValueCGSizeType, &size))
                printf("error center\n");
            else
                printf("center %d %d\n", (int)(point.x + size.width / 2), (int)(point.y + size.height / 2));
        }
    } else if (strcmp(cmd, "at") == 0 && argc == 5) {
        AXUIElementRef e = NULL;
        err = AXUIElementCopyElementAtPosition(app(argv[2]), (float)atof(argv[3]), (float)atof(argv[4]), &e);
        if (err != kAXErrorSuccess)
            printf("error at %d\n", (int)err);
        else
            elementLine("at", e);
    } else if (strcmp(cmd, "at-sys") == 0 && argc == 4) {
        AXUIElementRef e = NULL;
        pid_t pid = 0;
        err = AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), (float)atof(argv[2]), (float)atof(argv[3]), &e);
        if (err != kAXErrorSuccess)
            printf("error at-sys %d\n", (int)err);
        else {
            AXUIElementGetPid(e, &pid);
            printf("pid %d\n", (int)pid);
            elementLine("at-sys", e);
        }
    } else if (strcmp(cmd, "timed") == 0 && argc == 3) {
        AXUIElementRef a = AXUIElementCreateApplication((pid_t)atoi(argv[2]));
        struct timespec t0, t1;
        CFTypeRef v = NULL;
        AXUIElementSetMessagingTimeout(a, 1.0f);
        clock_gettime(CLOCK_MONOTONIC, &t0);
        err = AXUIElementCopyAttributeValue(a, kAXRoleAttribute, &v);
        clock_gettime(CLOCK_MONOTONIC, &t1);
        printf("timed error %d ms %ld\n", (int)err,
               (long)((t1.tv_sec - t0.tv_sec) * 1000 + (t1.tv_nsec - t0.tv_nsec) / 1000000));
    } else if (strcmp(cmd, "observe") == 0 && argc >= 5) {
        pid_t pid = (pid_t)atoi(argv[2]);
        AXUIElementRef a = app(argv[2]);
        AXUIElementRef f = textField(a);
        AXObserverRef observer = NULL;
        err = AXObserverCreateWithInfoCallback(pid, observed, &observer);
        if (err != kAXErrorSuccess) {
            printf("error AXObserverCreate %d\n", (int)err);
            return 0;
        }
        for (int i = 4; i < argc; i++) {
            CFStringRef name = str(argv[i]);
            /* The value changes are registered on the field itself (the
               button's, say, must not come); the others on the
               application, which gets them from every element. */
            Boolean onField = f != NULL && CFEqual(name, kAXValueChangedNotification);
            err = AXObserverAddNotification(observer, onField ? f : a, name, NULL);
            if (err != kAXErrorSuccess)
                printf("error AXObserverAddNotification %s %d\n", argv[i], (int)err);
        }
        CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), kCFRunLoopDefaultMode);
        printf("observing\n");
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, atof(argv[3]), false);
        printf("observed\n");
    } else {
        fprintf(stderr, "usage: see the comment at the top of ax-client's main.c\n");
        return 64;
    }
    return 0;
}
