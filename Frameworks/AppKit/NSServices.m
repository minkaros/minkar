/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * Services (the Services menu, NSPerformService), from the public
 * documentation: the Services Implementation Guide, the NSServices keys of
 * the Information Property List Key Reference, and the references of
 * NSApplication, NSResponder, NSServicesMenuRequestor and NSPasteboard.
 *
 * The index: launchservicesd reads NSServices from the applications'
 * Info.plist files (LSSessionCopyServices, LaunchServices interface
 * version 6). Each entry keeps its keys; the daemon adds NSPortName when
 * it is left out (the application's name), NSBundlePath and
 * NSBundleIdentifier.
 *
 * A provider (setServicesProvider:) gets a receive port, served on a
 * thread of its own, and registers it with launchservicesd under each
 * NSPortName its own Info.plist gives (and its name). A request is a Mach
 * message on that port: the NSMessage, the NSUserData and the name of a
 * pasteboard the requestor filled. The provider's
 * <NSMessage>:userData:error: runs on the main thread with that
 * pasteboard; whatever it writes there is the return data, and the error
 * it gives goes back in the reply. The message's layout is Minkar's own:
 * only this file reads and writes it, in both processes, and no binary
 * from outside the tree sees it.
 *
 * Security (the documentation: services run in the user's session):
 * launchservicesd gives a provider's port only to a process of the user
 * that registered it, and a provider answers only requests whose sender
 * (from the message's audit trailer) is its own user.
 *
 * Types: the older pasteboard type names (NSStringPboardType,
 * NSFilenamesPboardType, ...) are taken as the uniform type identifiers
 * NSPasteboard documents for them, and an application's type matches a
 * service's when it is that type or conforms to it. NSFilenamesPboardType
 * and public.file-url are the same type here; the pasteboard gets the one
 * a side lacks before the other reads it.
 *
 * Not done (noisy where called): the Services preferences (which services
 * show, their shortcuts), localized menu item names (ServicesMenu.strings)
 * and NSRequiredContext beyond NSApplicationIdentifier. A sandboxed
 * provider is not refused yet: no documented permission for providing
 * services was at hand to check for.
 */

#import <AppKit/NSApplication.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSResponder.h>
#import <AppKit/NSRunningApplication.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSWorkspace.h>
#import <Foundation/Foundation.h>
#include <CoreFoundation/CoreFoundation.h>
#include <LaunchServices/LSSession.h>
#import <CoreServices/CoreServices.h>
#include <mach/mach.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <string.h>
#include <unistd.h>

#import "NSServices_private.h"

void _NSPasteboardServeInRunLoopMode(CFStringRef mode);

/* ---- The wire (Minkar's own: see above) ---- */

enum {
    kServiceRequestID = 0x4e535251,     /* 'NSRQ' */
    kServiceReplyID = 0x4e535250,       /* 'NSRP' */
};

enum {
    kServicePerformed = 0,
    kServiceFailed = 1,         /* the provider gave an error */
    kServiceNoProvider = 2,     /* nobody provides it under that name */
};

#define kServiceRequestBytes 4096
#define kServiceErrorBytes 2048

typedef struct {
    mach_msg_header_t header;
    uint32_t messageLength;     /* each with its NUL */
    uint32_t userDataLength;
    uint32_t pasteboardLength;
    uint32_t portNameLength;
    char bytes[kServiceRequestBytes];
} ServiceRequest;

typedef struct {
    mach_msg_header_t header;
    int32_t result;
    uint32_t errorLength;
    char error[kServiceErrorBytes];
} ServiceReply;

/* How long a provider that is starting gets to register (iTerm2 does it
   on the main queue after launching), and a request's default timeout
   (NSTimeout, milliseconds, when an entry gives none). */
#define kProviderWaitSeconds 20.0
#define kDefaultTimeoutMilliseconds 30000

/* The run loop mode the main thread waits for a reply in: only the reply
   and this process's pasteboard promises are served there. */
static NSString *const kServiceWaitMode = @"NSServicesRequestWaitMode";

/* ---- Types ---- */

static NSString *canonicalServiceType(NSString *type) {
    static NSDictionary *map;
    if (map == nil)
        map = [[NSDictionary alloc] initWithObjectsAndKeys:
            NSPasteboardTypeString, NSStringPboardType,
            NSPasteboardTypeFileURL, NSFilenamesPboardType,
            NSPasteboardTypeURL, NSURLPboardType,
            NSPasteboardTypeTIFF, NSTIFFPboardType,
            NSPasteboardTypePDF, NSPDFPboardType,
            NSPasteboardTypeRTF, NSRTFPboardType,
            NSPasteboardTypeRTFD, NSRTFDPboardType,
            NSPasteboardTypeHTML, NSHTMLPboardType,
            NSPasteboardTypeTabularText, NSTabularTextPboardType,
            @"com.adobe.encapsulated-postscript", NSPostScriptPboardType,
            nil];
    if (![type isKindOfClass:[NSString class]])
        return nil;
    NSString *uti = [map objectForKey:type];
    return uti != nil ? uti : type;
}

/* Whether an application's type serves where a service wants another:
   the same type, or one that conforms to it. */
static BOOL serviceTypeMatches(NSString *appType, NSString *serviceType) {
    NSString *a = canonicalServiceType(appType), *s = canonicalServiceType(serviceType);
    if (a == nil || s == nil)
        return NO;
    if ([a isEqualToString:s])
        return YES;
    return UTTypeConformsTo((CFStringRef)a, (CFStringRef)s) ? YES : NO;
}

static NSArray *stringList(id value) {
    if ([value isKindOfClass:[NSString class]])
        return [NSArray arrayWithObject:value];
    if (![value isKindOfClass:[NSArray class]])
        return [NSArray array];
    NSMutableArray *list = [NSMutableArray array];
    for (id v in value)
        if ([v isKindOfClass:[NSString class]] && [v length] > 0)
            [list addObject:v];
    return list;
}

/* The application's types (list, as it spells them) that meet one of a
   service's: for sending, an application type that is or conforms to the
   service's; for returning (giving is NO), a service type that is or
   conforms to the application's. */
static NSArray *typesMatchingDirection(NSArray *list, NSArray *wanted, BOOL giving) {
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *t in list)
        for (NSString *w in wanted)
            if (giving ? serviceTypeMatches(t, w) : serviceTypeMatches(w, t)) {
                if (![found containsObject:t])
                    [found addObject:t];
                break;
            }
    return found;
}

static NSArray *typesMatching(NSArray *list, NSArray *wanted) {
    return typesMatchingDirection(list, wanted, YES);
}

static NSArray *returnTypesMatching(NSArray *list, NSArray *wanted) {
    return typesMatchingDirection(list, wanted, NO);
}

/* The file types: NSFilenamesPboardType (a list of paths) and
   public.file-url (one URL) both on the pasteboard when either is. */
static void addEquivalentFileTypes(NSPasteboard *pboard) {
    NSArray *types = [pboard types];
    BOOL hasNames = [types containsObject:NSFilenamesPboardType];
    BOOL hasURL = [types containsObject:NSPasteboardTypeFileURL];

    if (hasNames && !hasURL) {
        id names = [pboard propertyListForType:NSFilenamesPboardType];
        if ([names isKindOfClass:[NSArray class]] && [names count] > 0 &&
            [[names objectAtIndex:0] isKindOfClass:[NSString class]]) {
            NSURL *url = [NSURL fileURLWithPath:[names objectAtIndex:0]];
            [pboard addTypes:[NSArray arrayWithObject:NSPasteboardTypeFileURL] owner:nil];
            [pboard setString:[url absoluteString] forType:NSPasteboardTypeFileURL];
        }
    } else if (hasURL && !hasNames) {
        NSString *string = [pboard stringForType:NSPasteboardTypeFileURL];
        NSURL *url = string != nil ? [NSURL URLWithString:string] : nil;
        if ([url isFileURL] && [url path] != nil) {
            [pboard addTypes:[NSArray arrayWithObject:NSFilenamesPboardType] owner:nil];
            [pboard setPropertyList:[NSArray arrayWithObject:[url path]]
                            forType:NSFilenamesPboardType];
        }
    }
}

/* ---- The index ---- */

static NSArray *sIndex;
static CFAbsoluteTime sIndexTime;

/* The services of the installed applications (launchservicesd's index),
   read again when it is more than two seconds old, or at once (and every
   application read again) when rescan is set. */
static NSArray *servicesIndex(BOOL rescan) {
    @synchronized([NSApplication class]) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (!rescan && sIndex != nil && now - sIndexTime < 2.0)
            return [[sIndex retain] autorelease];
        void *bytes = NULL;
        uint32_t length = 0;
        NSArray *list = nil;
        if (LSSessionCopyServices(rescan, &bytes, &length) == kLSSessionSuccess && bytes != NULL) {
            NSData *data = [NSData dataWithBytesNoCopy:bytes length:length freeWhenDone:YES];
            id plist = [NSPropertyListSerialization propertyListWithData:data options:0
                format:NULL error:NULL];
            if ([plist isKindOfClass:[NSArray class]])
                list = plist;
        } else
            free(bytes);
        [sIndex release];
        sIndex = [(list != nil ? list : [NSArray array]) retain];
        sIndexTime = now;
        return [[sIndex retain] autorelease];
    }
}

NSArray *_NSServicesCopyIndex(BOOL rescan) {
    return [servicesIndex(rescan) retain];
}

static NSString *menuItemPath(NSDictionary *entry) {
    id item = [entry objectForKey:@"NSMenuItem"];
    id title = [item isKindOfClass:[NSDictionary class]] ? [item objectForKey:@"default"] : nil;
    return [title isKindOfClass:[NSString class]] ? title : nil;
}

static NSArray *entrySendTypes(NSDictionary *entry) {
    NSMutableArray *types = [NSMutableArray arrayWithArray:stringList([entry objectForKey:@"NSSendTypes"])];
    /* Files of the types NSSendFileTypes names are sent as files. */
    if ([stringList([entry objectForKey:@"NSSendFileTypes"]) count] > 0 &&
        ![types containsObject:NSPasteboardTypeFileURL])
        [types addObject:NSPasteboardTypeFileURL];
    return types;
}

static NSArray *entryReturnTypes(NSDictionary *entry) {
    return stringList([entry objectForKey:@"NSReturnTypes"]);
}

/* NSRequiredContext, as far as Minkar reads it: NSApplicationIdentifier
   (the service is offered only in those applications). The other
   context keys are not checked: the service is offered. */
static BOOL contextAllows(NSDictionary *entry) {
    id context = [entry objectForKey:@"NSRequiredContext"];
    NSArray *contexts = [context isKindOfClass:[NSArray class]] ? context :
        (context != nil ? [NSArray arrayWithObject:context] : [NSArray array]);
    if ([contexts count] == 0)
        return YES;
    NSString *me = [[NSBundle mainBundle] bundleIdentifier];
    for (id c in contexts) {
        if (![c isKindOfClass:[NSDictionary class]])
            continue;
        NSArray *ids = stringList([c objectForKey:@"NSApplicationIdentifier"]);
        if ([ids count] == 0 || (me != nil && [ids containsObject:me]))
            return YES;
    }
    return NO;
}

/* ---- The requestor's types (registerServicesMenuSendTypes:returnTypes:) ---- */

static NSMutableArray *sSendTypes, *sReturnTypes;

void _NSServicesRegisterTypes(NSArray *sendTypes, NSArray *returnTypes) {
    @synchronized([NSApplication class]) {
        if (sSendTypes == nil) {
            sSendTypes = [[NSMutableArray alloc] init];
            sReturnTypes = [[NSMutableArray alloc] init];
        }
        for (NSString *t in stringList(sendTypes))
            if (![sSendTypes containsObject:t])
                [sSendTypes addObject:t];
        for (NSString *t in stringList(returnTypes))
            if (![sReturnTypes containsObject:t])
                [sReturnTypes addObject:t];
    }
}

static NSArray *registeredSendTypes(void) {
    @synchronized([NSApplication class]) {
        return sSendTypes != nil ? [[sSendTypes copy] autorelease] : [NSArray array];
    }
}

static NSArray *registeredReturnTypes(void) {
    @synchronized([NSApplication class]) {
        return sReturnTypes != nil ? [[sReturnTypes copy] autorelease] : [NSArray array];
    }
}

/* Whether the application's registered types reach a service: a send
   type it takes, or, for a service that takes nothing, a return type it
   gives. */
static BOOL entryApplies(NSDictionary *entry) {
    NSArray *send = entrySendTypes(entry), *ret = entryReturnTypes(entry);
    if (menuItemPath(entry) == nil || !contextAllows(entry))
        return NO;
    if ([send count] > 0)
        return [typesMatching(registeredSendTypes(), send) count] > 0;
    return [ret count] > 0 && [returnTypesMatching(registeredReturnTypes(), ret) count] > 0;
}

/* ---- The requestor ---- */

/* The responder chain's answer for a pair of types: the key window's
   first responder and its chain (which ends at the window and its
   delegate), the main window's when it is another, then the
   application and its delegate. */
static id requestorFor(NSString *send, NSString *ret) {
    NSWindow *key = [NSApp keyWindow], *main = [NSApp mainWindow];
    id requestor = nil;

    if (key != nil) {
        NSResponder *first = [key firstResponder];
        requestor = [(first != nil ? first : (NSResponder *)key)
            validRequestorForSendType:send returnType:ret];
    }
    if (requestor == nil && main != nil && main != key) {
        NSResponder *first = [main firstResponder];
        requestor = [(first != nil ? first : (NSResponder *)main)
            validRequestorForSendType:send returnType:ret];
    }
    if (requestor == nil)
        requestor = [NSApp validRequestorForSendType:send returnType:ret];
    return requestor;
}

/* The first pair of types (the application's spelling) the chain gives a
   requestor for: send types first in the application's order, then the
   return types it would take back (nil when it takes none). */
static id requestorForEntry(NSDictionary *entry, NSString **sendOut, NSString **retOut) {
    NSArray *send = entrySendTypes(entry), *ret = entryReturnTypes(entry);
    NSMutableArray *sends = [NSMutableArray arrayWithArray:typesMatching(registeredSendTypes(), send)];
    NSMutableArray *rets = [NSMutableArray arrayWithArray:returnTypesMatching(registeredReturnTypes(), ret)];

    if ([send count] == 0)
        [sends addObject:[NSNull null]];
    if ([ret count] == 0 || [send count] > 0)
        [rets addObject:[NSNull null]];   /* a requestor that only sends */
    for (id s in sends)
        for (id r in rets) {
            NSString *st = s == [NSNull null] ? nil : s, *rt = r == [NSNull null] ? nil : r;
            if (st == nil && rt == nil)
                continue;
            id requestor = requestorFor(st, rt);
            if (requestor != nil) {
                if (sendOut != NULL)
                    *sendOut = st;
                if (retOut != NULL)
                    *retOut = rt;
                return requestor;
            }
        }
    return nil;
}

/* ---- The provider ---- */

static NSMutableDictionary *sProviders;     /* port name -> provider */
static mach_port_t sServicePort = MACH_PORT_NULL;

static NSString *applicationName(NSDictionary *info) {
    NSString *name = [info objectForKey:@"CFBundleName"];
    if (![name isKindOfClass:[NSString class]] || [name length] == 0)
        name = [info objectForKey:@"CFBundleExecutable"];
    if (![name isKindOfClass:[NSString class]] || [name length] == 0)
        name = [[[[NSBundle mainBundle] bundlePath] lastPathComponent] stringByDeletingPathExtension];
    if ([name length] == 0)
        name = [[NSProcessInfo processInfo] processName];
    return name;
}

/* The names this application's services are asked for by: each
   NSPortName of its own NSServices, and its name (the default). */
static NSArray *ownPortNames(void) {
    NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
    NSMutableArray *names = [NSMutableArray array];
    NSString *name = applicationName(info);

    for (id entry in [[info objectForKey:@"NSServices"] isKindOfClass:[NSArray class]] ?
            [info objectForKey:@"NSServices"] : [NSArray array]) {
        if (![entry isKindOfClass:[NSDictionary class]])
            continue;
        NSString *port = [entry objectForKey:@"NSPortName"];
        if (![port isKindOfClass:[NSString class]] || [port length] == 0)
            port = name;
        if (![names containsObject:port])
            [names addObject:port];
    }
    if (name != nil && ![names containsObject:name])
        [names addObject:name];
    return names;
}

static id providerForPortName(NSString *portName) {
    @synchronized([NSApplication class]) {
        return [[[sProviders objectForKey:portName] retain] autorelease];
    }
}

/* Calls the provider's <message>:userData:error: (on the main thread);
   the error it gives, or nil. *found is NO when nobody provides it. */
static NSString *callProvider(NSString *portName, NSString *message, NSString *userData,
    NSString *pasteboardName, BOOL *found) {
    id provider = providerForPortName(portName);
    SEL sel = NSSelectorFromString([message stringByAppendingString:@":userData:error:"]);
    NSString *error = nil;

    *found = NO;
    if (provider == nil || sel == NULL || ![provider respondsToSelector:sel])
        return [NSString stringWithFormat:@"No provider for the service %@ (%@)", message, portName];
    *found = YES;
    NSPasteboard *pboard = [NSPasteboard pasteboardWithName:pasteboardName];
    @try {
        ((void (*)(id, SEL, NSPasteboard *, NSString *, NSString **))objc_msgSend)(provider, sel,
            pboard, userData, &error);
    } @catch (NSException *exception) {
        error = [NSString stringWithFormat:@"%@: %@", [exception name], [exception reason]];
    }
    if (error != nil && ![error isKindOfClass:[NSString class]])
        error = [error description];
    return error;
}

/* A request handed to the main thread, and its answer. */
@interface NSServicesRequestCall : NSObject {
@public
    NSString *portName, *message, *userData, *pasteboardName, *error;
    BOOL found;
}
@end

@implementation NSServicesRequestCall
-(void)perform {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    error = [callProvider(portName, message, userData, pasteboardName, &found) copy];
    [pool release];
}
-(void)dealloc {
    [portName release];
    [message release];
    [userData release];
    [pasteboardName release];
    [error release];
    [super dealloc];
}
@end

static NSString *requestString(const ServiceRequest *req, uint32_t *offset, uint32_t length,
    uint32_t limit) {
    if (length == 0 || *offset + length > limit || req->bytes[*offset + length - 1] != '\0')
        return nil;
    NSString *s = [NSString stringWithUTF8String:req->bytes + *offset];
    *offset += length;
    return s;
}

static void sendReply(mach_port_t replyPort, int32_t result, NSString *error) {
    ServiceReply reply;
    memset(&reply, 0, sizeof(reply));
    const char *text = error != nil ? [error UTF8String] : "";
    strlcpy(reply.error, text != NULL ? text : "", sizeof(reply.error));
    reply.errorLength = (uint32_t)strlen(reply.error) + 1;
    reply.result = result;
    reply.header.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_MOVE_SEND_ONCE, 0);
    reply.header.msgh_remote_port = replyPort;
    reply.header.msgh_id = kServiceReplyID;
    reply.header.msgh_size = (mach_msg_size_t)((offsetof(ServiceReply, error) + reply.errorLength + 3) & ~3u);
    if (mach_msg(&reply.header, MACH_SEND_MSG | MACH_SEND_TIMEOUT, reply.header.msgh_size, 0,
            MACH_PORT_NULL, 1000, MACH_PORT_NULL) != MACH_MSG_SUCCESS)
        mach_port_deallocate(mach_task_self(), replyPort);
}

/* The provider's thread: receives requests, has the main thread perform
   them, and answers. */
@interface NSServicesProviderThread : NSObject
@end

@implementation NSServicesProviderThread
+(void)serve:(id)unused {
    union {
        ServiceRequest req;
        uint8_t bytes[sizeof(ServiceRequest) + MAX_TRAILER_SIZE];
    } *buf = malloc(sizeof(*buf));
    uid_t me = geteuid();

    for (;;) {
        NSAutoreleasePool *pool = [NSAutoreleasePool new];
        mach_msg_return_t mr = mach_msg(&buf->req.header,
            MACH_RCV_MSG | MACH_RCV_TRAILER_TYPE(MACH_MSG_TRAILER_FORMAT_0) |
            MACH_RCV_TRAILER_ELEMENTS(MACH_RCV_TRAILER_AUDIT), 0, sizeof(*buf), sServicePort,
            MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
        if (mr == MACH_RCV_TOO_LARGE) {
            [pool release];
            continue;
        }
        if (mr != MACH_MSG_SUCCESS) {
            [pool release];
            break;
        }
        mach_msg_header_t *h = &buf->req.header;
        mach_port_t reply = h->msgh_remote_port;
        if (h->msgh_id != kServiceRequestID || MACH_MSGH_BITS_REMOTE(h->msgh_bits) !=
                MACH_MSG_TYPE_MOVE_SEND_ONCE || h->msgh_size < offsetof(ServiceRequest, bytes)) {
            mach_msg_destroy(h);
            [pool release];
            continue;
        }
        mach_msg_audit_trailer_t *trailer = (mach_msg_audit_trailer_t *)
            ((uint8_t *)h + round_msg(h->msgh_size));
        /* The sender's effective user: the token's second word, as
           OpenBSM's audit_token_to_euid reads it (libbsm/bsm_wrappers.c;
           AppKit does not link libbsm). */
        uid_t sender = (uid_t)trailer->msgh_audit.val[1];
        uint32_t limit = h->msgh_size - (uint32_t)offsetof(ServiceRequest, bytes), offset = 0;
        NSString *message = requestString(&buf->req, &offset, buf->req.messageLength, limit);
        /* No user data: a length of 0. */
        NSString *userData = requestString(&buf->req, &offset, buf->req.userDataLength, limit);
        NSString *pasteboardName = requestString(&buf->req, &offset, buf->req.pasteboardLength, limit);
        NSString *portName = requestString(&buf->req, &offset, buf->req.portNameLength, limit);

        if (sender != me) {
            /* Another user's session: never served. */
            sendReply(reply, kServiceNoProvider, @"Services are asked for only from the provider's own session");
        } else if (message == nil || pasteboardName == nil || portName == nil) {
            sendReply(reply, kServiceNoProvider, @"Malformed service request");
        } else {
            NSServicesRequestCall *call = [[NSServicesRequestCall alloc] init];
            call->portName = [portName copy];
            call->message = [message copy];
            call->userData = [userData copy];
            call->pasteboardName = [pasteboardName copy];
            [call performSelectorOnMainThread:@selector(perform) withObject:nil waitUntilDone:YES
                modes:[NSArray arrayWithObjects:NSRunLoopCommonModes, NSDefaultRunLoopMode,
                    NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode, nil]];
            sendReply(reply, !call->found ? kServiceNoProvider :
                (call->error != nil ? kServiceFailed : kServicePerformed), call->error);
            [call release];
        }
        [pool release];
    }
    free(buf);
}
@end

void _NSServicesSetProvider(id provider) {
    NSArray *names = ownPortNames();

    @synchronized([NSApplication class]) {
        if (sProviders == nil)
            sProviders = [[NSMutableDictionary alloc] init];
        for (NSString *name in names) {
            if (provider != nil)
                [sProviders setObject:provider forKey:name];
            else
                [sProviders removeObjectForKey:name];
        }
        if (provider == nil)
            return;
        if (sServicePort == MACH_PORT_NULL) {
            mach_port_t port = MACH_PORT_NULL;
            if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &port) != KERN_SUCCESS)
                return;
            sServicePort = port;
            [NSThread detachNewThreadSelector:@selector(serve:)
                toTarget:[NSServicesProviderThread class] withObject:nil];
        }
    }
    for (NSString *name in names) {
        int r = LSSessionRegisterServicePort([name UTF8String], sServicePort);
        if (r != kLSSessionSuccess)
            NSLog(@"Services: cannot register the provider as \"%@\" (%d)", name, r);
    }
}

/* ---- Performing a service ---- */

@interface NSServicesReplyWait : NSObject {
@public
    BOOL done;
    int32_t result;
    NSString *error;
}
@end

@implementation NSServicesReplyWait
-(void)dealloc {
    [error release];
    [super dealloc];
}
@end

static void takeReply(NSServicesReplyWait *wait, const ServiceReply *reply, mach_msg_size_t size) {
    wait->done = YES;
    if (reply->header.msgh_id != kServiceReplyID || size < offsetof(ServiceReply, error)) {
        wait->result = kServiceNoProvider;
        wait->error = [@"Malformed reply from the provider" retain];
        return;
    }
    wait->result = reply->result;
    uint32_t room = size - (uint32_t)offsetof(ServiceReply, error);
    if (reply->errorLength > 1 && reply->errorLength <= room &&
        reply->error[reply->errorLength - 1] == '\0')
        wait->error = [[NSString alloc] initWithUTF8String:reply->error];
}

static void replyReceived(CFMachPortRef port, void *message, CFIndex size, void *info) {
    takeReply((NSServicesReplyWait *)info, message, (mach_msg_size_t)size);
}

/* Sends a request to a provider's port and waits for the answer, at most
   timeout seconds: on the main thread in a run loop mode of its own (the
   provider may ask this process for promised pasteboard data), elsewhere
   on the reply port. */
static int32_t sendRequest(mach_port_t provider, NSString *portName, NSString *message,
    NSString *userData, NSString *pasteboardName, NSTimeInterval timeout, NSString **error) {
    ServiceRequest req;
    const char *parts[4] = { [message UTF8String], userData != nil ? [userData UTF8String] : NULL,
        [pasteboardName UTF8String], [portName UTF8String] };
    uint32_t lengths[4], offset = 0;

    memset(&req, 0, sizeof(req));
    for (int i = 0; i < 4; i++) {
        if (parts[i] == NULL && i != 1)
            parts[i] = "";
        lengths[i] = parts[i] != NULL ? (uint32_t)strlen(parts[i]) + 1 : 0;
        if (offset + lengths[i] > sizeof(req.bytes)) {
            *error = @"The service request is too long";
            return kServiceNoProvider;
        }
        if (lengths[i] > 0)
            memcpy(req.bytes + offset, parts[i], lengths[i]);
        offset += lengths[i];
    }
    req.messageLength = lengths[0];
    req.userDataLength = lengths[1];
    req.pasteboardLength = lengths[2];
    req.portNameLength = lengths[3];

    mach_port_t replyPort = MACH_PORT_NULL;
    if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &replyPort) != KERN_SUCCESS) {
        *error = @"No reply port";
        return kServiceNoProvider;
    }
    req.header.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, MACH_MSG_TYPE_MAKE_SEND_ONCE);
    req.header.msgh_remote_port = provider;
    req.header.msgh_local_port = replyPort;
    req.header.msgh_id = kServiceRequestID;
    req.header.msgh_size = (mach_msg_size_t)((offsetof(ServiceRequest, bytes) + offset + 3) & ~3u);

    NSServicesReplyWait *wait = [[[NSServicesReplyWait alloc] init] autorelease];
    mach_msg_return_t mr = mach_msg(&req.header, MACH_SEND_MSG | MACH_SEND_TIMEOUT,
        req.header.msgh_size, 0, MACH_PORT_NULL, 5000, MACH_PORT_NULL);
    if (mr != MACH_MSG_SUCCESS) {
        mach_port_mod_refs(mach_task_self(), replyPort, MACH_PORT_RIGHT_RECEIVE, -1);
        *error = [NSString stringWithFormat:@"The provider could not be reached (0x%x)", mr];
        return kServiceNoProvider;
    }

    if ([NSThread isMainThread]) {
        CFMachPortContext context = { 0, wait, NULL, NULL, NULL };
        Boolean shouldFree = false;
        CFMachPortRef port = CFMachPortCreateWithPort(NULL, replyPort, replyReceived, &context,
            &shouldFree);
        if (port != NULL) {
            CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, port, 0);
            CFRunLoopRef loop = CFRunLoopGetCurrent();
            CFRunLoopAddSource(loop, source, (CFStringRef)kServiceWaitMode);
            _NSPasteboardServeInRunLoopMode((CFStringRef)kServiceWaitMode);
            CFAbsoluteTime end = CFAbsoluteTimeGetCurrent() + timeout;
            while (!wait->done) {
                CFTimeInterval left = end - CFAbsoluteTimeGetCurrent();
                if (left <= 0)
                    break;
                CFRunLoopRunInMode((CFStringRef)kServiceWaitMode, left, true);
            }
            CFRunLoopRemoveSource(loop, source, (CFStringRef)kServiceWaitMode);
            CFRelease(source);
            CFMachPortInvalidate(port);
            CFRelease(port);
        }
    }
    if (!wait->done) {
        union {
            ServiceReply reply;
            uint8_t bytes[sizeof(ServiceReply) + MAX_TRAILER_SIZE];
        } buf;
        mach_msg_timeout_t ms = [NSThread isMainThread] ? 0 : (mach_msg_timeout_t)(timeout * 1000);
        if (mach_msg(&buf.reply.header, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, sizeof(buf), replyPort,
                ms, MACH_PORT_NULL) == MACH_MSG_SUCCESS)
            takeReply(wait, &buf.reply, buf.reply.header.msgh_size);
    }
    mach_port_mod_refs(mach_task_self(), replyPort, MACH_PORT_RIGHT_RECEIVE, -1);
    if (!wait->done) {
        *error = @"The service did not answer in time";
        return kServiceNoProvider;
    }
    *error = [[wait->error retain] autorelease];
    return wait->result;
}

/* Runs the main run loop in the wait mode for a while (main thread), or
   sleeps. */
static void noTimer(CFRunLoopTimerRef timer, void *info) {
}

static void waitAWhile(NSTimeInterval seconds) {
    if ([NSThread isMainThread]) {
        _NSPasteboardServeInRunLoopMode((CFStringRef)kServiceWaitMode);
        /* A mode with no source returns at once: a timer keeps it. */
        CFRunLoopTimerRef timer = CFRunLoopTimerCreate(NULL, CFAbsoluteTimeGetCurrent() + seconds,
            0, 0, 0, noTimer, NULL);
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, (CFStringRef)kServiceWaitMode);
        CFRunLoopRunInMode((CFStringRef)kServiceWaitMode, seconds, false);
        CFRunLoopTimerInvalidate(timer);
        CFRelease(timer);
    } else
        usleep((useconds_t)(seconds * 1e6));
}

static BOOL ownsPortName(NSString *portName) {
    return providerForPortName(portName) != nil;
}

/* The provider's port: asked of launchservicesd; when nobody has it, the
   application is launched if it does not run, and asked again until it
   registers (a provider may register a moment after launching). */
static mach_port_t providerPort(NSDictionary *entry, NSString **error) {
    NSString *portName = [entry objectForKey:@"NSPortName"];
    mach_port_t port = MACH_PORT_NULL;

    if (LSSessionCopyServicePort([portName UTF8String], &port) == kLSSessionSuccess)
        return port;
    NSString *path = [entry objectForKey:@"NSBundlePath"];
    NSString *bundleID = [entry objectForKey:@"NSBundleIdentifier"];
    /* Asked of launchservicesd itself: this process's NSRunningApplication
       hears of a terminated app only on its main run loop, which is waiting
       here. */
    BOOL running = NO;
    LSSessionApp *apps = NULL;
    uint32_t count = 0;
    if (LSSessionCopyApps(&apps, &count) == kLSSessionSuccess) {
        for (uint32_t i = 0; i < count && !running; i++) {
            NSString *appID = [NSString stringWithUTF8String:apps[i].bundleIdentifier];
            NSString *appPath = [NSString stringWithUTF8String:apps[i].path];
            running = ([bundleID isKindOfClass:[NSString class]] && [appID isEqualToString:bundleID]) ||
                ([path isKindOfClass:[NSString class]] && [appPath isEqualToString:path]);
        }
        free(apps);
    }
    if (!running && [path isKindOfClass:[NSString class]]) {
        NSError *launchError = nil;
        if ([[NSWorkspace sharedWorkspace] launchApplicationAtURL:[NSURL fileURLWithPath:path]
                options:NSWorkspaceLaunchWithoutActivation | NSWorkspaceLaunchWithoutAddingToRecents
                configuration:[NSDictionary dictionary] error:&launchError] == nil) {
            *error = [NSString stringWithFormat:@"The provider %@ could not be launched: %@", path,
                [launchError localizedDescription]];
            return MACH_PORT_NULL;
        }
    }
    CFAbsoluteTime end = CFAbsoluteTimeGetCurrent() + kProviderWaitSeconds;
    while (CFAbsoluteTimeGetCurrent() < end) {
        waitAWhile(0.1);
        if (LSSessionCopyServicePort([portName UTF8String], &port) == kLSSessionSuccess)
            return port;
    }
    *error = [NSString stringWithFormat:@"The provider \"%@\" did not register its services", portName];
    return MACH_PORT_NULL;
}

/* Performs a service on a pasteboard already filled: YES when the
   provider did it without an error. The error otherwise. */
static BOOL performEntry(NSDictionary *entry, NSPasteboard *pboard, NSString **errorOut) {
    NSString *portName = [entry objectForKey:@"NSPortName"];
    NSString *message = [entry objectForKey:@"NSMessage"];
    id userData = [entry objectForKey:@"NSUserData"];
    NSString *error = nil;
    int32_t result;

    if (![portName isKindOfClass:[NSString class]] || ![message isKindOfClass:[NSString class]]) {
        *errorOut = @"The service has no port or message";
        return NO;
    }
    if (![userData isKindOfClass:[NSString class]])
        userData = nil;
    NSTimeInterval timeout = kDefaultTimeoutMilliseconds / 1000.0;
    id t = [entry objectForKey:@"NSTimeout"];
    if (([t isKindOfClass:[NSString class]] || [t isKindOfClass:[NSNumber class]]) && [t doubleValue] > 0)
        timeout = [t doubleValue] / 1000.0;

    /* The provider reads the files as it names them. */
    if ([entrySendTypes(entry) count] > 0)
        addEquivalentFileTypes(pboard);

    if (ownsPortName(portName)) {
        BOOL found = NO;
        error = callProvider(portName, message, userData, [pboard name], &found);
        result = !found ? kServiceNoProvider : (error != nil ? kServiceFailed : kServicePerformed);
    } else {
        mach_port_t port = providerPort(entry, &error);
        if (port == MACH_PORT_NULL) {
            *errorOut = error;
            return NO;
        }
        result = sendRequest(port, portName, message, userData, [pboard name], timeout, &error);
        mach_port_deallocate(mach_task_self(), port);
    }
    if (result != kServicePerformed) {
        *errorOut = error != nil ? error : @"The service failed";
        return NO;
    }
    if ([entryReturnTypes(entry) count] > 0)
        addEquivalentFileTypes(pboard);
    return YES;
}

static NSDictionary *entryForItemName(NSString *itemName) {
    if (![itemName isKindOfClass:[NSString class]])
        return nil;
    NSArray *index = servicesIndex(NO);
    for (int pass = 0; pass < 2; pass++)
        for (NSDictionary *entry in index) {
            NSString *path = menuItemPath(entry);
            if (path == nil)
                continue;
            if (pass == 0 ? [path isEqualToString:itemName] :
                    [[[path componentsSeparatedByString:@"/"] lastObject] isEqualToString:itemName])
                return entry;
        }
    return nil;
}

BOOL _NSServicesPerform(NSString *itemName, NSPasteboard *pboard) {
    NSDictionary *entry = entryForItemName(itemName);
    NSString *error = nil;

    if (entry == nil || pboard == nil)
        return NO;
    if (!performEntry(entry, pboard, &error)) {
        NSLog(@"NSPerformService(%@): %@", itemName, error);
        return NO;
    }
    return YES;
}

/* ---- The Services menu ---- */

/* An item this file put in the Services menu: its represented object. */
@interface NSServicesMenuEntry : NSObject {
@public
    NSDictionary *entry;    /* nil for a group or the "none" item */
}
@end

@implementation NSServicesMenuEntry
-(void)dealloc {
    [entry release];
    [super dealloc];
}
@end

/* The Services menu items' target: validates and performs. */
@interface NSServicesMenuTarget : NSObject
+(NSServicesMenuTarget *)sharedTarget;
@end

@implementation NSServicesMenuTarget

+(NSServicesMenuTarget *)sharedTarget {
    static NSServicesMenuTarget *target;
    if (target == nil)
        target = [[NSServicesMenuTarget alloc] init];
    return target;
}

-(BOOL)validateMenuItem:(NSMenuItem *)item {
    id marker = [item representedObject];
    if (![marker isKindOfClass:[NSServicesMenuEntry class]] || ((NSServicesMenuEntry *)marker)->entry == nil)
        return NO;
    return requestorForEntry(((NSServicesMenuEntry *)marker)->entry, NULL, NULL) != nil;
}

/* The documented order: the requestor writes its selection, the provider
   runs (launched if needed), and the requestor reads what comes back. */
-(void)_performService:(id)sender {
    id marker = [sender respondsToSelector:@selector(representedObject)] ? [sender representedObject] : nil;
    if (![marker isKindOfClass:[NSServicesMenuEntry class]] || ((NSServicesMenuEntry *)marker)->entry == nil)
        return;
    NSDictionary *entry = ((NSServicesMenuEntry *)marker)->entry;
    NSString *send = nil, *ret = nil, *error = nil;
    id requestor = requestorForEntry(entry, &send, &ret);
    if (requestor == nil)
        return;

    NSPasteboard *pboard = [NSPasteboard pasteboardWithUniqueName];
    if (send != nil) {
        NSArray *types = typesMatching(registeredSendTypes(), entrySendTypes(entry));
        if (![requestor respondsToSelector:@selector(writeSelectionToPasteboard:types:)] ||
            ![requestor writeSelectionToPasteboard:pboard types:types]) {
            [pboard releaseGlobally];
            return;
        }
    }
    if (!performEntry(entry, pboard, &error))
        NSLog(@"Services: %@: %@", menuItemPath(entry), error);
    else if (ret != nil && [requestor respondsToSelector:@selector(readSelectionFromPasteboard:)])
        [requestor readSelectionFromPasteboard:pboard];
    [pboard releaseGlobally];
}

@end

static char servicesSignatureKey;

static NSMenuItem *groupItem(NSMenu *menu, NSString *title) {
    for (NSMenuItem *item in [menu itemArray])
        if ([item hasSubmenu] && [[item title] isEqualToString:title] &&
            [[item representedObject] isKindOfClass:[NSServicesMenuEntry class]])
            return item;
    NSMenuItem *item = [[[NSMenuItem alloc] initWithTitle:title action:NULL keyEquivalent:@""] autorelease];
    [item setRepresentedObject:[[[NSServicesMenuEntry alloc] init] autorelease]];
    [item setSubmenu:[[[NSMenu alloc] initWithTitle:title] autorelease]];
    [menu addItem:item];
    return item;
}

/* Fills the Services menu: the services the application's registered
   types reach, grouped by their NSMenuItem paths ("A/B" is B in the
   submenu A), each enabled when the responder chain gives a requestor
   (NSServicesMenuTarget's validateMenuItem:). Items the application put
   there itself stay. Rebuilt only when the services or the registered
   types changed. */
void _NSServicesMenuUpdate(NSMenu *menu) {
    if (menu == nil || menu != [NSApp servicesMenu])
        return;
    NSArray *index = servicesIndex(NO);
    NSArray *signature = [NSArray arrayWithObjects:index, registeredSendTypes(),
        registeredReturnTypes(), nil];
    if ([objc_getAssociatedObject(menu, &servicesSignatureKey) isEqual:signature])
        return;
    objc_setAssociatedObject(menu, &servicesSignatureKey, signature, OBJC_ASSOCIATION_RETAIN);

    for (NSMenuItem *item in [[[menu itemArray] copy] autorelease])
        if ([[item representedObject] isKindOfClass:[NSServicesMenuEntry class]])
            [menu removeItem:item];

    NSServicesMenuTarget *target = [NSServicesMenuTarget sharedTarget];
    BOOL any = NO;
    for (NSDictionary *entry in index) {
        if (![entry isKindOfClass:[NSDictionary class]] || !entryApplies(entry))
            continue;
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *p in [menuItemPath(entry) componentsSeparatedByString:@"/"]) {
            p = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([p length] > 0)
                [parts addObject:p];
        }
        if ([parts count] == 0)
            continue;
        NSMenu *into = menu;
        for (NSUInteger i = 0; i + 1 < [parts count]; i++)
            into = [groupItem(into, [parts objectAtIndex:i]) submenu];
        NSString *key = @"";
        id keys = [entry objectForKey:@"NSKeyEquivalent"];
        id k = [keys isKindOfClass:[NSDictionary class]] ? [keys objectForKey:@"default"] : nil;
        if ([k isKindOfClass:[NSString class]] && [k length] == 1)
            key = k;
        NSMenuItem *item = [[[NSMenuItem alloc] initWithTitle:[parts lastObject]
            action:@selector(_performService:) keyEquivalent:key] autorelease];
        [item setKeyEquivalentModifierMask:NSCommandKeyMask];
        [item setTarget:target];
        NSServicesMenuEntry *marker = [[[NSServicesMenuEntry alloc] init] autorelease];
        marker->entry = [entry retain];
        [item setRepresentedObject:marker];
        [into addItem:item];
        any = YES;
    }
    if (!any) {
        NSString *none = NSLocalizedStringFromTableInBundle(@"No Services Apply", nil,
            [NSBundle bundleForClass:[NSApplication class]], @"");
        NSMenuItem *item = [[[NSMenuItem alloc] initWithTitle:none action:NULL keyEquivalent:@""] autorelease];
        [item setRepresentedObject:[[[NSServicesMenuEntry alloc] init] autorelease]];
        [item setEnabled:NO];
        [menu addItem:item];
    }
}

BOOL _NSServicesMenuIsServicesMenu(NSMenu *menu) {
    return menu != nil && NSApp != nil && menu == [NSApp servicesMenu];
}

/* ---- NSUpdateDynamicServices ---- */

/* The documentation: services added to the system (an application
   installed, one in ~/Library/Services) are read again. The user's own
   service bundles and applications are registered, then every
   application is read again. */
void _NSServicesUpdateDynamic(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *dir in [NSArray arrayWithObjects:
            [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Services"],
            [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"], nil]) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL]) {
            NSString *ext = [[name pathExtension] lowercaseString];
            if ([ext isEqualToString:@"service"] || [ext isEqualToString:@"app"])
                LSSessionRegister([[dir stringByAppendingPathComponent:name] fileSystemRepresentation]);
        }
    }
    [servicesIndex(YES) self];
    if (NSApp != nil) {
        NSMenu *menu = [NSApp servicesMenu];
        if (menu != nil)
            objc_setAssociatedObject(menu, &servicesSignatureKey, nil, OBJC_ASSOCIATION_RETAIN);
    }
}
