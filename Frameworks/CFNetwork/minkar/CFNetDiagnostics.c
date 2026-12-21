/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Network diagnostics (CFNetDiagnostics.h): a diagnosis keeps the URL,
 * host and port of the connection it is about. The interactive diagnosis
 * is the system's assistant, which Minkar does not have yet: asking for it
 * is a noisy stub that fails (kCFNetDiagnosticErr, as documented when the
 * diagnosis cannot be shown), a first step.
 */

#include "CFNetDiagnostics.h"
#include <CoreFoundation/CFRuntime.h>
#include <pthread.h>
#include <minkar/stub.h>

struct __CFNetDiagnostic {
    CFRuntimeBase base;
    CFURLRef url;
    CFStringRef host;
    SInt32 port;            /* -1 when the URL gives none */
};

static void diagnosticFinalize(CFTypeRef cf) {
    struct __CFNetDiagnostic *d = (struct __CFNetDiagnostic *)cf;
    if (d->url != NULL)
        CFRelease(d->url);
    if (d->host != NULL)
        CFRelease(d->host);
}

static CFStringRef diagnosticDescription(CFTypeRef cf) {
    struct __CFNetDiagnostic *d = (struct __CFNetDiagnostic *)cf;
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("<CFNetDiagnostic %p [%@]>"), cf,
                                    d->host != NULL ? d->host : CFSTR(""));
}

static const CFRuntimeClass kDiagnosticClass = {
    0, "CFNetDiagnostic", NULL, NULL, diagnosticFinalize, NULL, NULL, NULL, diagnosticDescription
};

static CFTypeID sDiagnosticTypeID;
static pthread_once_t sDiagnosticOnce = PTHREAD_ONCE_INIT;

static void registerDiagnostic(void) {
    sDiagnosticTypeID = _CFRuntimeRegisterClass(&kDiagnosticClass);
}

CFNetDiagnosticRef CFNetDiagnosticCreateWithURL(CFAllocatorRef alloc, CFURLRef url) {
    if (url == NULL || CFGetTypeID(url) != CFURLGetTypeID())
        return NULL;
    CFStringRef host = CFURLCopyHostName(url);
    if (host == NULL)
        return NULL;
    pthread_once(&sDiagnosticOnce, registerDiagnostic);
    struct __CFNetDiagnostic *d = (struct __CFNetDiagnostic *)_CFRuntimeCreateInstance(
        alloc, sDiagnosticTypeID, sizeof(struct __CFNetDiagnostic) - sizeof(CFRuntimeBase), NULL);
    if (d == NULL) {
        CFRelease(host);
        return NULL;
    }
    d->url = CFURLCopyAbsoluteURL(url);
    d->host = host;
    d->port = CFURLGetPortNumber(url);
    return d;
}

CFNetDiagnosticStatus CFNetDiagnosticDiagnoseProblemInteractively(CFNetDiagnosticRef details) {
    if (details == NULL || CFGetTypeID(details) != sDiagnosticTypeID)
        return kCFNetDiagnosticErr;
    MINKAR_STUB();      /* the system's network diagnosis assistant */
    return kCFNetDiagnosticErr;
}
