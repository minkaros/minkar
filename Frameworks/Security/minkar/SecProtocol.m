/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The protocol objects of Security that UTM imports (group
 * cr/iina-utm-libs, 19 Dec 2026), from the tree's APSL headers
 * (include/Security/SecProtocolTypes.h, SecProtocolOptions.h,
 * SecProtocolMetadata.h) and their public documentation:
 *
 * - sec_identity_t and sec_certificate_t: OS objects (libdispatch's
 *   OS_object, allocated with _os_object_alloc, as Network's objects
 *   are) that retain the SecIdentityRef or SecCertificateRef they wrap.
 *
 * - sec_protocol_options_t is Network's object (Network/protocols.m). The
 *   setters keep what they are given on it, in an associated object.
 *   Network's TLS layer does not read those settings yet, so a setting
 *   that would change the connection says so with a noisy stub: none is
 *   applied, and none is reported as applied. Checks are never relaxed:
 *   the connection keeps Secure Transport's verification of the peer.
 *
 * - sec_protocol_metadata_t is Network's object too; Network does not
 *   give Security the peer's certificates yet, so
 *   sec_protocol_metadata_access_peer_certificate_chain answers false
 *   (the documentation's "not accessible") and is a noisy stub.
 *
 * Built without ARC: what the objects hold is retained by hand.
 */

#include "Security.h"
#include <Security/SecProtocolOptions.h>
#include <Security/SecProtocolMetadata.h>
#include <Security/SecProtocolTypes.h>
#include <Block.h>
#include <dispatch/dispatch.h>
#include <minkar/stub.h>
#include <objc/runtime.h>
#include <objc/NSObject.h>

/* libdispatch's (exported; declared in its os/object_private.h, not installed). */
extern void *_os_object_alloc(const void *cls, size_t size);

#define SEC_OBJECT_HEADER \
    const void *isa;      \
    int volatile ref_cnt; \
    int volatile xref_cnt

/* ------------------------------------------------ sec_certificate_t */

struct sec_minkar_certificate_s {
    SEC_OBJECT_HEADER;
    SecCertificateRef certificate;
};

@interface OS_minkar_sec_certificate : OS_object <OS_sec_certificate>
@end

@implementation OS_minkar_sec_certificate
- (void)dealloc {
    CFRelease(((struct sec_minkar_certificate_s *)(void *)self)->certificate);
    [super dealloc];
}
@end

sec_certificate_t sec_certificate_create(SecCertificateRef certificate) {
    if (certificate == NULL || CFGetTypeID(certificate) != SecCertificateGetTypeID())
        return NULL;
    struct sec_minkar_certificate_s *c =
        _os_object_alloc((const void *)[OS_minkar_sec_certificate class], sizeof(struct sec_minkar_certificate_s));
    if (c == NULL)
        return NULL;
    c->certificate = (SecCertificateRef)CFRetain(certificate);
    return (sec_certificate_t)(void *)c;
}

SecCertificateRef sec_certificate_copy_ref(sec_certificate_t certificate) {
    if (certificate == nil || ![(id)certificate isKindOfClass:[OS_minkar_sec_certificate class]])
        return NULL;
    return (SecCertificateRef)CFRetain(((struct sec_minkar_certificate_s *)(void *)certificate)->certificate);
}

/* --------------------------------------------------- sec_identity_t */

struct sec_minkar_identity_s {
    SEC_OBJECT_HEADER;
    SecIdentityRef identity;
};

@interface OS_minkar_sec_identity : OS_object <OS_sec_identity>
@end

@implementation OS_minkar_sec_identity
- (void)dealloc {
    CFRelease(((struct sec_minkar_identity_s *)(void *)self)->identity);
    [super dealloc];
}
@end

sec_identity_t sec_identity_create(SecIdentityRef identity) {
    if (identity == NULL || CFGetTypeID(identity) != SecIdentityGetTypeID())
        return NULL;
    struct sec_minkar_identity_s *i =
        _os_object_alloc((const void *)[OS_minkar_sec_identity class], sizeof(struct sec_minkar_identity_s));
    if (i == NULL)
        return NULL;
    i->identity = (SecIdentityRef)CFRetain(identity);
    return (sec_identity_t)(void *)i;
}

/* ------------------------------------------ sec_protocol_options_t */

/* What a program set on a TLS layer's options. Network does not read it
   yet (see above). */
@interface _SecMinkarProtocolSettings : NSObject {
@public
    tls_protocol_version_t minVersion, maxVersion;
    CFMutableArrayRef ciphersuites;     /* of CFNumber */
    CFMutableArrayRef preSharedKeys;    /* of pairs: key, identity (dispatch_data_t) */
    int peerAuthenticationRequired;     /* -1: not set */
    sec_identity_t localIdentity;
    sec_protocol_verify_t verifyBlock;
    dispatch_queue_t verifyQueue;
    sec_protocol_challenge_t challengeBlock;
    dispatch_queue_t challengeQueue;
}
@end

@implementation _SecMinkarProtocolSettings
- (instancetype)init {
    if ((self = [super init]) != nil)
        peerAuthenticationRequired = -1;
    return self;
}

- (void)dealloc {
    if (ciphersuites != NULL)
        CFRelease(ciphersuites);
    if (preSharedKeys != NULL) {
        for (CFIndex i = 0, n = CFArrayGetCount(preSharedKeys); i < n; i++)
            dispatch_release((dispatch_object_t)(void *)CFArrayGetValueAtIndex(preSharedKeys, i));
        CFRelease(preSharedKeys);
    }
    [(id)localIdentity release];
    if (verifyBlock != NULL)
        Block_release(verifyBlock);
    if (verifyQueue != NULL)
        dispatch_release(verifyQueue);
    if (challengeBlock != NULL)
        Block_release(challengeBlock);
    if (challengeQueue != NULL)
        dispatch_release(challengeQueue);
    [super dealloc];
}
@end

static char settingsKey;

static _SecMinkarProtocolSettings *settingsOf(sec_protocol_options_t options) {
    if (options == nil)
        return nil;
    @synchronized((id)options) {
        _SecMinkarProtocolSettings *s = objc_getAssociatedObject((id)options, &settingsKey);
        if (s == nil) {
            s = [[_SecMinkarProtocolSettings alloc] init];
            objc_setAssociatedObject((id)options, &settingsKey, s, OBJC_ASSOCIATION_RETAIN);
            [s release];
        }
        return s;
    }
}

void sec_protocol_options_set_min_tls_protocol_version(sec_protocol_options_t options, tls_protocol_version_t version) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    MINKAR_STUB();
    @synchronized(s) {
        s->minVersion = version;
    }
}

void sec_protocol_options_set_max_tls_protocol_version(sec_protocol_options_t options, tls_protocol_version_t version) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    MINKAR_STUB();
    @synchronized(s) {
        s->maxVersion = version;
    }
}

void sec_protocol_options_append_tls_ciphersuite(sec_protocol_options_t options, tls_ciphersuite_t ciphersuite) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    MINKAR_STUB();
    int value = (int)ciphersuite;
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &value);
    @synchronized(s) {
        if (s->ciphersuites == NULL)
            s->ciphersuites = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        CFArrayAppendValue(s->ciphersuites, number);
    }
    CFRelease(number);
}

void sec_protocol_options_add_pre_shared_key(sec_protocol_options_t options, dispatch_data_t psk,
                                             dispatch_data_t psk_identity) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil || psk == NULL || psk_identity == NULL)
        return;
    MINKAR_STUB();
    @synchronized(s) {
        if (s->preSharedKeys == NULL)
            s->preSharedKeys = CFArrayCreateMutable(NULL, 0, NULL);
        dispatch_retain(psk);
        dispatch_retain(psk_identity);
        CFArrayAppendValue(s->preSharedKeys, (const void *)psk);
        CFArrayAppendValue(s->preSharedKeys, (const void *)psk_identity);
    }
}

/* A client verifies its peer by default, as Network's TLS layer does; a
   program that does not want it is not given it (the connection stays
   verified), which the stub reports. */
void sec_protocol_options_set_peer_authentication_required(sec_protocol_options_t options,
                                                           bool peer_authentication_required) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    if (!peer_authentication_required)
        MINKAR_STUB();
    @synchronized(s) {
        s->peerAuthenticationRequired = peer_authentication_required ? 1 : 0;
    }
}

void sec_protocol_options_set_local_identity(sec_protocol_options_t options, sec_identity_t identity) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    MINKAR_STUB();
    @synchronized(s) {
        [(id)identity retain];
        [(id)s->localIdentity release];
        s->localIdentity = identity;
    }
}

void sec_protocol_options_set_verify_block(sec_protocol_options_t options, sec_protocol_verify_t verify_block,
                                           dispatch_queue_t verify_block_queue) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil || verify_block == NULL || verify_block_queue == NULL)
        return;
    MINKAR_STUB();
    @synchronized(s) {
        if (s->verifyBlock != NULL)
            Block_release(s->verifyBlock);
        if (s->verifyQueue != NULL)
            dispatch_release(s->verifyQueue);
        s->verifyBlock = Block_copy(verify_block);
        dispatch_retain(verify_block_queue);
        s->verifyQueue = verify_block_queue;
    }
}

void sec_protocol_options_set_challenge_block(sec_protocol_options_t options, sec_protocol_challenge_t challenge_block,
                                              dispatch_queue_t challenge_queue) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil || challenge_block == NULL || challenge_queue == NULL)
        return;
    MINKAR_STUB();
    @synchronized(s) {
        if (s->challengeBlock != NULL)
            Block_release(s->challengeBlock);
        if (s->challengeQueue != NULL)
            dispatch_release(s->challengeQueue);
        s->challengeBlock = Block_copy(challenge_block);
        dispatch_retain(challenge_queue);
        s->challengeQueue = challenge_queue;
    }
}

/* ----------------------------------------- sec_protocol_metadata_t */

bool sec_protocol_metadata_access_peer_certificate_chain(sec_protocol_metadata_t metadata,
                                                         void (^handler)(sec_certificate_t certificate)) {
    MINKAR_STUB();
    return false;
}
