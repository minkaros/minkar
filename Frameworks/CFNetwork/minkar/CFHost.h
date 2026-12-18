/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CFHost: a host by name or by address, resolved to its addresses (each
 * a CFData holding a struct sockaddr) or its names. Without a client the
 * resolution blocks; with one it runs in the background and the client
 * is called on the run loops the host is scheduled on. The values of
 * CFHostInfoType and of the error domains are the APSL CFNetwork's
 * (CFHost.h, Host/CFHost.c).
 */

#ifndef __CFHOST__
#define __CFHOST__

#include <CoreFoundation/CoreFoundation.h>

CF_EXTERN_C_BEGIN

typedef struct __CFHost *CFHostRef;

/* The domain of a resolver error (a getaddrinfo EAI_ code). */
CF_EXPORT const SInt32 kCFStreamErrorDomainNetDB;
CF_EXPORT const SInt32 kCFStreamErrorDomainSystemConfiguration;

typedef enum CFHostInfoType {
    kCFHostAddresses = 0,
    kCFHostNames = 1,
    kCFHostReachability = 2
} CFHostInfoType;

typedef struct CFHostClientContext {
    CFIndex version;
    void *info;
    CFAllocatorRetainCallBack retain;
    CFAllocatorReleaseCallBack release;
    CFAllocatorCopyDescriptionCallBack copyDescription;
} CFHostClientContext;

typedef void (*CFHostClientCallBack)(CFHostRef theHost, CFHostInfoType typeInfo, const CFStreamError *error, void *info);

CF_EXPORT CFTypeID CFHostGetTypeID(void);
CF_EXPORT CFHostRef CFHostCreateWithName(CFAllocatorRef allocator, CFStringRef hostname);
CF_EXPORT CFHostRef CFHostCreateWithAddress(CFAllocatorRef allocator, CFDataRef addr);
CF_EXPORT CFHostRef CFHostCreateCopy(CFAllocatorRef alloc, CFHostRef host);
CF_EXPORT Boolean CFHostStartInfoResolution(CFHostRef theHost, CFHostInfoType info, CFStreamError *error);
CF_EXPORT CFArrayRef CFHostGetAddressing(CFHostRef theHost, Boolean *hasBeenResolved);
CF_EXPORT CFArrayRef CFHostGetNames(CFHostRef theHost, Boolean *hasBeenResolved);
CF_EXPORT CFDataRef CFHostGetReachability(CFHostRef theHost, Boolean *hasBeenResolved);
CF_EXPORT void CFHostCancelInfoResolution(CFHostRef theHost, CFHostInfoType info);
CF_EXPORT Boolean CFHostSetClient(CFHostRef theHost, CFHostClientCallBack clientCB, CFHostClientContext *clientContext);
CF_EXPORT void CFHostScheduleWithRunLoop(CFHostRef theHost, CFRunLoopRef runLoop, CFStringRef runLoopMode);
CF_EXPORT void CFHostUnscheduleFromRunLoop(CFHostRef theHost, CFRunLoopRef runLoop, CFStringRef runLoopMode);

CF_EXTERN_C_END

#endif /* __CFHOST__ */
