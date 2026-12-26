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
 * - sec_trust_t: the same, around a SecTrustRef.
 *
 * - sec_protocol_options_t is Network's object (Network/protocols.m), one
 *   for each TLS layer's options. The setters keep what they are given on
 *   it, in an associated object, and Network's TLS layer has Security
 *   apply it to the connection's Secure Transport context
 *   (_sec_protocol_options_configure, below; group cr/keychain-access-1):
 *   versions, ciphersuites, pre-shared keys, the local identity, whether
 *   the peer must authenticate, and the verify and challenge blocks, which
 *   run on their queues while the handshake waits. The defaults stay the
 *   strictest: a client checks the server's certificates for its name
 *   unless the program says otherwise for that one connection, as the
 *   header documents ("Clients default to true, whereas servers default to
 *   false"); a verify block decides instead of the system's check, and is
 *   given the trust to evaluate.
 *
 * - sec_protocol_metadata_t is Network's object too; Network gives it the
 *   peer's certificates (_sec_protocol_metadata_set_peer_certificates),
 *   which sec_protocol_metadata_access_peer_certificate_chain hands out.
 *
 * Built without ARC: what the objects hold is retained by hand.
 */

#include "Security.h"
#include <Security/SecProtocolOptions.h>
#include <Security/SecProtocolMetadata.h>
#include <Security/SecProtocolTypes.h>
#include <Security/SecureTransport.h>
#include "SecInternal.h"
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

SecIdentityRef sec_identity_copy_ref(sec_identity_t identity) {
    if (identity == nil || ![(id)identity isKindOfClass:[OS_minkar_sec_identity class]])
        return NULL;
    return (SecIdentityRef)CFRetain(((struct sec_minkar_identity_s *)(void *)identity)->identity);
}

/* ------------------------------------------------------ sec_trust_t */

struct sec_minkar_trust_s {
    SEC_OBJECT_HEADER;
    SecTrustRef trust;
};

@interface OS_minkar_sec_trust : OS_object <OS_sec_trust>
@end

@implementation OS_minkar_sec_trust
- (void)dealloc {
    CFRelease(((struct sec_minkar_trust_s *)(void *)self)->trust);
    [super dealloc];
}
@end

sec_trust_t sec_trust_create(SecTrustRef trust) {
    if (trust == NULL || CFGetTypeID(trust) != SecTrustGetTypeID())
        return NULL;
    struct sec_minkar_trust_s *t =
        _os_object_alloc((const void *)[OS_minkar_sec_trust class], sizeof(struct sec_minkar_trust_s));
    if (t == NULL)
        return NULL;
    t->trust = (SecTrustRef)CFRetain(trust);
    return (sec_trust_t)(void *)t;
}

SecTrustRef sec_trust_copy_ref(sec_trust_t trust) {
    if (trust == nil || ![(id)trust isKindOfClass:[OS_minkar_sec_trust class]])
        return NULL;
    return (SecTrustRef)CFRetain(((struct sec_minkar_trust_s *)(void *)trust)->trust);
}

/* ------------------------------------------ sec_protocol_options_t */

/* What a program set on a TLS layer's options, which Network has applied
   to each connection (see above). */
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
    @synchronized(s) {
        s->minVersion = version;
    }
}

void sec_protocol_options_set_max_tls_protocol_version(sec_protocol_options_t options, tls_protocol_version_t version) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    @synchronized(s) {
        s->maxVersion = version;
    }
}

void sec_protocol_options_append_tls_ciphersuite(sec_protocol_options_t options, tls_ciphersuite_t ciphersuite) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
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
    @synchronized(s) {
        if (s->preSharedKeys == NULL)
            s->preSharedKeys = CFArrayCreateMutable(NULL, 0, NULL);
        dispatch_retain(psk);
        dispatch_retain(psk_identity);
        CFArrayAppendValue(s->preSharedKeys, (const void *)psk);
        CFArrayAppendValue(s->preSharedKeys, (const void *)psk_identity);
    }
}

/* A client verifies its peer by default and a server does not ask for its
   client's certificates (SecProtocolOptions.h). A client that does not
   want it trusts whatever server answers on that one connection; a server
   that wants it asks, and checks them against the system's anchors. */
void sec_protocol_options_set_peer_authentication_required(sec_protocol_options_t options,
                                                           bool peer_authentication_required) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
    @synchronized(s) {
        s->peerAuthenticationRequired = peer_authentication_required ? 1 : 0;
    }
}

void sec_protocol_options_set_local_identity(sec_protocol_options_t options, sec_identity_t identity) {
    _SecMinkarProtocolSettings *s = settingsOf(options);
    if (s == nil)
        return;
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

/* ------------------------------------------ for Network's TLS layer */

static CFDataRef copyData(dispatch_data_t data) {
    const void *bytes = NULL;
    size_t size = 0;
    dispatch_data_t map = dispatch_data_create_map(data, &bytes, &size);
    CFDataRef copy = CFDataCreate(NULL, bytes, (CFIndex)size);
    dispatch_release(map);
    return copy;
}

/* tls_protocol_version_t (the wire's numbers) as Secure Transport's; DTLS
   and unknown numbers are kSSLProtocolUnknown. */
static SSLProtocol protocolOf(tls_protocol_version_t version) {
    switch ((int)version) {
    case tls_protocol_version_TLSv10: return kTLSProtocol1;
    case tls_protocol_version_TLSv11: return kTLSProtocol11;
    case tls_protocol_version_TLSv12: return kTLSProtocol12;
    case tls_protocol_version_TLSv13: return kTLSProtocol13;
    default: return kSSLProtocolUnknown;
    }
}

/* Minkar's own: the settings of from, for a copy of its options (Network's
   nw_protocol_options copies). */
void _sec_protocol_options_copy_settings(sec_protocol_options_t from, sec_protocol_options_t to) {
    _SecMinkarProtocolSettings *f = from != nil ? objc_getAssociatedObject((id)from, &settingsKey) : nil;
    _SecMinkarProtocolSettings *t = f != nil ? settingsOf(to) : nil;
    if (t == nil)
        return;
    @synchronized(f) {
        t->minVersion = f->minVersion;
        t->maxVersion = f->maxVersion;
        if (f->ciphersuites != NULL)
            t->ciphersuites = CFArrayCreateMutableCopy(NULL, 0, f->ciphersuites);
        if (f->preSharedKeys != NULL) {
            t->preSharedKeys = CFArrayCreateMutableCopy(NULL, 0, f->preSharedKeys);
            for (CFIndex i = 0, n = CFArrayGetCount(t->preSharedKeys); i < n; i++)
                dispatch_retain((dispatch_object_t)(void *)CFArrayGetValueAtIndex(t->preSharedKeys, i));
        }
        t->peerAuthenticationRequired = f->peerAuthenticationRequired;
        t->localIdentity = (sec_identity_t)[(id)f->localIdentity retain];
        if (f->verifyBlock != NULL) {
            t->verifyBlock = Block_copy(f->verifyBlock);
            dispatch_retain(f->verifyQueue);
            t->verifyQueue = f->verifyQueue;
        }
        if (f->challengeBlock != NULL) {
            t->challengeBlock = Block_copy(f->challengeBlock);
            dispatch_retain(f->challengeQueue);
            t->challengeQueue = f->challengeQueue;
        }
    }
}

static OSStatus setIdentity(SSLContextRef context, sec_identity_t identity) {
    SecIdentityRef ref = sec_identity_copy_ref(identity);
    if (ref == NULL)
        return errSecParam;
    CFArrayRef array = CFArrayCreate(NULL, (const void **)&ref, 1, &kCFTypeArrayCallBacks);
    OSStatus status = SSLSetCertificate(context, array);
    CFRelease(array);
    CFRelease(ref);
    return status;
}

/* Minkar's own: applies the settings to a connection's context before its
 * handshake. *verify: SSLHandshake will stop for the verify block
 * (errSSLPeerAuthCompleted); *challenge: for the challenge block
 * (errSSLClientCertRequested). A setting that cannot be applied fails the
 * connection rather than being dropped. */
OSStatus _sec_protocol_options_configure(sec_protocol_options_t options, SSLContextRef context, bool server,
                                         bool *verify, bool *challenge) {
    _SecMinkarProtocolSettings *s = options != nil ? objc_getAssociatedObject((id)options, &settingsKey) : nil;
    OSStatus status = errSecSuccess;
    *verify = *challenge = false;
    if (s == nil)
        return server ? errSSLBadConfiguration : errSecSuccess; /* a server needs its identity, or keys */
    @synchronized(s) {
        if (s->minVersion != 0) {
            SSLProtocol p = protocolOf(s->minVersion);
            status = p == kSSLProtocolUnknown ? errSSLBadConfiguration : SSLSetProtocolVersionMin(context, p);
        }
        if (status == errSecSuccess && s->maxVersion != 0) {
            SSLProtocol p = protocolOf(s->maxVersion);
            status = p == kSSLProtocolUnknown ? errSSLBadConfiguration : SSLSetProtocolVersionMax(context, p);
        }
        if (status == errSecSuccess && s->ciphersuites != NULL) {
            CFIndex n = CFArrayGetCount(s->ciphersuites);
            SSLCipherSuite *suites = calloc((size_t)n, sizeof(*suites));
            for (CFIndex i = 0; suites != NULL && i < n; i++) {
                int value = 0;
                CFNumberGetValue(CFArrayGetValueAtIndex(s->ciphersuites, i), kCFNumberIntType, &value);
                suites[i] = (SSLCipherSuite)value;
            }
            status = suites == NULL ? errSecAllocate : SSLSetEnabledCiphers(context, suites, (size_t)n);
            free(suites);
        }
        for (CFIndex i = 0; status == errSecSuccess && s->preSharedKeys != NULL && i + 1 < CFArrayGetCount(s->preSharedKeys);
             i += 2) {
            CFDataRef key = copyData((dispatch_data_t)(void *)CFArrayGetValueAtIndex(s->preSharedKeys, i));
            CFDataRef name = copyData((dispatch_data_t)(void *)CFArrayGetValueAtIndex(s->preSharedKeys, i + 1));
            status = _SSLAddPreSharedKey(context, key, name);
            CFRelease(key);
            CFRelease(name);
        }
        if (status == errSecSuccess && s->localIdentity != nil)
            status = setIdentity(context, s->localIdentity);
        if (status == errSecSuccess && server) {
            if (s->localIdentity == nil && s->preSharedKeys == NULL)
                status = errSSLBadConfiguration; /* a server has nothing to prove who it is */
            else if (s->peerAuthenticationRequired == 1) {
                status = SSLSetClientSideAuthenticate(context, kAlwaysAuthenticate);
                if (status == errSecSuccess && s->verifyBlock != NULL) {
                    status = SSLSetSessionOption(context, kSSLSessionOptionBreakOnClientAuth, true);
                    *verify = true;
                }
            }
        } else if (status == errSecSuccess) {
            if (s->verifyBlock != NULL) {
                status = SSLSetSessionOption(context, kSSLSessionOptionBreakOnServerAuth, true);
                *verify = true;
            } else if (s->peerAuthenticationRequired == 0)
                status = SSLSetEnableCertVerify(context, false);
            if (status == errSecSuccess && s->challengeBlock != NULL) {
                status = SSLSetSessionOption(context, kSSLSessionOptionBreakOnCertRequested, true);
                *challenge = true;
            }
        }
    }
    return status;
}

/* Minkar's own: runs the verify block on its queue with the peer's trust;
 * done gets its answer, or false when there is no block or no trust (and
 * then a connection is not trusted). */
void _sec_protocol_options_verify(sec_protocol_options_t options, sec_protocol_metadata_t metadata, SecTrustRef trust,
                                  void (^done)(bool result)) {
    _SecMinkarProtocolSettings *s = options != nil ? objc_getAssociatedObject((id)options, &settingsKey) : nil;
    sec_protocol_verify_t block = NULL;
    dispatch_queue_t queue = NULL;
    sec_trust_t wrapped = trust != NULL ? sec_trust_create(trust) : NULL;
    if (s != nil) {
        @synchronized(s) {
            if (s->verifyBlock != NULL) {
                block = Block_copy(s->verifyBlock);
                queue = s->verifyQueue;
                dispatch_retain(queue);
            }
        }
    }
    if (block == NULL || wrapped == NULL) {
        if (block != NULL) {
            Block_release(block);
            dispatch_release(queue);
        }
        [(id)wrapped release];
        done(false);
        return;
    }
    void (^answer)(bool) = Block_copy(done);
    [(id)metadata retain];
    dispatch_async(queue, ^{
        __block bool once = false;
        block(metadata, wrapped, ^(bool result) {
            if (!__sync_bool_compare_and_swap(&once, false, true))
                return;
            answer(result);
            Block_release(answer);
        });
        Block_release(block);
        [(id)wrapped release];
        [(id)metadata release];
    });
    dispatch_release(queue);
}

/* Minkar's own: runs the challenge block on its queue; done gets the
 * identity it chose (NULL: none, which the documentation allows), or the
 * local identity when there is no block. */
void _sec_protocol_options_challenge(sec_protocol_options_t options, sec_protocol_metadata_t metadata,
                                     void (^done)(SecIdentityRef identity)) {
    _SecMinkarProtocolSettings *s = options != nil ? objc_getAssociatedObject((id)options, &settingsKey) : nil;
    sec_protocol_challenge_t block = NULL;
    dispatch_queue_t queue = NULL;
    if (s != nil) {
        @synchronized(s) {
            if (s->challengeBlock != NULL) {
                block = Block_copy(s->challengeBlock);
                queue = s->challengeQueue;
                dispatch_retain(queue);
            }
        }
    }
    if (block == NULL) {
        done(NULL);
        return;
    }
    void (^answer)(SecIdentityRef) = Block_copy(done);
    [(id)metadata retain];
    dispatch_async(queue, ^{
        __block bool once = false;
        block(metadata, ^(sec_identity_t identity) {
            if (!__sync_bool_compare_and_swap(&once, false, true))
                return;
            SecIdentityRef ref = identity != nil ? sec_identity_copy_ref(identity) : NULL;
            answer(ref);
            if (ref != NULL)
                CFRelease(ref);
            Block_release(answer);
        });
        Block_release(block);
        [(id)metadata release];
    });
    dispatch_release(queue);
}

/* ----------------------------------------- sec_protocol_metadata_t */

static char peerKey;

/* Minkar's own: the peer's certificates (SecCertificateRefs, its own
   first), from Network's TLS layer. */
void _sec_protocol_metadata_set_peer_certificates(sec_protocol_metadata_t metadata, CFArrayRef certificates) {
    if (metadata == nil)
        return;
    objc_setAssociatedObject((id)metadata, &peerKey, (id)certificates, OBJC_ASSOCIATION_RETAIN);
}

/* false: the chain is not accessible (no handshake, or no certificates). */
bool sec_protocol_metadata_access_peer_certificate_chain(sec_protocol_metadata_t metadata,
                                                         void (^handler)(sec_certificate_t certificate)) {
    if (metadata == nil || handler == NULL)
        return false;
    CFArrayRef chain = (CFArrayRef)[[objc_getAssociatedObject((id)metadata, &peerKey) retain] autorelease];
    if (chain == NULL || CFArrayGetCount(chain) == 0)
        return false;
    for (CFIndex i = 0, n = CFArrayGetCount(chain); i < n; i++) {
        sec_certificate_t certificate = sec_certificate_create((SecCertificateRef)CFArrayGetValueAtIndex(chain, i));
        if (certificate == NULL)
            continue;
        handler(certificate);
        [(id)certificate release];
    }
    return true;
}
