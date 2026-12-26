/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * SecureTransport: TLS over the caller's I/O functions, on libssl
 * (OpenSSL 3), which is built after the frameworks: it is opened when the
 * first context is made, and its functions looked up by name.
 *
 * - Records go through a BIO of our own: what libssl writes is kept in the
 *   context and handed to the write function when a call ends (so SSLWrite
 *   reports the data it took, and errSSLWouldBlock until the rest is out,
 *   as SecureTransport does); what it reads comes from the read function,
 *   whose errSSLWouldBlock becomes a retry.
 * - The server's certificates are checked by this framework's SecTrust
 *   (SecPolicyCreateSSL with the peer's domain name, the system's anchors),
 *   from libssl's verification callback. kSSLSessionOptionBreakOnServerAuth
 *   suspends the handshake there (SSL_set_retry_verify): SSLHandshake
 *   returns errSSLServerAuthCompleted, the caller evaluates SSLCopyPeerTrust
 *   itself, and the next SSLHandshake goes on.
 * - A server asks for the client's certificates as SSLSetClientSideAuthenticate
 *   says, and checks them with SecTrust (SecPolicyCreateSSL for a client, the
 *   system's anchors). With kSSLSessionOptionBreakOnClientAuth it leaves them
 *   to the caller: libssl's handshake ends, and SSLHandshake returns
 *   errSSLClientAuthCompleted before the connection is open; nothing is read
 *   or written until the caller calls SSLHandshake again.
 * - With kSSLSessionOptionBreakOnCertRequested a client's handshake stops
 *   where the server asks for a certificate (libssl's certificate callback,
 *   SSL_set_cert_cb): SSLHandshake returns errSSLClientCertRequested, the
 *   caller may call SSLSetCertificate, and the next SSLHandshake goes on.
 * - Pre-shared keys (RFC 4279, and RFC 8446's external PSKs, with SHA-256 as
 *   libssl's older callbacks give them) through _SSLAddPreSharedKey, for
 *   Security's sec_protocol_options (SecProtocol.m).
 * - Stream connections only: libssl's DTLS is not offered here.
 */

#include "Security.h"
#include "SecInternal.h"
#include <Security/SecureTransport.h>
#include <arpa/inet.h>
#include <dlfcn.h>

#define kLibSSL "/usr/lib/libssl.3.dylib"
#define kLibCrypto "/usr/lib/libcrypto.3.dylib"

typedef struct ssl_ctx_st SSL_CTX;
typedef struct ssl_st SSL;
typedef struct ssl_method_st SSL_METHOD;
typedef struct ssl_cipher_st SSL_CIPHER;
typedef struct bio_st BIO;
typedef struct bio_method_st BIO_METHOD;
typedef struct x509_st X509;
typedef struct x509_store_ctx_st X509_STORE_CTX;
typedef struct stack_st OPENSSL_STACK;

enum {
    SSL_ERROR_NONE = 0, SSL_ERROR_SSL = 1, SSL_ERROR_WANT_READ = 2, SSL_ERROR_WANT_WRITE = 3,
    SSL_ERROR_SYSCALL = 5, SSL_ERROR_ZERO_RETURN = 6, SSL_ERROR_WANT_RETRY_VERIFY = 12
};
enum {
    SSL_CTRL_MODE = 33, SSL_CTRL_SET_TLSEXT_HOSTNAME = 55, SSL_CTRL_CHAIN_CERT = 89,
    SSL_CTRL_SET_DH_AUTO = 118, SSL_CTRL_SET_MIN_PROTO_VERSION = 123, SSL_CTRL_SET_MAX_PROTO_VERSION = 124,
    SSL_CTRL_SET_RETRY_VERIFY = 136
};
enum { TLSEXT_NAMETYPE_host_name = 0, SSL_VERIFY_NONE = 0, SSL_VERIFY_PEER = 1, SSL_VERIFY_FAIL_IF_NO_PEER_CERT = 2,
       SSL_MODE_AUTO_RETRY = 4, SSL_ERROR_WANT_X509_LOOKUP = 4 };
enum { SSL3_VERSION = 0x0300, TLS1_VERSION = 0x0301, TLS1_1_VERSION = 0x0302, TLS1_2_VERSION = 0x0303,
       TLS1_3_VERSION = 0x0304 };
enum { BIO_TYPE_SOURCE_SINK = 0x0400, BIO_FLAGS_READ = 0x01, BIO_FLAGS_WRITE = 0x02, BIO_FLAGS_IO_SPECIAL = 0x04,
       BIO_FLAGS_SHOULD_RETRY = 0x08, BIO_CTRL_FLUSH = 11, BIO_CTRL_WPENDING = 13 };
enum { X509_V_OK = 0, X509_V_ERR_APPLICATION_VERIFICATION = 50 };

static struct {
    void *ssl, *crypto;
    const SSL_METHOD *(*TLS_method)(void);
    SSL_CTX *(*SSL_CTX_new)(const SSL_METHOD *);
    void (*SSL_CTX_free)(SSL_CTX *);
    void (*SSL_CTX_set_cert_verify_callback)(SSL_CTX *, int (*)(X509_STORE_CTX *, void *), void *);
    SSL *(*SSL_new)(SSL_CTX *);
    void (*SSL_free)(SSL *);
    void (*SSL_set_bio)(SSL *, BIO *, BIO *);
    void (*SSL_set_connect_state)(SSL *);
    void (*SSL_set_accept_state)(SSL *);
    void (*SSL_set_verify)(SSL *, int, void *);
    void (*SSL_set_cert_cb)(SSL *, int (*)(SSL *, void *), void *);
    void (*SSL_set_psk_client_callback)(SSL *, unsigned int (*)(SSL *, const char *, char *, unsigned int,
                                                               unsigned char *, unsigned int));
    void (*SSL_set_psk_server_callback)(SSL *, unsigned int (*)(SSL *, const char *, unsigned char *, unsigned int));
    int (*SSL_set_ex_data)(SSL *, int, void *);
    void *(*SSL_get_ex_data)(const SSL *, int);
    int (*SSL_do_handshake)(SSL *);
    int (*SSL_get_error)(const SSL *, int);
    int (*SSL_read_ex)(SSL *, void *, size_t, size_t *);
    int (*SSL_write_ex)(SSL *, const void *, size_t, size_t *);
    int (*SSL_shutdown)(SSL *);
    int (*SSL_pending)(const SSL *);
    long (*SSL_ctrl)(SSL *, int, long, void *);
    int (*SSL_get_ex_data_X509_STORE_CTX_idx)(void);
    int (*SSL_use_certificate)(SSL *, X509 *);
    int (*SSL_use_PrivateKey)(SSL *, EVP_PKEY *);
    int (*SSL_check_private_key)(const SSL *);
    OPENSSL_STACK *(*SSL_get_ciphers)(const SSL *);
    uint32_t (*SSL_CIPHER_get_protocol_id)(const SSL_CIPHER *);
    const SSL_CIPHER *(*SSL_CIPHER_find)(SSL *, const unsigned char *);
    const char *(*SSL_CIPHER_get_name)(const SSL_CIPHER *);
    int (*SSL_set_cipher_list)(SSL *, const char *);
    int (*SSL_set_ciphersuites)(SSL *, const char *);
    const SSL_CIPHER *(*SSL_get_current_cipher)(const SSL *);
    int (*SSL_version)(const SSL *);
    int (*OPENSSL_sk_num)(const OPENSSL_STACK *);
    void *(*OPENSSL_sk_value)(const OPENSSL_STACK *, int);
    void (*ERR_clear_error)(void);
    int (*i2d_X509)(X509 *, unsigned char **);
    void (*CRYPTO_free)(void *, const char *, int);
    X509 *(*X509_STORE_CTX_get0_cert)(const X509_STORE_CTX *);
    OPENSSL_STACK *(*X509_STORE_CTX_get0_untrusted)(const X509_STORE_CTX *);
    void *(*X509_STORE_CTX_get_ex_data)(const X509_STORE_CTX *, int);
    void (*X509_STORE_CTX_set_error)(X509_STORE_CTX *, int);
    int (*BIO_get_new_index)(void);
    BIO_METHOD *(*BIO_meth_new)(int, const char *);
    int (*BIO_meth_set_write_ex)(BIO_METHOD *, int (*)(BIO *, const char *, size_t, size_t *));
    int (*BIO_meth_set_read_ex)(BIO_METHOD *, int (*)(BIO *, char *, size_t, size_t *));
    int (*BIO_meth_set_ctrl)(BIO_METHOD *, long (*)(BIO *, int, long, void *));
    BIO *(*BIO_new)(const BIO_METHOD *);
    void (*BIO_set_data)(BIO *, void *);
    void *(*BIO_get_data)(BIO *);
    void (*BIO_set_init)(BIO *, int);
    void (*BIO_set_flags)(BIO *, int);
    void (*BIO_clear_flags)(BIO *, int);
    BIO_METHOD *method;
} L;

static pthread_once_t sSSLOnce = PTHREAD_ONCE_INIT;

static int bioWrite(BIO *bio, const char *data, size_t length, size_t *written);
static int bioRead(BIO *bio, char *data, size_t length, size_t *readBytes);
static long bioCtrl(BIO *bio, int command, long number, void *pointer);

#define LOADSSL(name) if ((*(void **)&L.name = dlsym(L.ssl, #name)) == NULL) ok = 0
#define LOADCRYPTO(name) if ((*(void **)&L.name = dlsym(L.crypto, #name)) == NULL) ok = 0

static void loadSSL(void) {
    int ok = 1;
    if (!_SecCryptoAvailable())
        return;
    L.crypto = dlopen(kLibCrypto, RTLD_LAZY | RTLD_LOCAL);
    L.ssl = dlopen(kLibSSL, RTLD_LAZY | RTLD_LOCAL);
    if (L.ssl == NULL || L.crypto == NULL)
        ok = 0;
    else {
        LOADSSL(TLS_method); LOADSSL(SSL_CTX_new); LOADSSL(SSL_CTX_free); LOADSSL(SSL_CTX_set_cert_verify_callback);
        LOADSSL(SSL_new); LOADSSL(SSL_free); LOADSSL(SSL_set_bio); LOADSSL(SSL_set_connect_state);
        LOADSSL(SSL_set_accept_state); LOADSSL(SSL_set_verify); LOADSSL(SSL_do_handshake); LOADSSL(SSL_get_error);
        LOADSSL(SSL_set_cert_cb); LOADSSL(SSL_set_psk_client_callback); LOADSSL(SSL_set_psk_server_callback);
        LOADSSL(SSL_set_ex_data); LOADSSL(SSL_get_ex_data);
        LOADSSL(SSL_read_ex); LOADSSL(SSL_write_ex); LOADSSL(SSL_shutdown); LOADSSL(SSL_pending); LOADSSL(SSL_ctrl);
        LOADSSL(SSL_get_ex_data_X509_STORE_CTX_idx); LOADSSL(SSL_use_certificate);
        LOADSSL(SSL_use_PrivateKey); LOADSSL(SSL_check_private_key); LOADSSL(SSL_get_ciphers);
        LOADSSL(SSL_CIPHER_get_protocol_id); LOADSSL(SSL_CIPHER_find); LOADSSL(SSL_CIPHER_get_name);
        LOADSSL(SSL_set_cipher_list); LOADSSL(SSL_set_ciphersuites); LOADSSL(SSL_get_current_cipher); LOADSSL(SSL_version);
        LOADCRYPTO(OPENSSL_sk_num); LOADCRYPTO(OPENSSL_sk_value); LOADCRYPTO(ERR_clear_error); LOADCRYPTO(i2d_X509); LOADCRYPTO(CRYPTO_free);
        LOADCRYPTO(X509_STORE_CTX_get0_cert); LOADCRYPTO(X509_STORE_CTX_get0_untrusted);
        LOADCRYPTO(X509_STORE_CTX_get_ex_data); LOADCRYPTO(X509_STORE_CTX_set_error); LOADCRYPTO(BIO_get_new_index);
        LOADCRYPTO(BIO_meth_new); LOADCRYPTO(BIO_meth_set_write_ex); LOADCRYPTO(BIO_meth_set_read_ex);
        LOADCRYPTO(BIO_meth_set_ctrl); LOADCRYPTO(BIO_new); LOADCRYPTO(BIO_set_data); LOADCRYPTO(BIO_get_data);
        LOADCRYPTO(BIO_set_init); LOADCRYPTO(BIO_set_flags); LOADCRYPTO(BIO_clear_flags);
    }
    if (ok) {
        L.method = L.BIO_meth_new(L.BIO_get_new_index() | BIO_TYPE_SOURCE_SINK, "SecureTransport");
        ok = L.method != NULL && L.BIO_meth_set_write_ex(L.method, bioWrite) && L.BIO_meth_set_read_ex(L.method, bioRead) &&
             L.BIO_meth_set_ctrl(L.method, bioCtrl);
    }
    if (!ok) {
        if (L.ssl != NULL)
            dlclose(L.ssl);
        if (L.crypto != NULL)
            dlclose(L.crypto);
        L.ssl = L.crypto = NULL;
    }
}

/* ---- The context ---- */

struct SSLContext {
    CFRuntimeBase base;
    SSLProtocolSide side;
    SSL_CTX *sslContext;
    SSL *ssl;
    SSLReadFunc readFunc;
    SSLWriteFunc writeFunc;
    SSLConnectionRef connection;
    SSLSessionState state;
    char *peerName;
    size_t peerNameLength;
    Boolean options[kSSLSessionOptionEnableSessionTickets + 1];
    Boolean enableCertVerify, allowsAnyRoot, allowsExpiredCerts, allowsExpiredRoots;
    Boolean authSuspended;            /* the handshake stopped for the caller's check */
    SSLAuthenticate clientAuth;       /* a server's: SSLSetClientSideAuthenticate */
    Boolean clientAuthPending;        /* a server's handshake ended, the caller checks the client */
    Boolean certRequested;            /* a client's handshake stopped at the server's request */
    Boolean certAnswered;             /* and the caller had its say */
    OSStatus pendingBreak;            /* the break SSLHandshake returned, until it is called again */
    CFMutableArrayRef preSharedKeys;  /* pairs of CFData: identity, key */
    SSLProtocol minVersion, maxVersion;
    CFArrayRef certificates;          /* SSLSetCertificate's */
    CFArrayRef peerCertificates;      /* the peer's, the leaf first */
    OSStatus verifyError;             /* why the peer's certificates were refused */
    OSStatus ioError;                 /* the last failure of the I/O functions */
    uint8_t *out;                     /* records not yet written */
    size_t outLength, outCapacity;
};

static void contextFinalize(CFTypeRef cf) {
    struct SSLContext *c = (struct SSLContext *)cf;
    if (c->ssl != NULL)
        L.SSL_free(c->ssl);           /* and its BIO */
    if (c->sslContext != NULL)
        L.SSL_CTX_free(c->sslContext);
    if (c->certificates != NULL)
        CFRelease(c->certificates);
    if (c->peerCertificates != NULL)
        CFRelease(c->peerCertificates);
    if (c->preSharedKeys != NULL)
        CFRelease(c->preSharedKeys);
    free(c->peerName);
    free(c->out);
}

SEC_TYPE(SSLContext, "SSLContext", contextFinalize)

static int verifyPeer(X509_STORE_CTX *store, void *arg);

SSLContextRef SSLCreateContext(CFAllocatorRef alloc, SSLProtocolSide protocolSide, SSLConnectionType connectionType) {
    (void)alloc;
    if (connectionType != kSSLStreamType || (protocolSide != kSSLServerSide && protocolSide != kSSLClientSide))
        return NULL;
    pthread_once(&sSSLOnce, loadSSL);
    if (L.ssl == NULL)
        return NULL;
    struct SSLContext *c = _SecCreateInstance(SSLContextGetTypeID(), sizeof(struct SSLContext));
    if (c == NULL)
        return NULL;
    c->side = protocolSide;
    c->state = kSSLIdle;
    c->enableCertVerify = true;
    c->minVersion = kTLSProtocol1;
    c->maxVersion = kTLSProtocol13;
    c->sslContext = L.SSL_CTX_new(L.TLS_method());
    c->ssl = c->sslContext != NULL ? (L.SSL_CTX_set_cert_verify_callback(c->sslContext, verifyPeer, c), L.SSL_new(c->sslContext))
                                   : NULL;
    BIO *bio = c->ssl != NULL ? L.BIO_new(L.method) : NULL;
    if (bio == NULL) {
        CFRelease(c);
        return NULL;
    }
    L.BIO_set_data(bio, c);
    L.BIO_set_init(bio, 1);
    L.SSL_set_bio(c->ssl, bio, bio);
    L.SSL_set_ex_data(c->ssl, 0, c);
    L.SSL_ctrl(c->ssl, SSL_CTRL_MODE, SSL_MODE_AUTO_RETRY, NULL);
    if (protocolSide == kSSLClientSide) {
        L.SSL_set_connect_state(c->ssl);
        L.SSL_set_verify(c->ssl, SSL_VERIFY_PEER, NULL);
    } else {
        L.SSL_set_accept_state(c->ssl);
        L.SSL_set_verify(c->ssl, SSL_VERIFY_NONE, NULL);
    }
    return c;
}

OSStatus SSLNewContext(Boolean isServer, SSLContextRef *contextPtr) {
    if (contextPtr == NULL)
        return errSecParam;
    *contextPtr = SSLCreateContext(NULL, isServer ? kSSLServerSide : kSSLClientSide, kSSLStreamType);
    return *contextPtr != NULL ? errSecSuccess : errSecAllocate;
}

OSStatus SSLDisposeContext(SSLContextRef context) {
    if (context == NULL)
        return errSecParam;
    CFRelease(context);
    return errSecSuccess;
}

#define CONTEXT(context) \
    struct SSLContext *c = (struct SSLContext *)(context); \
    if (c == NULL) \
        return errSecParam

/* Settings that the handshake reads can change only before it starts. */
#define BEFORE_HANDSHAKE() \
    if (c->state != kSSLIdle) \
        return errSecBadReq

OSStatus SSLGetSessionState(SSLContextRef context, SSLSessionState *state) {
    CONTEXT(context);
    if (state == NULL)
        return errSecParam;
    *state = c->state;
    return errSecSuccess;
}

static int certificateRequested(SSL *ssl, void *arg);

/* kSSLSessionOptionBreakOnServerAuth, kSSLSessionOptionBreakOnClientAuth and
 * kSSLSessionOptionBreakOnCertRequested change what is done; the others are
 * kept for SSLGetSessionOption (libssl offers no false start). */
OSStatus SSLSetSessionOption(SSLContextRef context, SSLSessionOption option, Boolean value) {
    CONTEXT(context);
    if ((int)option < 0 || option > kSSLSessionOptionEnableSessionTickets)
        return errSecParam;
    c->options[option] = value;
    if (option == kSSLSessionOptionBreakOnCertRequested && c->side == kSSLClientSide)
        L.SSL_set_cert_cb(c->ssl, value ? certificateRequested : NULL, c);
    return errSecSuccess;
}

OSStatus SSLGetSessionOption(SSLContextRef context, SSLSessionOption option, Boolean *value) {
    CONTEXT(context);
    if ((int)option < 0 || option > kSSLSessionOptionEnableSessionTickets || value == NULL)
        return errSecParam;
    *value = c->options[option];
    return errSecSuccess;
}

OSStatus SSLSetIOFuncs(SSLContextRef context, SSLReadFunc readFunc, SSLWriteFunc writeFunc) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    c->readFunc = readFunc;
    c->writeFunc = writeFunc;
    return errSecSuccess;
}

OSStatus SSLSetConnection(SSLContextRef context, SSLConnectionRef connection) {
    CONTEXT(context);
    c->connection = connection;
    return errSecSuccess;
}

OSStatus SSLGetConnection(SSLContextRef context, SSLConnectionRef *connection) {
    CONTEXT(context);
    if (connection == NULL)
        return errSecParam;
    *connection = c->connection;
    return errSecSuccess;
}

/* The name the server's certificate must carry, and the one sent to it
 * (SNI; not for an address, RFC 6066). */
OSStatus SSLSetPeerDomainName(SSLContextRef context, const char *peerName, size_t peerNameLen) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    while (peerName != NULL && peerNameLen > 0 && peerName[peerNameLen - 1] == '\0')
        peerNameLen--;
    free(c->peerName);
    c->peerName = NULL;
    c->peerNameLength = 0;
    if (peerName == NULL || peerNameLen == 0)
        return errSecSuccess;
    if ((c->peerName = malloc(peerNameLen + 1)) == NULL)
        return errSecAllocate;
    memcpy(c->peerName, peerName, peerNameLen);
    c->peerName[peerNameLen] = '\0';
    c->peerNameLength = peerNameLen;
    unsigned char address[16];
    if (c->side == kSSLClientSide && inet_pton(AF_INET, c->peerName, address) != 1 &&
        inet_pton(AF_INET6, c->peerName, address) != 1)
        L.SSL_ctrl(c->ssl, SSL_CTRL_SET_TLSEXT_HOSTNAME, TLSEXT_NAMETYPE_host_name, c->peerName);
    return errSecSuccess;
}

OSStatus SSLGetPeerDomainNameLength(SSLContextRef context, size_t *peerNameLen) {
    CONTEXT(context);
    if (peerNameLen == NULL)
        return errSecParam;
    *peerNameLen = c->peerNameLength;
    return errSecSuccess;
}

OSStatus SSLGetPeerDomainName(SSLContextRef context, char *peerName, size_t *peerNameLen) {
    CONTEXT(context);
    if (peerNameLen == NULL || (peerName == NULL && c->peerNameLength > 0))
        return errSecParam;
    if (*peerNameLen < c->peerNameLength)
        return errSSLBufferOverflow;
    if (c->peerNameLength > 0)
        memcpy(peerName, c->peerName, c->peerNameLength);
    *peerNameLen = c->peerNameLength;
    return errSecSuccess;
}

/* certRefs: an identity, then the certificates of its chain (not the root).
 * Before the handshake, or, as documented, right after SSLHandshake returned
 * errSSLClientCertRequested. */
OSStatus SSLSetCertificate(SSLContextRef context, CFArrayRef certRefs) {
    CONTEXT(context);
    if (c->state != kSSLIdle && !c->certRequested)
        return errSecBadReq;
    if (certRefs == NULL) {
        if (c->certificates != NULL)
            CFRelease(c->certificates);
        c->certificates = NULL;
        return errSecSuccess;
    }
    CFIndex count = CFGetTypeID(certRefs) == CFArrayGetTypeID() ? CFArrayGetCount(certRefs) : 0;
    if (count == 0 || CFGetTypeID(CFArrayGetValueAtIndex(certRefs, 0)) != SecIdentityGetTypeID())
        return errSecParam;
    SecIdentityRef identity = (SecIdentityRef)CFArrayGetValueAtIndex(certRefs, 0);
    SecCertificateRef certificate = NULL;
    SecKeyRef key = NULL;
    OSStatus status = SecIdentityCopyCertificate(identity, &certificate);
    if (status == errSecSuccess)
        status = SecIdentityCopyPrivateKey(identity, &key);
    X509 *x = certificate != NULL ? _SecCertificateGetX509(certificate) : NULL;
    EVP_PKEY *pkey = key != NULL ? _SecKeyGetPKey(key) : NULL;
    if (status == errSecSuccess && (x == NULL || pkey == NULL || L.SSL_use_certificate(c->ssl, x) != 1 ||
                                    L.SSL_use_PrivateKey(c->ssl, pkey) != 1 || L.SSL_check_private_key(c->ssl) != 1))
        status = errSSLBadCert;
    for (CFIndex i = 1; status == errSecSuccess && i < count; i++) {
        CFTypeRef item = CFArrayGetValueAtIndex(certRefs, i);
        X509 *chain = CFGetTypeID(item) == SecCertificateGetTypeID() ? _SecCertificateGetX509((SecCertificateRef)item) : NULL;
        if (chain == NULL || L.SSL_ctrl(c->ssl, SSL_CTRL_CHAIN_CERT, 1, chain) != 1)
            status = errSSLBadCert;
    }
    if (certificate != NULL)
        CFRelease(certificate);
    if (key != NULL)
        CFRelease(key);
    if (status == errSecSuccess) {
        CFRetain(certRefs);
        if (c->certificates != NULL)
            CFRelease(c->certificates);
        c->certificates = certRefs;
    }
    return status;
}

OSStatus SSLSetEnableCertVerify(SSLContextRef context, Boolean enableVerify) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    c->enableCertVerify = enableVerify;
    return errSecSuccess;
}

OSStatus SSLGetEnableCertVerify(SSLContextRef context, Boolean *enableVerify) {
    CONTEXT(context);
    if (enableVerify == NULL)
        return errSecParam;
    *enableVerify = c->enableCertVerify;
    return errSecSuccess;
}

#define FLAG_ACCESSORS(Name, field) \
    OSStatus SSLSet##Name(SSLContextRef context, Boolean value) { \
        CONTEXT(context); \
        BEFORE_HANDSHAKE(); \
        c->field = value; \
        return errSecSuccess; \
    } \
    OSStatus SSLGet##Name(SSLContextRef context, Boolean *value) { \
        CONTEXT(context); \
        if (value == NULL) \
            return errSecParam; \
        *value = c->field; \
        return errSecSuccess; \
    }

/* What the caller accepts besides a trusted chain: a root it does not
 * know, or certificates out of their validity dates. A name that does not
 * match is never accepted. */
FLAG_ACCESSORS(AllowsAnyRoot, allowsAnyRoot)
FLAG_ACCESSORS(AllowsExpiredCerts, allowsExpiredCerts)
FLAG_ACCESSORS(AllowsExpiredRoots, allowsExpiredRoots)

/* ---- The client's certificate ---- */

/* A server's: never (the default), try, or always ask for the client's
 * certificates, which are then checked (verifyPeer) or, with
 * kSSLSessionOptionBreakOnClientAuth, left to the caller. */
OSStatus SSLSetClientSideAuthenticate(SSLContextRef context, SSLAuthenticate auth) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    int mode;
    if (c->side != kSSLServerSide)
        return errSecParam;
    switch (auth) {
    case kNeverAuthenticate: mode = SSL_VERIFY_NONE; break;
    case kTryAuthenticate: mode = SSL_VERIFY_PEER; break;
    case kAlwaysAuthenticate: mode = SSL_VERIFY_PEER | SSL_VERIFY_FAIL_IF_NO_PEER_CERT; break;
    default: return errSecParam;
    }
    L.SSL_set_verify(c->ssl, mode, NULL);
    c->clientAuth = auth;
    return errSecSuccess;
}

/* libssl asks for the client's certificate when the server requested one:
 * the first time the handshake stops for the caller, then it goes on with
 * what the caller set (SSLSetCertificate), or with none. */
static int certificateRequested(SSL *ssl, void *arg) {
    struct SSLContext *c = arg;
    (void)ssl;
    if (!c->certAnswered) {
        c->certRequested = true;
        return -1;
    }
    c->certRequested = false;
    return 1;
}

/* ---- Pre-shared keys ---- */

/* A client offers its first key; libssl's older callback takes one, and
 * TLS 1.3 then uses it with SHA-256. */
static unsigned int pskClient(SSL *ssl, const char *hint, char *identity, unsigned int maxIdentity, unsigned char *psk,
                              unsigned int maxKey) {
    struct SSLContext *c = L.SSL_get_ex_data(ssl, 0);
    (void)hint;
    if (c == NULL || c->preSharedKeys == NULL || CFArrayGetCount(c->preSharedKeys) < 2)
        return 0;
    CFDataRef name = CFArrayGetValueAtIndex(c->preSharedKeys, 0), key = CFArrayGetValueAtIndex(c->preSharedKeys, 1);
    if ((unsigned)CFDataGetLength(name) + 1 > maxIdentity || (unsigned)CFDataGetLength(key) > maxKey)
        return 0;
    memcpy(identity, CFDataGetBytePtr(name), (size_t)CFDataGetLength(name));
    identity[CFDataGetLength(name)] = '\0';
    memcpy(psk, CFDataGetBytePtr(key), (size_t)CFDataGetLength(key));
    return (unsigned int)CFDataGetLength(key);
}

/* A server takes the key of the identity the client names, and no other. */
static unsigned int pskServer(SSL *ssl, const char *identity, unsigned char *psk, unsigned int maxKey) {
    struct SSLContext *c = L.SSL_get_ex_data(ssl, 0);
    size_t length = identity != NULL ? strlen(identity) : 0;
    for (CFIndex i = 0; c != NULL && c->preSharedKeys != NULL && i + 1 < CFArrayGetCount(c->preSharedKeys); i += 2) {
        CFDataRef name = CFArrayGetValueAtIndex(c->preSharedKeys, i), key = CFArrayGetValueAtIndex(c->preSharedKeys, i + 1);
        if ((size_t)CFDataGetLength(name) == length && memcmp(CFDataGetBytePtr(name), identity, length) == 0) {
            if ((unsigned)CFDataGetLength(key) > maxKey)
                return 0;
            memcpy(psk, CFDataGetBytePtr(key), (size_t)CFDataGetLength(key));
            return (unsigned int)CFDataGetLength(key);
        }
    }
    return 0;
}

/* Minkar's own (SecInternal.h): a key and its identity, which libssl's
 * callbacks take as a string, so an identity with a NUL byte in it is
 * refused. */
OSStatus _SSLAddPreSharedKey(SSLContextRef context, CFDataRef key, CFDataRef identity) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    if (key == NULL || identity == NULL || CFDataGetLength(key) == 0 || CFDataGetLength(identity) == 0 ||
        memchr(CFDataGetBytePtr(identity), 0, (size_t)CFDataGetLength(identity)) != NULL)
        return errSecParam;
    if (c->preSharedKeys == NULL)
        c->preSharedKeys = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFArrayAppendValue(c->preSharedKeys, identity);
    CFArrayAppendValue(c->preSharedKeys, key);
    if (c->side == kSSLClientSide)
        L.SSL_set_psk_client_callback(c->ssl, pskClient);
    else
        L.SSL_set_psk_server_callback(c->ssl, pskServer);
    return errSecSuccess;
}

/* ---- Protocol versions ---- */

static int wireVersion(SSLProtocol protocol) {
    switch (protocol) {
    case kSSLProtocol3: return SSL3_VERSION;
    case kTLSProtocol1: return TLS1_VERSION;
    case kTLSProtocol11: return TLS1_1_VERSION;
    case kTLSProtocol12: return TLS1_2_VERSION;
    case kTLSProtocol13: return TLS1_3_VERSION;
    default: return -1;
    }
}

static SSLProtocol protocolOf(int version) {
    switch (version) {
    case SSL3_VERSION: return kSSLProtocol3;
    case TLS1_VERSION: return kTLSProtocol1;
    case TLS1_1_VERSION: return kTLSProtocol11;
    case TLS1_2_VERSION: return kTLSProtocol12;
    case TLS1_3_VERSION: return kTLSProtocol13;
    default: return kSSLProtocolUnknown;
    }
}

static OSStatus applyVersions(struct SSLContext *c) {
    int low = wireVersion(c->minVersion), high = wireVersion(c->maxVersion);
    if (low < 0 || high < 0 || low > high)
        return errSecParam;
    if (L.SSL_ctrl(c->ssl, SSL_CTRL_SET_MIN_PROTO_VERSION, low, NULL) != 1 ||
        L.SSL_ctrl(c->ssl, SSL_CTRL_SET_MAX_PROTO_VERSION, high, NULL) != 1)
        return errSecParam;
    return errSecSuccess;
}

static OSStatus setVersions(struct SSLContext *c, SSLProtocol low, SSLProtocol high) {
    SSLProtocol oldLow = c->minVersion, oldHigh = c->maxVersion;
    c->minVersion = low;
    c->maxVersion = high;
    OSStatus status = applyVersions(c);
    if (status != errSecSuccess) {
        c->minVersion = oldLow;
        c->maxVersion = oldHigh;
        (void)applyVersions(c);
    }
    return status;
}

OSStatus SSLSetProtocolVersionMin(SSLContextRef context, SSLProtocol minVersion) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    return setVersions(c, minVersion, wireVersion(minVersion) > wireVersion(c->maxVersion) ? minVersion : c->maxVersion);
}

OSStatus SSLSetProtocolVersionMax(SSLContextRef context, SSLProtocol maxVersion) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    if (maxVersion == kTLSProtocolMaxSupported)
        maxVersion = kTLSProtocol13;
    return setVersions(c, wireVersion(maxVersion) >= 0 && wireVersion(maxVersion) < wireVersion(c->minVersion) ? maxVersion
                                                                                                         : c->minVersion,
                       maxVersion);
}

OSStatus SSLGetProtocolVersionMin(SSLContextRef context, SSLProtocol *minVersion) {
    CONTEXT(context);
    if (minVersion == NULL)
        return errSecParam;
    *minVersion = c->minVersion;
    return errSecSuccess;
}

OSStatus SSLGetProtocolVersionMax(SSLContextRef context, SSLProtocol *maxVersion) {
    CONTEXT(context);
    if (maxVersion == NULL)
        return errSecParam;
    *maxVersion = c->maxVersion;
    return errSecSuccess;
}

/* The older form, one version at a time: the enabled ones are the range
 * from the lowest to the highest. */
OSStatus SSLSetProtocolVersionEnabled(SSLContextRef context, SSLProtocol protocol, Boolean enable) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    static const SSLProtocol order[] = { kSSLProtocol3, kTLSProtocol1, kTLSProtocol11, kTLSProtocol12, kTLSProtocol13 };
    enum { kCount = sizeof(order) / sizeof(*order) };
    Boolean on[kCount];
    for (int i = 0; i < kCount; i++)
        on[i] = wireVersion(order[i]) >= wireVersion(c->minVersion) && wireVersion(order[i]) <= wireVersion(c->maxVersion);
    if (protocol == kSSLProtocolAll) {
        for (int i = 0; i < kCount; i++)
            on[i] = enable;
    } else {
        int found = -1;
        for (int i = 0; i < kCount; i++)
            if (order[i] == protocol)
                found = i;
        if (found < 0)
            return errSecParam;
        on[found] = enable;
    }
    int low = -1, high = -1;
    for (int i = 0; i < kCount; i++)
        if (on[i]) {
            if (low < 0)
                low = i;
            high = i;
        }
    if (low < 0)
        return errSecParam;
    return setVersions(c, order[low], order[high]);
}

OSStatus SSLGetProtocolVersionEnabled(SSLContextRef context, SSLProtocol protocol, Boolean *enable) {
    CONTEXT(context);
    if (enable == NULL || wireVersion(protocol) < 0)
        return errSecParam;
    *enable = wireVersion(protocol) >= wireVersion(c->minVersion) && wireVersion(protocol) <= wireVersion(c->maxVersion);
    return errSecSuccess;
}

OSStatus SSLGetNegotiatedProtocolVersion(SSLContextRef context, SSLProtocol *protocol) {
    CONTEXT(context);
    if (protocol == NULL)
        return errSecParam;
    *protocol = c->state == kSSLConnected ? protocolOf(L.SSL_version(c->ssl)) : kSSLProtocolUnknown;
    return errSecSuccess;
}

/* A server's Diffie-Hellman group: libssl chooses one as strong as the
 * server's key (and TLS 1.3's named groups), whatever parameters are given. */
OSStatus SSLSetDiffieHellmanParams(SSLContextRef context, const void *dhParams, size_t dhParamsLen) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    (void)dhParams; (void)dhParamsLen;
    if (c->side != kSSLServerSide)
        return errSecParam;
    L.SSL_ctrl(c->ssl, SSL_CTRL_SET_DH_AUTO, 1, NULL);
    return errSecSuccess;
}

/* ---- Cipher suites, by their IANA numbers ---- */

OSStatus SSLGetNumberEnabledCiphers(SSLContextRef context, size_t *numCiphers) {
    CONTEXT(context);
    if (numCiphers == NULL)
        return errSecParam;
    OPENSSL_STACK *ciphers = L.SSL_get_ciphers(c->ssl);
    *numCiphers = ciphers != NULL ? (size_t)L.OPENSSL_sk_num(ciphers) : 0;
    return errSecSuccess;
}

OSStatus SSLGetEnabledCiphers(SSLContextRef context, SSLCipherSuite *ciphers, size_t *numCiphers) {
    CONTEXT(context);
    if (numCiphers == NULL)
        return errSecParam;
    OPENSSL_STACK *list = L.SSL_get_ciphers(c->ssl);
    int count = list != NULL ? L.OPENSSL_sk_num(list) : 0;
    if (*numCiphers < (size_t)count || (ciphers == NULL && count > 0))
        return errSSLBufferOverflow;
    for (int i = 0; i < count; i++)
        ciphers[i] = (SSLCipherSuite)L.SSL_CIPHER_get_protocol_id(L.OPENSSL_sk_value(list, i));
    *numCiphers = (size_t)count;
    return errSecSuccess;
}

static Boolean appendName(char **list, size_t *length, const char *name) {
    size_t n = strlen(name);
    char *grown = realloc(*list, *length + n + 2);
    if (grown == NULL)
        return false;
    if (*length > 0)
        grown[(*length)++] = ':';
    memcpy(grown + *length, name, n + 1);
    *length += n;
    *list = grown;
    return true;
}

/* TLS 1.3's suites (0x13xx) and the earlier ones are libssl's two lists;
 * numbers libssl does not know are left out. */
OSStatus SSLSetEnabledCiphers(SSLContextRef context, const SSLCipherSuite *ciphers, size_t numCiphers) {
    CONTEXT(context);
    BEFORE_HANDSHAKE();
    if (ciphers == NULL || numCiphers == 0)
        return errSecParam;
    char *older = NULL, *tls13 = NULL;
    size_t olderLength = 0, tls13Length = 0;
    Boolean ok = true;
    for (size_t i = 0; ok && i < numCiphers; i++) {
        unsigned char id[2] = { (unsigned char)(ciphers[i] >> 8), (unsigned char)ciphers[i] };
        const SSL_CIPHER *cipher = L.SSL_CIPHER_find(c->ssl, id);
        if (cipher == NULL)
            continue;
        if (id[0] == 0x13)
            ok = appendName(&tls13, &tls13Length, L.SSL_CIPHER_get_name(cipher));
        else
            ok = appendName(&older, &olderLength, L.SSL_CIPHER_get_name(cipher));
    }
    OSStatus status = errSecSuccess;
    if (!ok)
        status = errSecAllocate;
    else if (older == NULL && tls13 == NULL)
        status = errSSLBadCipherSuite;
    else {
        if (L.SSL_set_cipher_list(c->ssl, older != NULL ? older : "") != 1 && older != NULL)
            status = errSSLBadCipherSuite;
        if (status == errSecSuccess && L.SSL_set_ciphersuites(c->ssl, tls13 != NULL ? tls13 : "") != 1)
            status = errSSLBadCipherSuite;
    }
    free(older);
    free(tls13);
    return status;
}

OSStatus SSLGetNegotiatedCipher(SSLContextRef context, SSLCipherSuite *cipherSuite) {
    CONTEXT(context);
    if (cipherSuite == NULL)
        return errSecParam;
    const SSL_CIPHER *cipher = c->state == kSSLConnected ? L.SSL_get_current_cipher(c->ssl) : NULL;
    if (cipher == NULL)
        return errSSLSessionNotFound;
    *cipherSuite = (SSLCipherSuite)L.SSL_CIPHER_get_protocol_id(cipher);
    return errSecSuccess;
}

/* ---- Records through the caller's I/O functions ---- */

/* Hands the records waiting to the write function: errSecSuccess when all
 * are out, errSSLWouldBlock when it took only part of them. */
static OSStatus flushOut(struct SSLContext *c) {
    while (c->outLength > 0) {
        if (c->writeFunc == NULL)
            return c->ioError = errSSLClosedAbort;
        size_t length = c->outLength;
        OSStatus status = c->writeFunc(c->connection, c->out, &length);
        if (length > c->outLength)
            length = c->outLength;
        memmove(c->out, c->out + length, c->outLength - length);
        c->outLength -= length;
        if (status == errSSLWouldBlock || (status == errSecSuccess && length == 0))
            return c->outLength > 0 ? errSSLWouldBlock : errSecSuccess;
        if (status != errSecSuccess)
            return c->ioError = status;
    }
    return errSecSuccess;
}

static int bioWrite(BIO *bio, const char *data, size_t length, size_t *written) {
    struct SSLContext *c = L.BIO_get_data(bio);
    L.BIO_clear_flags(bio, BIO_FLAGS_READ | BIO_FLAGS_WRITE | BIO_FLAGS_IO_SPECIAL | BIO_FLAGS_SHOULD_RETRY);
    if (c->outLength + length > c->outCapacity) {
        size_t capacity = c->outCapacity > 0 ? c->outCapacity : 16384;
        while (capacity < c->outLength + length)
            capacity *= 2;
        uint8_t *grown = realloc(c->out, capacity);
        if (grown == NULL)
            return 0;
        c->out = grown;
        c->outCapacity = capacity;
    }
    memcpy(c->out + c->outLength, data, length);
    c->outLength += length;
    *written = length;
    return 1;
}

static int bioRead(BIO *bio, char *data, size_t length, size_t *readBytes) {
    struct SSLContext *c = L.BIO_get_data(bio);
    L.BIO_clear_flags(bio, BIO_FLAGS_READ | BIO_FLAGS_WRITE | BIO_FLAGS_IO_SPECIAL | BIO_FLAGS_SHOULD_RETRY);
    /* What was written goes out first: the peer answers it. */
    OSStatus status = flushOut(c);
    if (status == errSSLWouldBlock) {
        L.BIO_set_flags(bio, BIO_FLAGS_READ | BIO_FLAGS_SHOULD_RETRY);
        return 0;
    }
    if (status != errSecSuccess)
        return 0;
    if (c->readFunc == NULL) {
        c->ioError = errSSLClosedAbort;
        return 0;
    }
    size_t got = length;
    status = c->readFunc(c->connection, data, &got);
    if (got > length)
        got = length;
    if (got > 0) {
        *readBytes = got;
        return 1;
    }
    if (status == errSSLWouldBlock || status == errSecSuccess)
        L.BIO_set_flags(bio, BIO_FLAGS_READ | BIO_FLAGS_SHOULD_RETRY);
    else
        c->ioError = status;
    return 0;
}

static long bioCtrl(BIO *bio, int command, long number, void *pointer) {
    struct SSLContext *c = L.BIO_get_data(bio);
    (void)number; (void)pointer;
    switch (command) {
    case BIO_CTRL_FLUSH:
        (void)flushOut(c);
        return 1;
    case BIO_CTRL_WPENDING:
        return (long)c->outLength;
    default:
        return 0;
    }
}

/* ---- The peer's certificates ---- */

static SecCertificateRef certificateOf(X509 *x) {
    unsigned char *der = NULL;
    int length = L.i2d_X509(x, &der);
    if (length <= 0)
        return NULL;
    CFDataRef data = CFDataCreate(NULL, der, length);
    L.CRYPTO_free(der, __FILE__, __LINE__);
    SecCertificateRef certificate = data != NULL ? SecCertificateCreateWithData(NULL, data) : NULL;
    if (data != NULL)
        CFRelease(data);
    return certificate;
}

static void keepPeerCertificates(struct SSLContext *c, X509_STORE_CTX *store) {
    CFMutableArrayRef certificates = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    X509 *leaf = L.X509_STORE_CTX_get0_cert(store);
    OPENSSL_STACK *sent = L.X509_STORE_CTX_get0_untrusted(store);
    int count = sent != NULL ? L.OPENSSL_sk_num(sent) : 0;
    SecCertificateRef certificate;
    if (leaf != NULL && (certificate = certificateOf(leaf)) != NULL) {
        CFArrayAppendValue(certificates, certificate);
        CFRelease(certificate);
    }
    for (int i = 0; i < count; i++) {
        X509 *x = L.OPENSSL_sk_value(sent, i);
        if (x == leaf || (certificate = certificateOf(x)) == NULL)
            continue;
        if (!CFArrayContainsValue(certificates, CFRangeMake(0, CFArrayGetCount(certificates)), certificate))
            CFArrayAppendValue(certificates, certificate);
        CFRelease(certificate);
    }
    if (c->peerCertificates != NULL)
        CFRelease(c->peerCertificates);
    c->peerCertificates = certificates;
}

static SecTrustRef peerTrust(struct SSLContext *c) {
    if (c->peerCertificates == NULL || CFArrayGetCount(c->peerCertificates) == 0)
        return NULL;
    CFStringRef name = c->peerName != NULL ? CFStringCreateWithCString(NULL, c->peerName, kCFStringEncodingUTF8) : NULL;
    SecPolicyRef policy = SecPolicyCreateSSL(c->side == kSSLClientSide, name);
    SecTrustRef trust = NULL;
    if (policy != NULL)
        (void)SecTrustCreateWithCertificates(c->peerCertificates, policy, &trust);
    if (policy != NULL)
        CFRelease(policy);
    if (name != NULL)
        CFRelease(name);
    return trust;
}

/* errSecSuccess when the peer's chain is accepted (a server's for a client,
 * a client's for a server, by SecPolicyCreateSSL), or the error the
 * handshake ends with. */
static OSStatus checkServer(struct SSLContext *c) {
    SecTrustRef trust = peerTrust(c);
    if (trust == NULL)
        return errSSLBadCert;
    SecTrustResultType result = kSecTrustResultInvalid;
    OSStatus status = SecTrustEvaluate(trust, &result);
    if (status == errSecSuccess && (result == kSecTrustResultProceed || result == kSecTrustResultUnspecified)) {
        CFRelease(trust);
        return errSecSuccess;
    }
    CFArrayRef failures = status == errSecSuccess ? _SecTrustCopyFailures(trust) : NULL;
    CFRelease(trust);
    if (failures == NULL)
        return errSSLXCertChainInvalid;
    /* The failures the caller did not allow; the error is the first of a
     * wrong name, a date, an unknown root, the rest. */
    Boolean name = false, expired = false, early = false, root = false, other = false;
    for (CFIndex i = 0; i < CFArrayGetCount(failures); i++) {
        OSStatus failure = 0;
        CFNumberGetValue(CFArrayGetValueAtIndex(failures, i), kCFNumberSInt32Type, &failure);
        switch (failure) {
        case errSecHostNameMismatch:
            name = true;
            break;
        case errSecCertificateExpired:
            expired |= !(c->allowsExpiredCerts || c->allowsExpiredRoots);
            break;
        case errSecCertificateNotValidYet:
            early |= !(c->allowsExpiredCerts || c->allowsExpiredRoots);
            break;
        case errSecNotTrusted:
            root |= !c->allowsAnyRoot;
            break;
        case errSecCreateChainFailed:
            other |= !c->allowsAnyRoot;
            break;
        default:
            other = true;
            break;
        }
    }
    OSStatus refused = name ? errSSLHostNameMismatch : expired ? errSSLCertExpired : early ? errSSLCertNotYetValid
                     : root ? errSSLUnknownRootCert : other ? errSSLXCertChainInvalid : errSecSuccess;
    if (refused == errSecSuccess && CFArrayGetCount(failures) == 0)
        refused = errSSLXCertChainInvalid;
    CFRelease(failures);
    return refused;
}

/* libssl's verification, in place of its own: the peer's certificates are
 * kept, then checked here, or left to the caller. */
static int verifyPeer(X509_STORE_CTX *store, void *arg) {
    struct SSLContext *c = arg;
    keepPeerCertificates(c, store);
    if (c->side == kSSLClientSide && c->options[kSSLSessionOptionBreakOnServerAuth]) {
        if (!c->authSuspended) {
            int index = L.SSL_get_ex_data_X509_STORE_CTX_idx();
            SSL *ssl = index >= 0 ? L.X509_STORE_CTX_get_ex_data(store, index) : NULL;
            if (ssl != NULL) {
                c->authSuspended = true;
                return L.SSL_ctrl(ssl, SSL_CTRL_SET_RETRY_VERIFY, 0, NULL) > 0;
            }
        }
        /* Resumed: the caller has checked the chain. */
        L.X509_STORE_CTX_set_error(store, X509_V_OK);
        return 1;
    }
    /* A server checks a client's certificates when it asks for them, unless
       the caller checks them after the handshake. */
    if ((c->side == kSSLServerSide && (c->clientAuth == kNeverAuthenticate || c->options[kSSLSessionOptionBreakOnClientAuth])) ||
        (c->side == kSSLClientSide && !c->enableCertVerify)) {
        L.X509_STORE_CTX_set_error(store, X509_V_OK);
        return 1;
    }
    OSStatus status = checkServer(c);
    if (status != errSecSuccess) {
        c->verifyError = status;
        L.X509_STORE_CTX_set_error(store, X509_V_ERR_APPLICATION_VERIFICATION);
        return 0;
    }
    L.X509_STORE_CTX_set_error(store, X509_V_OK);
    return 1;
}

/* After a libssl call that failed with error: SecureTransport's status. */
static OSStatus statusFor(struct SSLContext *c, int error) {
    switch (error) {
    case SSL_ERROR_WANT_READ:
    case SSL_ERROR_WANT_WRITE:
        if (c->ioError == errSecSuccess)
            return errSSLWouldBlock;
        break;
    case SSL_ERROR_ZERO_RETURN:
        c->state = kSSLClosed;
        return errSSLClosedGraceful;
    default:
        break;
    }
    if (c->verifyError != errSecSuccess) {
        c->state = kSSLAborted;
        return c->verifyError;
    }
    Boolean handshaking = c->state == kSSLHandshake;
    switch (c->ioError) {
    case errSecSuccess:
        c->state = kSSLAborted;
        return handshaking ? errSSLNegotiation : errSSLProtocol;
    case errSSLClosedGraceful:
    case errSSLClosedNoNotify:
        /* The connection ended without TLS's close_notify. */
        c->state = kSSLAborted;
        return errSSLClosedNoNotify;
    default:
        c->state = kSSLAborted;
        return c->ioError == errSSLClosedAbort ? errSSLClosedAbort : c->ioError;
    }
}

OSStatus SSLHandshake(SSLContextRef context) {
    CONTEXT(context);
    switch (c->state) {
    case kSSLConnected:
        return flushOut(c);
    case kSSLClosed:
        return errSSLClosedGraceful;
    case kSSLAborted:
        return errSSLClosedAbort;
    default:
        break;
    }
    if (c->readFunc == NULL || c->writeFunc == NULL)
        return errSecParam;
    c->pendingBreak = errSecSuccess;
    /* The caller has checked the client: the connection opens. */
    if (c->clientAuthPending) {
        c->clientAuthPending = false;
        c->state = kSSLConnected;
        OSStatus flushed = flushOut(c);
        return flushed == errSSLWouldBlock ? errSecSuccess : flushed;
    }
    if (c->certRequested)
        c->certAnswered = true;
    c->state = kSSLHandshake;
    c->ioError = errSecSuccess;
    L.ERR_clear_error();
    int result = L.SSL_do_handshake(c->ssl);
    OSStatus flushed = flushOut(c);
    if (result == 1) {
        if (c->side == kSSLServerSide && c->options[kSSLSessionOptionBreakOnClientAuth] && c->peerCertificates != NULL) {
            c->clientAuthPending = true;
            return c->pendingBreak = errSSLClientAuthCompleted;
        }
        c->state = kSSLConnected;
        return flushed == errSSLWouldBlock ? errSecSuccess : flushed;
    }
    int error = L.SSL_get_error(c->ssl, result);
    if (error == SSL_ERROR_WANT_RETRY_VERIFY)
        return c->pendingBreak = errSSLServerAuthCompleted;
    if (error == SSL_ERROR_WANT_X509_LOOKUP && c->certRequested)
        return c->pendingBreak = errSSLClientCertRequested;
    OSStatus status = statusFor(c, error);
    if (status == errSSLNegotiation || status == errSSLProtocol)
        status = c->verifyError != errSecSuccess ? c->verifyError : errSSLPeerHandshakeFail;
    return status;
}

OSStatus SSLRead(SSLContextRef context, void *data, size_t dataLength, size_t *processed) {
    CONTEXT(context);
    if (processed == NULL || (data == NULL && dataLength > 0))
        return errSecParam;
    *processed = 0;
    /* A break is the caller's to end, with SSLHandshake. */
    if (c->pendingBreak != errSecSuccess)
        return c->pendingBreak;
    if (c->state == kSSLIdle || c->state == kSSLHandshake) {
        OSStatus status = SSLHandshake(c);
        if (status != errSecSuccess)
            return status;
    }
    if (c->state == kSSLClosed)
        return errSSLClosedGraceful;
    if (c->state == kSSLAborted)
        return errSSLClosedAbort;
    if (dataLength == 0)
        return errSecSuccess;
    c->ioError = errSecSuccess;
    L.ERR_clear_error();
    size_t got = 0;
    OSStatus status = errSecSuccess;
    while (got < dataLength) {
        size_t n = 0;
        int result = L.SSL_read_ex(c->ssl, (uint8_t *)data + got, dataLength - got, &n);
        if (result == 1) {
            got += n;
            /* More only from what is already here: the read function may block. */
            if (L.SSL_pending(c->ssl) <= 0)
                break;
            continue;
        }
        status = statusFor(c, L.SSL_get_error(c->ssl, result));
        break;
    }
    (void)flushOut(c);                /* libssl's answers (key updates, alerts) */
    *processed = got;
    return got > 0 ? errSecSuccess : status;
}

OSStatus SSLWrite(SSLContextRef context, const void *data, size_t dataLength, size_t *processed) {
    CONTEXT(context);
    if (processed == NULL || (data == NULL && dataLength > 0))
        return errSecParam;
    *processed = 0;
    if (c->pendingBreak != errSecSuccess)
        return c->pendingBreak;
    if (c->state == kSSLIdle || c->state == kSSLHandshake) {
        OSStatus status = SSLHandshake(c);
        if (status != errSecSuccess)
            return status;
    }
    if (c->state == kSSLClosed)
        return errSSLClosedGraceful;
    if (c->state == kSSLAborted)
        return errSSLClosedAbort;
    /* What an earlier call took and could not send goes first. */
    OSStatus status = flushOut(c);
    if (status != errSecSuccess || dataLength == 0)
        return status;
    c->ioError = errSecSuccess;
    L.ERR_clear_error();
    size_t written = 0;
    int result = L.SSL_write_ex(c->ssl, data, dataLength, &written);
    if (result != 1)
        return statusFor(c, L.SSL_get_error(c->ssl, result));
    *processed = written;
    /* Taken: errSSLWouldBlock says the records wait for SSLWrite(NULL, 0). */
    return flushOut(c);
}

OSStatus SSLClose(SSLContextRef context) {
    CONTEXT(context);
    if (c->state == kSSLConnected || c->state == kSSLHandshake) {
        L.ERR_clear_error();
        (void)L.SSL_shutdown(c->ssl);  /* close_notify */
        (void)flushOut(c);
    }
    if (c->state != kSSLAborted)
        c->state = kSSLClosed;
    return errSecSuccess;
}

OSStatus SSLGetBufferedReadSize(SSLContextRef context, size_t *bufferSize) {
    CONTEXT(context);
    if (bufferSize == NULL)
        return errSecParam;
    int pending = c->state == kSSLConnected ? L.SSL_pending(c->ssl) : 0;
    *bufferSize = pending > 0 ? (size_t)pending : 0;
    return errSecSuccess;
}

OSStatus SSLCopyPeerTrust(SSLContextRef context, SecTrustRef *trust) {
    CONTEXT(context);
    if (trust == NULL)
        return errSecParam;
    *trust = peerTrust(c);
    return errSecSuccess;
}

OSStatus SSLCopyPeerCertificates(SSLContextRef context, CFArrayRef *certs) {
    CONTEXT(context);
    if (certs == NULL)
        return errSecParam;
    *certs = c->peerCertificates != NULL ? CFArrayCreateCopy(NULL, c->peerCertificates) : NULL;
    return errSecSuccess;
}
