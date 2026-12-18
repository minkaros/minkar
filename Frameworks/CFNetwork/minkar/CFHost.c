/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CFHost over getaddrinfo(3) and getnameinfo(3), and SystemConfiguration's
 * reachability (found at run time, as CFProxySupport finds its proxies).
 * A resolution with no client blocks. With a client it runs on a
 * background queue; when it ends, the host's run loop source is signalled
 * and the client is called on the run loops the host is scheduled on.
 */

#include "CFHost.h"
#include <CoreFoundation/CFRuntime.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <errno.h>
#include <netdb.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>

const SInt32 kCFStreamErrorDomainNetDB = 12;
const SInt32 kCFStreamErrorDomainSystemConfiguration = 13;

#define kInfoTypes 3

struct __CFHost {
    CFRuntimeBase base;
    pthread_mutex_t lock;
    CFStringRef name;                 /* made with a name, or NULL */
    CFDataRef address;                /* made with an address, or NULL */
    CFTypeRef info[kInfoTypes];       /* what each resolution found */
    Boolean resolved[kInfoTypes];     /* that resolution ended (also failing) */
    unsigned generation;              /* a cancel or a new resolution ends the old one */
    Boolean resolving;
    CFHostInfoType pendingType;       /* the ended resolution the client is told of */
    CFStreamError pendingError;
    Boolean pending;
    CFHostClientCallBack client;
    CFHostClientContext context;
    CFRunLoopSourceRef source;
    CFMutableArrayRef runLoops;       /* the run loops it is scheduled on, one entry per mode */
};

static void hostFinalize(CFTypeRef cf) {
    struct __CFHost *host = (struct __CFHost *)cf;
    if (host->source != NULL) {
        CFRunLoopSourceInvalidate(host->source);
        CFRelease(host->source);
    }
    if (host->context.info != NULL && host->context.release != NULL)
        host->context.release(host->context.info);
    for (int i = 0; i < kInfoTypes; i++)
        if (host->info[i] != NULL)
            CFRelease(host->info[i]);
    if (host->name != NULL)
        CFRelease(host->name);
    if (host->address != NULL)
        CFRelease(host->address);
    if (host->runLoops != NULL)
        CFRelease(host->runLoops);
    pthread_mutex_destroy(&host->lock);
}

static CFStringRef hostDescription(CFTypeRef cf) {
    const struct __CFHost *host = cf;
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("<CFHost %p>{name = %@, address = %@}"), cf, host->name,
                                    host->address);
}

static const CFRuntimeClass hostClass = { 0, "CFHost", NULL, NULL, hostFinalize, NULL, NULL, NULL, hostDescription };
static CFTypeID sHostTypeID;

CFTypeID CFHostGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sHostTypeID = _CFRuntimeRegisterClass(&hostClass); });
    return sHostTypeID;
}

static void hostPerform(void *info);

static struct __CFHost *hostCreate(CFAllocatorRef allocator) {
    struct __CFHost *host = (struct __CFHost *)_CFRuntimeCreateInstance(
        allocator, CFHostGetTypeID(), sizeof(struct __CFHost) - sizeof(CFRuntimeBase), NULL);
    if (host == NULL)
        return NULL;
    memset((char *)host + sizeof(CFRuntimeBase), 0, sizeof(struct __CFHost) - sizeof(CFRuntimeBase));
    pthread_mutex_init(&host->lock, NULL);
    /* The source does not retain the host: the host owns it. */
    CFRunLoopSourceContext sourceContext = { 0, host, NULL, NULL, NULL, NULL, NULL, NULL, NULL, hostPerform };
    host->source = CFRunLoopSourceCreate(allocator, 0, &sourceContext);
    host->runLoops = CFArrayCreateMutable(allocator, 0, &kCFTypeArrayCallBacks);
    return host;
}

CFHostRef CFHostCreateWithName(CFAllocatorRef allocator, CFStringRef hostname) {
    if (hostname == NULL)
        return NULL;
    struct __CFHost *host = hostCreate(allocator);
    if (host != NULL)
        host->name = CFStringCreateCopy(allocator, hostname);
    return host;
}

CFHostRef CFHostCreateWithAddress(CFAllocatorRef allocator, CFDataRef addr) {
    if (addr == NULL || (size_t)CFDataGetLength(addr) < sizeof(struct sockaddr))
        return NULL;
    struct __CFHost *host = hostCreate(allocator);
    if (host != NULL) {
        host->address = CFDataCreateCopy(allocator, addr);
        /* Its addresses are known: the one it was made with. */
        host->info[kCFHostAddresses] = CFArrayCreate(allocator, (const void **)&host->address, 1, &kCFTypeArrayCallBacks);
        host->resolved[kCFHostAddresses] = true;
    }
    return host;
}

CFHostRef CFHostCreateCopy(CFAllocatorRef alloc, CFHostRef original) {
    if (original == NULL)
        return NULL;
    struct __CFHost *src = (struct __CFHost *)original;
    struct __CFHost *host = hostCreate(alloc);
    if (host == NULL)
        return NULL;
    pthread_mutex_lock(&src->lock);
    if (src->name != NULL)
        host->name = CFRetain(src->name);
    if (src->address != NULL)
        host->address = CFRetain(src->address);
    for (int i = 0; i < kInfoTypes; i++) {
        if (src->info[i] != NULL)
            host->info[i] = CFRetain(src->info[i]);
        host->resolved[i] = src->resolved[i];
    }
    pthread_mutex_unlock(&src->lock);
    return host;
}

/* The C string of a CFString, in a buffer the caller frees. */
static char *copyCString(CFStringRef string) {
    CFIndex size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(string), kCFStringEncodingUTF8) + 1;
    char *buffer = malloc(size);
    if (buffer != NULL && !CFStringGetCString(string, buffer, size, kCFStringEncodingUTF8)) {
        free(buffer);
        buffer = NULL;
    }
    return buffer;
}

/* A name's addresses, each once, IPv4 and IPv6 as the resolver orders them. */
static CFArrayRef resolveAddresses(CFStringRef name, CFStreamError *error) {
    char *cname = copyCString(name);
    if (cname == NULL) {
        error->domain = kCFStreamErrorDomainPOSIX;
        error->error = EINVAL;
        return NULL;
    }
    struct addrinfo hints = { 0 }, *list = NULL;
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    hints.ai_flags = AI_ADDRCONFIG;
    int rc = getaddrinfo(cname, NULL, &hints, &list);
    if (rc == EAI_NONAME || rc == EAI_FAMILY) {
        /* AI_ADDRCONFIG hides a name that only resolves on a loopback-only
           machine; ask once more without it. */
        hints.ai_flags = 0;
        rc = getaddrinfo(cname, NULL, &hints, &list);
    }
    free(cname);
    if (rc != 0) {
        error->domain = (CFStreamErrorDomain)kCFStreamErrorDomainNetDB;
        error->error = rc;
        return NULL;
    }
    CFMutableArrayRef addresses = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (struct addrinfo *ai = list; ai != NULL; ai = ai->ai_next) {
        CFDataRef data = CFDataCreate(NULL, (const UInt8 *)ai->ai_addr, ai->ai_addrlen);
        if (!CFArrayContainsValue(addresses, CFRangeMake(0, CFArrayGetCount(addresses)), data))
            CFArrayAppendValue(addresses, data);
        CFRelease(data);
    }
    freeaddrinfo(list);
    return addresses;
}

/* An address's name (reverse lookup). */
static CFArrayRef resolveNames(CFDataRef address, CFStreamError *error) {
    char name[NI_MAXHOST];
    const struct sockaddr *sa = (const struct sockaddr *)CFDataGetBytePtr(address);
    int rc = getnameinfo(sa, (socklen_t)CFDataGetLength(address), name, sizeof(name), NULL, 0, NI_NAMEREQD);
    if (rc != 0) {
        error->domain = (CFStreamErrorDomain)kCFStreamErrorDomainNetDB;
        error->error = rc;
        return NULL;
    }
    CFStringRef string = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
    CFArrayRef names = CFArrayCreate(NULL, (const void **)&string, 1, &kCFTypeArrayCallBacks);
    CFRelease(string);
    return names;
}

/* The reachability flags, as a CFData holding the SCNetworkReachabilityFlags. */
typedef const void *(*CreateWithName)(CFAllocatorRef, const char *);
typedef const void *(*CreateWithAddress)(CFAllocatorRef, const struct sockaddr *);
typedef Boolean (*GetFlags)(const void *, uint32_t *);

static CFDataRef resolveReachability(CFStringRef name, CFDataRef address, CFStreamError *error) {
    static void *sc;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sc = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", RTLD_LAZY | RTLD_LOCAL);
    });
    CreateWithName withName = sc != NULL ? (CreateWithName)dlsym(sc, "SCNetworkReachabilityCreateWithName") : NULL;
    CreateWithAddress withAddress = sc != NULL ? (CreateWithAddress)dlsym(sc, "SCNetworkReachabilityCreateWithAddress") : NULL;
    GetFlags getFlags = sc != NULL ? (GetFlags)dlsym(sc, "SCNetworkReachabilityGetFlags") : NULL;
    if (withName == NULL || withAddress == NULL || getFlags == NULL) {
        error->domain = (CFStreamErrorDomain)kCFStreamErrorDomainSystemConfiguration;
        error->error = ENOTSUP;
        return NULL;
    }
    const void *target = NULL;
    if (address != NULL) {
        target = withAddress(NULL, (const struct sockaddr *)CFDataGetBytePtr(address));
    } else {
        char *cname = copyCString(name);
        if (cname != NULL)
            target = withName(NULL, cname);
        free(cname);
    }
    uint32_t flags = 0;
    Boolean ok = target != NULL && getFlags(target, &flags);
    if (target != NULL)
        CFRelease(target);
    if (!ok) {
        error->domain = (CFStreamErrorDomain)kCFStreamErrorDomainSystemConfiguration;
        error->error = EHOSTUNREACH;
        return NULL;
    }
    return CFDataCreate(NULL, (const UInt8 *)&flags, sizeof(flags));
}

/* One resolution, on whatever thread; the host's lock is not held. */
static CFTypeRef resolve(CFStringRef name, CFDataRef address, CFHostInfoType type, CFStreamError *error) {
    error->domain = 0;
    error->error = 0;
    switch (type) {
    case kCFHostAddresses:
        return resolveAddresses(name, error);
    case kCFHostNames:
        if (address != NULL)
            return resolveNames(address, error);
        {
            /* A host made with a name: the name of its first address,
               else its own. */
            CFArrayRef addresses = resolveAddresses(name, error);
            CFArrayRef names = NULL;
            if (addresses != NULL && CFArrayGetCount(addresses) > 0)
                names = resolveNames(CFArrayGetValueAtIndex(addresses, 0), error);
            if (addresses != NULL)
                CFRelease(addresses);
            if (names == NULL && addresses != NULL) {
                error->domain = 0;
                error->error = 0;
                names = CFArrayCreate(NULL, (const void **)&name, 1, &kCFTypeArrayCallBacks);
            }
            return names;
        }
    case kCFHostReachability:
        return resolveReachability(name, address, error);
    }
    error->domain = kCFStreamErrorDomainPOSIX;
    error->error = EINVAL;
    return NULL;
}

/* Keeps what a resolution found; the lock is held. */
static void store(struct __CFHost *host, CFHostInfoType type, CFTypeRef value) {
    if (host->info[type] != NULL)
        CFRelease(host->info[type]);
    host->info[type] = value;
    host->resolved[type] = true;
}

Boolean CFHostStartInfoResolution(CFHostRef theHost, CFHostInfoType info, CFStreamError *error) {
    struct __CFHost *host = (struct __CFHost *)theHost;
    CFStreamError ignored;
    if (error == NULL)
        error = &ignored;
    error->domain = 0;
    error->error = 0;
    if (host == NULL || (unsigned)info >= kInfoTypes) {
        error->domain = kCFStreamErrorDomainPOSIX;
        error->error = EINVAL;
        return false;
    }

    pthread_mutex_lock(&host->lock);
    if (host->resolving) {
        pthread_mutex_unlock(&host->lock);
        error->domain = kCFStreamErrorDomainPOSIX;
        error->error = EBUSY;
        return false;
    }
    CFStringRef name = host->name != NULL ? CFRetain(host->name) : NULL;
    CFDataRef address = host->address != NULL ? CFRetain(host->address) : NULL;
    Boolean async = host->client != NULL;
    unsigned generation = ++host->generation;
    host->resolving = async;
    pthread_mutex_unlock(&host->lock);

    if (info == kCFHostAddresses && address != NULL) {
        /* Already known: the address it was made with. */
        if (async) {
            pthread_mutex_lock(&host->lock);
            host->resolving = false;
            host->pendingType = info;
            host->pendingError = *error;
            host->pending = true;
            CFRunLoopSourceSignal(host->source);
            for (CFIndex i = 0; i < CFArrayGetCount(host->runLoops); i += 2)
                CFRunLoopWakeUp((CFRunLoopRef)CFArrayGetValueAtIndex(host->runLoops, i));
            pthread_mutex_unlock(&host->lock);
        }
        if (name != NULL)
            CFRelease(name);
        CFRelease(address);
        return true;
    }

    if (!async) {
        CFTypeRef value = resolve(name, address, info, error);
        pthread_mutex_lock(&host->lock);
        store(host, info, value);
        pthread_mutex_unlock(&host->lock);
        if (name != NULL)
            CFRelease(name);
        if (address != NULL)
            CFRelease(address);
        return value != NULL;
    }

    CFRetain(host);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        CFStreamError found;
        CFTypeRef value = resolve(name, address, info, &found);
        pthread_mutex_lock(&host->lock);
        if (host->generation == generation) {
            store(host, info, value);
            host->resolving = false;
            host->pendingType = info;
            host->pendingError = found;
            host->pending = true;
            CFRunLoopSourceSignal(host->source);
            for (CFIndex i = 0; i < CFArrayGetCount(host->runLoops); i += 2)
                CFRunLoopWakeUp((CFRunLoopRef)CFArrayGetValueAtIndex(host->runLoops, i));
        } else if (value != NULL) {
            CFRelease(value);   /* cancelled meanwhile */
        }
        pthread_mutex_unlock(&host->lock);
        if (name != NULL)
            CFRelease(name);
        if (address != NULL)
            CFRelease(address);
        CFRelease(host);
    });
    return true;
}

/* On a run loop the host is scheduled on: tells the client. */
static void hostPerform(void *info) {
    struct __CFHost *host = info;
    CFRetain(host);
    pthread_mutex_lock(&host->lock);
    Boolean pending = host->pending;
    host->pending = false;
    CFHostInfoType type = host->pendingType;
    CFStreamError error = host->pendingError;
    CFHostClientCallBack client = host->client;
    void *clientInfo = host->context.info;
    pthread_mutex_unlock(&host->lock);
    if (pending && client != NULL)
        client(host, type, &error, clientInfo);
    CFRelease(host);
}

static CFTypeRef getInfo(CFHostRef theHost, CFHostInfoType type, Boolean *hasBeenResolved) {
    struct __CFHost *host = (struct __CFHost *)theHost;
    if (host == NULL) {
        if (hasBeenResolved != NULL)
            *hasBeenResolved = false;
        return NULL;
    }
    pthread_mutex_lock(&host->lock);
    CFTypeRef value = host->info[type];
    Boolean resolved = host->resolved[type];
    pthread_mutex_unlock(&host->lock);
    if (hasBeenResolved != NULL)
        *hasBeenResolved = resolved;
    return value;
}

CFArrayRef CFHostGetAddressing(CFHostRef theHost, Boolean *hasBeenResolved) {
    return getInfo(theHost, kCFHostAddresses, hasBeenResolved);
}

CFArrayRef CFHostGetNames(CFHostRef theHost, Boolean *hasBeenResolved) {
    return getInfo(theHost, kCFHostNames, hasBeenResolved);
}

CFDataRef CFHostGetReachability(CFHostRef theHost, Boolean *hasBeenResolved) {
    return getInfo(theHost, kCFHostReachability, hasBeenResolved);
}

void CFHostCancelInfoResolution(CFHostRef theHost, CFHostInfoType info) {
    struct __CFHost *host = (struct __CFHost *)theHost;
    if (host == NULL)
        return;
    pthread_mutex_lock(&host->lock);
    host->generation++;
    host->resolving = false;
    host->pending = false;
    pthread_mutex_unlock(&host->lock);
}

Boolean CFHostSetClient(CFHostRef theHost, CFHostClientCallBack clientCB, CFHostClientContext *clientContext) {
    struct __CFHost *host = (struct __CFHost *)theHost;
    if (host == NULL || (clientCB != NULL && clientContext == NULL))
        return false;
    void *oldInfo;
    CFAllocatorReleaseCallBack oldRelease;
    pthread_mutex_lock(&host->lock);
    oldInfo = host->context.info;
    oldRelease = host->context.release;
    if (clientCB == NULL) {
        /* No client: whatever was resolving for the old one stops. */
        host->generation++;
        host->resolving = false;
        host->pending = false;
        host->client = NULL;
        memset(&host->context, 0, sizeof(host->context));
    } else {
        host->client = clientCB;
        host->context = *clientContext;
        if (host->context.info != NULL && host->context.retain != NULL)
            host->context.info = (void *)host->context.retain(host->context.info);
    }
    pthread_mutex_unlock(&host->lock);
    if (oldInfo != NULL && oldRelease != NULL)
        oldRelease(oldInfo);
    return true;
}

void CFHostScheduleWithRunLoop(CFHostRef theHost, CFRunLoopRef runLoop, CFStringRef runLoopMode) {
    struct __CFHost *host = (struct __CFHost *)theHost;
    if (host == NULL || runLoop == NULL || runLoopMode == NULL)
        return;
    pthread_mutex_lock(&host->lock);
    CFArrayAppendValue(host->runLoops, runLoop);
    CFArrayAppendValue(host->runLoops, runLoopMode);
    pthread_mutex_unlock(&host->lock);
    CFRunLoopAddSource(runLoop, host->source, runLoopMode);
}

void CFHostUnscheduleFromRunLoop(CFHostRef theHost, CFRunLoopRef runLoop, CFStringRef runLoopMode) {
    struct __CFHost *host = (struct __CFHost *)theHost;
    if (host == NULL || runLoop == NULL || runLoopMode == NULL)
        return;
    pthread_mutex_lock(&host->lock);
    for (CFIndex i = 0; i + 1 < CFArrayGetCount(host->runLoops); i += 2) {
        if (CFArrayGetValueAtIndex(host->runLoops, i) == runLoop &&
            CFEqual(CFArrayGetValueAtIndex(host->runLoops, i + 1), runLoopMode)) {
            CFArrayRemoveValueAtIndex(host->runLoops, i + 1);
            CFArrayRemoveValueAtIndex(host->runLoops, i);
            break;
        }
    }
    pthread_mutex_unlock(&host->lock);
    CFRunLoopRemoveSource(runLoop, host->source, runLoopMode);
}
