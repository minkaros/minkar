/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Keys and certificates on libcrypto (OpenSSL 3), which is built after
 * the frameworks: it is opened when a key or certificate is first made,
 * and its functions looked up by name.
 */

#include "Security.h"
#include "SecInternal.h"
#include <dlfcn.h>

#define kLibCrypto "/usr/lib/libcrypto.3.dylib"

typedef struct bio_st BIO;
typedef struct PKCS12_st PKCS12;
typedef struct stack_st OPENSSL_STACK;
typedef struct x509_st X509;
typedef struct X509_name_st X509_NAME;
typedef struct evp_pkey_ctx_st EVP_PKEY_CTX;
typedef struct evp_md_st EVP_MD;
typedef struct evp_md_ctx_st EVP_MD_CTX;
typedef struct bignum_st BIGNUM;
/* OpenSSL 3's parameters (core.h), for EVP_PKEY_fromdata: the structure,
   the types and the selections are those of the tree's OpenSSL headers
   (BSD/usr.bin/openssl/dist/include/openssl/core.h, core_dispatch.h,
   evp.h; Apache-2.0). */
struct ossl_param_st {
    const char *key;
    unsigned int data_type;
    void *data;
    size_t data_size;
    size_t return_size;
};
enum { OSSL_PARAM_UNSIGNED_INTEGER = 2, OSSL_PARAM_UTF8_STRING = 4, OSSL_PARAM_OCTET_STRING = 5 };
enum { EVP_PKEY_PUBLIC_KEY = 0x86, EVP_PKEY_KEYPAIR = 0x87 };

enum { EVP_PKEY_RSA = 6, EVP_PKEY_DSA = 116, EVP_PKEY_EC = 408 };
enum { RSA_PKCS1_PADDING = 1, RSA_NO_PADDING = 3, RSA_PKCS1_OAEP_PADDING = 4, RSA_PKCS1_PSS_PADDING = 6 };
/* PSS: the salt as long as the digest. */
enum { RSA_PSS_SALTLEN_DIGEST = -1 };
enum { NID_commonName = 13 };

static struct {
    void *image;
    BIO *(*BIO_new_mem_buf)(const void *, int);
    int (*BIO_free)(BIO *);
    EVP_PKEY *(*PEM_read_bio_PrivateKey)(BIO *, EVP_PKEY **, void *, void *);
    EVP_PKEY *(*PEM_read_bio_PUBKEY)(BIO *, EVP_PKEY **, void *, void *);
    X509 *(*PEM_read_bio_X509)(BIO *, X509 **, void *, void *);
    EVP_PKEY *(*d2i_PUBKEY)(EVP_PKEY **, const unsigned char **, long);
    EVP_PKEY *(*d2i_AutoPrivateKey)(EVP_PKEY **, const unsigned char **, long);
    X509 *(*d2i_X509)(X509 **, const unsigned char **, long);
    int (*i2d_X509)(X509 *, unsigned char **);
    int (*i2d_PUBKEY)(EVP_PKEY *, unsigned char **);
    void (*X509_free)(X509 *);
    EVP_PKEY *(*X509_get_pubkey)(X509 *);
    X509_NAME *(*X509_get_subject_name)(const X509 *);
    int (*X509_NAME_get_text_by_NID)(X509_NAME *, int, char *, int);
    void (*EVP_PKEY_free)(EVP_PKEY *);
    int (*EVP_PKEY_get_id)(const EVP_PKEY *);
    int (*EVP_PKEY_get_bits)(const EVP_PKEY *);
    int (*EVP_PKEY_get_size)(const EVP_PKEY *);
    EVP_PKEY_CTX *(*EVP_PKEY_CTX_new)(EVP_PKEY *, void *);
    void (*EVP_PKEY_CTX_free)(EVP_PKEY_CTX *);
    int (*EVP_PKEY_decrypt_init)(EVP_PKEY_CTX *);
    int (*EVP_PKEY_decrypt)(EVP_PKEY_CTX *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*EVP_PKEY_encrypt_init)(EVP_PKEY_CTX *);
    int (*EVP_PKEY_encrypt)(EVP_PKEY_CTX *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*EVP_PKEY_CTX_set_rsa_padding)(EVP_PKEY_CTX *, int);
    int (*EVP_PKEY_verify_init)(EVP_PKEY_CTX *);
    int (*EVP_PKEY_verify)(EVP_PKEY_CTX *, const unsigned char *, size_t, const unsigned char *, size_t);
    int (*EVP_PKEY_CTX_set_signature_md)(EVP_PKEY_CTX *, const EVP_MD *);
    const EVP_MD *(*EVP_get_digestbyname)(const char *);
    EVP_MD_CTX *(*EVP_MD_CTX_new)(void);
    void (*EVP_MD_CTX_free)(EVP_MD_CTX *);
    int (*EVP_DigestVerifyInit)(EVP_MD_CTX *, EVP_PKEY_CTX **, const EVP_MD *, void *, EVP_PKEY *);
    int (*EVP_DigestVerify)(EVP_MD_CTX *, const unsigned char *, size_t, const unsigned char *, size_t);
    int (*EVP_PKEY_sign_init)(EVP_PKEY_CTX *);
    int (*EVP_PKEY_sign)(EVP_PKEY_CTX *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*EVP_DigestSignInit)(EVP_MD_CTX *, EVP_PKEY_CTX **, const EVP_MD *, void *, EVP_PKEY *);
    int (*EVP_DigestSign)(EVP_MD_CTX *, unsigned char *, size_t *, const unsigned char *, size_t);
    int (*EVP_PKEY_CTX_set_rsa_pss_saltlen)(EVP_PKEY_CTX *, int);
    int (*i2d_PublicKey)(const EVP_PKEY *, unsigned char **);
    int (*i2d_PrivateKey)(const EVP_PKEY *, unsigned char **);
    int (*EVP_PKEY_get_bn_param)(const EVP_PKEY *, const char *, BIGNUM **);
    int (*BN_bn2binpad)(const BIGNUM *, unsigned char *, int);
    void (*BN_clear_free)(BIGNUM *);
    EVP_PKEY *(*d2i_PublicKey)(int, EVP_PKEY **, const unsigned char **, long);
    EVP_PKEY *(*d2i_PrivateKey)(int, EVP_PKEY **, const unsigned char **, long);
    EVP_PKEY_CTX *(*EVP_PKEY_CTX_new_from_name)(void *, const char *, const char *);
    int (*EVP_PKEY_fromdata_init)(EVP_PKEY_CTX *);
    int (*EVP_PKEY_fromdata)(EVP_PKEY_CTX *, EVP_PKEY **, int, struct ossl_param_st *);
    EVP_PKEY *(*EVP_PKEY_Q_keygen)(void *, const char *, const char *, ...);
    PKCS12 *(*d2i_PKCS12)(PKCS12 **, const unsigned char **, long);
    void (*PKCS12_free)(PKCS12 *);
    int (*PKCS12_verify_mac)(PKCS12 *, const char *, int);
    int (*PKCS12_parse)(PKCS12 *, const char *, EVP_PKEY **, X509 **, OPENSSL_STACK **);
    int (*OPENSSL_sk_num)(const OPENSSL_STACK *);
    void *(*OPENSSL_sk_value)(const OPENSSL_STACK *, int);
    void (*OPENSSL_sk_free)(OPENSSL_STACK *);
} C;

static pthread_once_t sCryptoOnce = PTHREAD_ONCE_INIT;

#define LOAD(name) if ((*(void **)&C.name = dlsym(C.image, #name)) == NULL) ok = 0

static void loadCrypto(void) {
    int ok = 1;
    C.image = dlopen(kLibCrypto, RTLD_LAZY | RTLD_LOCAL);
    if (C.image == NULL)
        return;
    LOAD(BIO_new_mem_buf); LOAD(BIO_free); LOAD(PEM_read_bio_PrivateKey); LOAD(PEM_read_bio_PUBKEY); LOAD(PEM_read_bio_X509);
    LOAD(d2i_PUBKEY); LOAD(d2i_AutoPrivateKey); LOAD(d2i_X509); LOAD(i2d_X509); LOAD(i2d_PUBKEY); LOAD(X509_free);
    LOAD(X509_get_pubkey); LOAD(X509_get_subject_name); LOAD(X509_NAME_get_text_by_NID); LOAD(EVP_PKEY_free);
    LOAD(EVP_PKEY_get_id); LOAD(EVP_PKEY_get_bits); LOAD(EVP_PKEY_get_size); LOAD(EVP_PKEY_CTX_new); LOAD(EVP_PKEY_CTX_free);
    LOAD(EVP_PKEY_decrypt_init); LOAD(EVP_PKEY_decrypt); LOAD(EVP_PKEY_encrypt_init); LOAD(EVP_PKEY_encrypt);
    LOAD(EVP_PKEY_CTX_set_rsa_padding); LOAD(EVP_PKEY_verify_init); LOAD(EVP_PKEY_verify); LOAD(EVP_PKEY_CTX_set_signature_md);
    LOAD(EVP_get_digestbyname); LOAD(EVP_MD_CTX_new); LOAD(EVP_MD_CTX_free); LOAD(EVP_DigestVerifyInit); LOAD(EVP_DigestVerify);
    LOAD(EVP_PKEY_sign_init); LOAD(EVP_PKEY_sign); LOAD(EVP_DigestSignInit); LOAD(EVP_DigestSign);
    LOAD(EVP_PKEY_CTX_set_rsa_pss_saltlen); LOAD(i2d_PublicKey); LOAD(i2d_PrivateKey); LOAD(EVP_PKEY_get_bn_param);
    LOAD(BN_bn2binpad); LOAD(BN_clear_free);
    LOAD(d2i_PublicKey); LOAD(d2i_PrivateKey); LOAD(EVP_PKEY_CTX_new_from_name); LOAD(EVP_PKEY_fromdata_init);
    LOAD(EVP_PKEY_fromdata);
    LOAD(EVP_PKEY_Q_keygen); LOAD(d2i_PKCS12); LOAD(PKCS12_free); LOAD(PKCS12_verify_mac); LOAD(PKCS12_parse);
    LOAD(OPENSSL_sk_num); LOAD(OPENSSL_sk_value); LOAD(OPENSSL_sk_free);
    if (!ok) {
        dlclose(C.image);
        C.image = NULL;
    }
}

Boolean _SecCryptoAvailable(void) {
    pthread_once(&sCryptoOnce, loadCrypto);
    return C.image != NULL;
}

/* ---- Keys ---- */

const CFStringRef kSecKeyAlgorithmRSAEncryptionRaw = CFSTR("algid:encrypt:RSA:raw");
const CFStringRef kSecKeyAlgorithmRSAEncryptionPKCS1 = CFSTR("algid:encrypt:RSA:PKCS1");
const CFStringRef kSecKeyAlgorithmRSAEncryptionOAEPSHA1 = CFSTR("algid:encrypt:RSA:OAEP:SHA1");
const CFStringRef kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256 = CFSTR("algid:sign:RSA:message-PKCS1v15:SHA256");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA256 = CFSTR("algid:sign:RSA:digest-PKCS1v15:SHA256");
/* Values as in the reference platform's open-source Security (APSL). */
const CFStringRef kSecKeyAlgorithmECDSASignatureDigestX962SHA1 = CFSTR("algid:sign:ECDSA:digest-X962:SHA1");
const CFStringRef kSecKeyAlgorithmECDSASignatureDigestX962SHA256 = CFSTR("algid:sign:ECDSA:digest-X962:SHA256");
const CFStringRef kSecKeyAlgorithmECDSASignatureDigestX962SHA384 = CFSTR("algid:sign:ECDSA:digest-X962:SHA384");
const CFStringRef kSecKeyAlgorithmECDSASignatureDigestX962SHA512 = CFSTR("algid:sign:ECDSA:digest-X962:SHA512");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPKCS1v15Raw = CFSTR("algid:sign:RSA:digest-PKCS1v15");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA1 = CFSTR("algid:sign:RSA:digest-PKCS1v15:SHA1");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA384 = CFSTR("algid:sign:RSA:digest-PKCS1v15:SHA384");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA512 = CFSTR("algid:sign:RSA:digest-PKCS1v15:SHA512");
const CFStringRef kSecKeyAlgorithmRSASignatureRaw = CFSTR("algid:sign:RSA:raw");
const CFStringRef kSecKeyAlgorithmECDSASignatureMessageX962SHA256 = CFSTR("algid:sign:ECDSA:message-X962:SHA256");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPSSSHA1 = CFSTR("algid:sign:RSA:digest-PSS:SHA1:SHA1:20");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPSSSHA256 = CFSTR("algid:sign:RSA:digest-PSS:SHA256:SHA256:32");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPSSSHA384 = CFSTR("algid:sign:RSA:digest-PSS:SHA384:SHA384:48");
const CFStringRef kSecKeyAlgorithmRSASignatureDigestPSSSHA512 = CFSTR("algid:sign:RSA:digest-PSS:SHA512:SHA512:64");
const CFStringRef kSecAttrKeyType = CFSTR("type");
const CFStringRef kSecAttrKeyTypeRSA = CFSTR("42");
const CFStringRef kSecAttrKeyTypeDSA = CFSTR("43");
const CFStringRef kSecAttrKeyTypeEC = CFSTR("73");
const CFStringRef kSecAttrKeyTypeECSECPrimeRandom = CFSTR("73");
const CFStringRef kSecAttrKeyClass = CFSTR("kcls");
const CFStringRef kSecAttrKeyClassPublic = CFSTR("0");
const CFStringRef kSecAttrKeyClassPrivate = CFSTR("1");
const CFStringRef kSecAttrKeySizeInBits = CFSTR("bsiz");
/* The strings of these, from the tree's APSL Security
   (OSX/sec/Security/SecItemConstants.c and, for the PKCS #12 ones,
   OSX/libsecurity_keychain/lib/SecImportExport.c). */
const CFStringRef kSecAttrKeyClassSymmetric = CFSTR("2");
const CFStringRef kSecAttrApplicationLabel = CFSTR("klbl");
const CFStringRef kSecAttrApplicationTag = CFSTR("atag");
const CFStringRef kSecAttrEffectiveKeySize = CFSTR("esiz");
const CFStringRef kSecAttrIsPermanent = CFSTR("perm");
const CFStringRef kSecAttrIsSensitive = CFSTR("sens");
const CFStringRef kSecAttrIsExtractable = CFSTR("extr");
const CFStringRef kSecAttrCanEncrypt = CFSTR("encr");
const CFStringRef kSecAttrCanDecrypt = CFSTR("decr");
const CFStringRef kSecAttrCanSign = CFSTR("sign");
const CFStringRef kSecAttrTokenID = CFSTR("tkid");
const CFStringRef kSecAttrTokenIDSecureEnclave = CFSTR("com.apple.setoken");
const CFStringRef kSecPrivateKeyAttrs = CFSTR("private");
const CFStringRef kSecPublicKeyAttrs = CFSTR("public");
const CFStringRef kSecImportExportPassphrase = CFSTR("passphrase");
const CFStringRef kSecImportItemIdentity = CFSTR("identity");
const CFStringRef kSecImportItemCertChain = CFSTR("chain");

struct __SecKey {
    CFRuntimeBase base;
    EVP_PKEY *pkey;
    Boolean isPrivate;
};

static void keyFinalize(CFTypeRef cf) {
    struct __SecKey *k = (struct __SecKey *)cf;
    if (k->pkey != NULL)
        C.EVP_PKEY_free(k->pkey);
}

SEC_TYPE(SecKey, "SecKey", keyFinalize)

SecKeyRef _SecKeyCreateWithPKey(EVP_PKEY *pkey, Boolean isPrivate) {
    struct __SecKey *k = _SecCreateInstance(SecKeyGetTypeID(), sizeof(struct __SecKey));
    if (k == NULL) {
        C.EVP_PKEY_free(pkey);
        return NULL;
    }
    k->pkey = pkey;
    k->isPrivate = isPrivate;
    return k;
}

EVP_PKEY *_SecKeyGetPKey(SecKeyRef key) {
    return key != NULL ? ((struct __SecKey *)key)->pkey : NULL;
}

size_t SecKeyGetBlockSize(SecKeyRef key) {
    return key != NULL ? (size_t)C.EVP_PKEY_get_size(_SecKeyGetPKey(key)) : 0;
}

CFDictionaryRef SecKeyCopyAttributes(SecKeyRef key) {
    struct __SecKey *k = (struct __SecKey *)key;
    int id, bits;
    CFStringRef type;
    if (k == NULL)
        return NULL;
    id = C.EVP_PKEY_get_id(k->pkey);
    bits = C.EVP_PKEY_get_bits(k->pkey);
    type = id == EVP_PKEY_RSA ? kSecAttrKeyTypeRSA : id == EVP_PKEY_DSA ? kSecAttrKeyTypeDSA : kSecAttrKeyTypeEC;
    CFNumberRef size = CFNumberCreate(NULL, kCFNumberIntType, &bits);
    const void *keys[] = { kSecAttrKeyType, kSecAttrKeyClass, kSecAttrKeySizeInBits };
    const void *values[] = { type, k->isPrivate ? kSecAttrKeyClassPrivate : kSecAttrKeyClassPublic, size };
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(size);
    return attributes;
}

/* The public half, through its DER encoding. */
SecKeyRef SecKeyCopyPublicKey(SecKeyRef key) {
    struct __SecKey *k = (struct __SecKey *)key;
    unsigned char *der = NULL;
    if (k == NULL)
        return NULL;
    int length = C.i2d_PUBKEY(k->pkey, &der);
    if (length <= 0)
        return NULL;
    const unsigned char *p = der;
    EVP_PKEY *pub = C.d2i_PUBKEY(NULL, &p, length);
    free(der);
    return pub != NULL ? _SecKeyCreateWithPKey(pub, false) : NULL;
}

static void setError(CFErrorRef *error, OSStatus status) {
    if (error != NULL)
        *error = CFErrorCreate(NULL, kCFErrorDomainOSStatus, status, NULL);
}

static int paddingFor(SecKeyAlgorithm algorithm) {
    if (CFEqual(algorithm, kSecKeyAlgorithmRSAEncryptionRaw)) return RSA_NO_PADDING;
    if (CFEqual(algorithm, kSecKeyAlgorithmRSAEncryptionPKCS1)) return RSA_PKCS1_PADDING;
    if (CFEqual(algorithm, kSecKeyAlgorithmRSAEncryptionOAEPSHA1)) return RSA_PKCS1_OAEP_PADDING;
    return -1;
}

static CFDataRef keyCrypt(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef input, CFErrorRef *error, Boolean decrypt) {
    struct __SecKey *k = (struct __SecKey *)key;
    int padding = algorithm != NULL ? paddingFor(algorithm) : -1;
    EVP_PKEY_CTX *ctx;
    size_t length = 0;
    CFMutableDataRef output = NULL;

    if (k == NULL || input == NULL || padding < 0 || C.EVP_PKEY_get_id(k->pkey) != EVP_PKEY_RSA || (decrypt && !k->isPrivate)) {
        setError(error, padding < 0 ? errSecInvalidAlgorithm : errSecParam);
        return NULL;
    }
    ctx = C.EVP_PKEY_CTX_new(k->pkey, NULL);
    if (ctx != NULL && (decrypt ? C.EVP_PKEY_decrypt_init(ctx) : C.EVP_PKEY_encrypt_init(ctx)) > 0 &&
        C.EVP_PKEY_CTX_set_rsa_padding(ctx, padding) > 0 &&
        (decrypt ? C.EVP_PKEY_decrypt : C.EVP_PKEY_encrypt)(ctx, NULL, &length, CFDataGetBytePtr(input), (size_t)CFDataGetLength(input)) > 0) {
        output = CFDataCreateMutable(NULL, 0);
        CFDataSetLength(output, (CFIndex)length);
        if ((decrypt ? C.EVP_PKEY_decrypt : C.EVP_PKEY_encrypt)(ctx, CFDataGetMutableBytePtr(output), &length,
                                                              CFDataGetBytePtr(input), (size_t)CFDataGetLength(input)) > 0)
            CFDataSetLength(output, (CFIndex)length);
        else {
            CFRelease(output);
            output = NULL;
        }
    }
    if (ctx != NULL)
        C.EVP_PKEY_CTX_free(ctx);
    if (output == NULL)
        setError(error, errSecDecode);
    return output;
}

CFDataRef SecKeyCreateDecryptedData(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef ciphertext, CFErrorRef *error) {
    return keyCrypt(key, algorithm, ciphertext, error, true);
}

CFDataRef SecKeyCreateEncryptedData(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef plaintext, CFErrorRef *error) {
    return keyCrypt(key, algorithm, plaintext, error, false);
}

/* 1 verified, 0 not, -1 could not be checked. */
int _SecCryptoVerify(EVP_PKEY *pkey, const char *digestName, const uint8_t *data, size_t length, Boolean isDigest,
                     const uint8_t *signature, size_t signatureLength) {
    const EVP_MD *md = digestName != NULL ? C.EVP_get_digestbyname(digestName) : NULL;
    int result = -1;
    if (pkey == NULL)
        return -1;
    if (isDigest) {
        EVP_PKEY_CTX *ctx = C.EVP_PKEY_CTX_new(pkey, NULL);
        if (ctx != NULL && C.EVP_PKEY_verify_init(ctx) > 0 && (md == NULL || C.EVP_PKEY_CTX_set_signature_md(ctx, md) > 0)) {
            if (C.EVP_PKEY_get_id(pkey) == EVP_PKEY_RSA)
                C.EVP_PKEY_CTX_set_rsa_padding(ctx, RSA_PKCS1_PADDING);
            result = C.EVP_PKEY_verify(ctx, signature, signatureLength, data, length) == 1 ? 1 : 0;
        }
        if (ctx != NULL)
            C.EVP_PKEY_CTX_free(ctx);
        return result;
    }
    EVP_MD_CTX *mctx = C.EVP_MD_CTX_new();
    if (mctx != NULL && C.EVP_DigestVerifyInit(mctx, NULL, md, NULL, pkey) > 0)
        result = C.EVP_DigestVerify(mctx, signature, signatureLength, data, length) == 1 ? 1 : 0;
    if (mctx != NULL)
        C.EVP_MD_CTX_free(mctx);
    return result;
}

/* The digest a signature algorithm names ("algid:sign:RSA:digest-PSS:SHA256:..."
   names SHA256), or NULL when it names none (raw, PKCS1v15 over a
   DigestInfo the caller made). */
static const char *digestNameFor(SecKeyAlgorithm algorithm) {
    static const char *const names[] = { "SHA512", "SHA384", "SHA256", "SHA224", "SHA1" };
    for (size_t i = 0; i < sizeof(names) / sizeof(*names); i++) {
        CFStringRef name = CFStringCreateWithCString(NULL, names[i], kCFStringEncodingASCII);
        Boolean found = CFStringFind(algorithm, name, 0).location != kCFNotFound;
        CFRelease(name);
        if (found)
            return names[i];
    }
    return NULL;
}

static Boolean algorithmHas(SecKeyAlgorithm algorithm, CFStringRef part) {
    return CFStringFind(algorithm, part, 0).location != kCFNotFound;
}

/* A signature with a private key: of a digest the caller made
   (":digest-"), or of a message hashed here (":message-"). RSA as PKCS#1
   v1.5, PSS or raw; ECDSA as X9.62 (DER). */
CFDataRef SecKeyCreateSignature(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef dataToSign, CFErrorRef *error) {
    struct __SecKey *k = (struct __SecKey *)key;
    if (k == NULL || algorithm == NULL || dataToSign == NULL || !k->isPrivate) {
        setError(error, errSecParam);
        return NULL;
    }
    int id = C.EVP_PKEY_get_id(k->pkey);
    Boolean rsa = algorithmHas(algorithm, CFSTR("algid:sign:RSA:")), ec = algorithmHas(algorithm, CFSTR("algid:sign:ECDSA:"));
    if ((rsa && id != EVP_PKEY_RSA) || (ec && id != EVP_PKEY_EC) || (!rsa && !ec)) {
        setError(error, errSecInvalidAlgorithm);
        return NULL;
    }
    Boolean message = algorithmHas(algorithm, CFSTR(":message-")), pss = algorithmHas(algorithm, CFSTR("-PSS"));
    Boolean raw = CFEqual(algorithm, kSecKeyAlgorithmRSASignatureRaw);
    const char *digestName = raw ? NULL : digestNameFor(algorithm);
    const EVP_MD *md = digestName != NULL ? C.EVP_get_digestbyname(digestName) : NULL;
    const uint8_t *in = CFDataGetBytePtr(dataToSign);
    size_t inLength = (size_t)CFDataGetLength(dataToSign), length = 0;
    CFMutableDataRef out = NULL;
    int ok = 0;

    if ((message || pss) && md == NULL) {
        setError(error, errSecInvalidAlgorithm);
        return NULL;
    }
    if (message) {
        EVP_MD_CTX *mctx = C.EVP_MD_CTX_new();
        EVP_PKEY_CTX *pctx = NULL;
        if (mctx != NULL && C.EVP_DigestSignInit(mctx, &pctx, md, NULL, k->pkey) > 0 &&
            (!rsa || C.EVP_PKEY_CTX_set_rsa_padding(pctx, pss ? RSA_PKCS1_PSS_PADDING : RSA_PKCS1_PADDING) > 0) &&
            (!pss || C.EVP_PKEY_CTX_set_rsa_pss_saltlen(pctx, RSA_PSS_SALTLEN_DIGEST) > 0) &&
            C.EVP_DigestSign(mctx, NULL, &length, in, inLength) > 0) {
            out = CFDataCreateMutable(NULL, 0);
            CFDataSetLength(out, (CFIndex)length);
            ok = C.EVP_DigestSign(mctx, CFDataGetMutableBytePtr(out), &length, in, inLength) > 0;
        }
        if (mctx != NULL)
            C.EVP_MD_CTX_free(mctx);
    } else {
        EVP_PKEY_CTX *ctx = C.EVP_PKEY_CTX_new(k->pkey, NULL);
        if (ctx != NULL && C.EVP_PKEY_sign_init(ctx) > 0 &&
            (!rsa || C.EVP_PKEY_CTX_set_rsa_padding(ctx, raw ? RSA_NO_PADDING : pss ? RSA_PKCS1_PSS_PADDING
                                                                                    : RSA_PKCS1_PADDING) > 0) &&
            (md == NULL || C.EVP_PKEY_CTX_set_signature_md(ctx, md) > 0) &&
            (!pss || C.EVP_PKEY_CTX_set_rsa_pss_saltlen(ctx, RSA_PSS_SALTLEN_DIGEST) > 0) &&
            C.EVP_PKEY_sign(ctx, NULL, &length, in, inLength) > 0) {
            out = CFDataCreateMutable(NULL, 0);
            CFDataSetLength(out, (CFIndex)length);
            ok = C.EVP_PKEY_sign(ctx, CFDataGetMutableBytePtr(out), &length, in, inLength) > 0;
        }
        if (ctx != NULL)
            C.EVP_PKEY_CTX_free(ctx);
    }
    if (!ok) {
        if (out != NULL)
            CFRelease(out);
        setError(error, errSecParam);
        return NULL;
    }
    CFDataSetLength(out, (CFIndex)length);
    return out;
}

/* The key as bytes: RSA as PKCS#1 (RSAPublicKey or RSAPrivateKey); EC as
   the X9.63 point (04 || X || Y), followed by the private scalar K for a
   private key. */
CFDataRef SecKeyCopyExternalRepresentation(SecKeyRef key, CFErrorRef *error) {
    struct __SecKey *k = (struct __SecKey *)key;
    unsigned char *der = NULL;
    int length, id;
    CFMutableDataRef out;

    if (k == NULL) {
        setError(error, errSecParam);
        return NULL;
    }
    id = C.EVP_PKEY_get_id(k->pkey);
    if (id != EVP_PKEY_RSA && id != EVP_PKEY_EC) {
        setError(error, errSecUnimplemented);
        return NULL;
    }
    length = (id == EVP_PKEY_RSA && k->isPrivate) ? C.i2d_PrivateKey(k->pkey, &der) : C.i2d_PublicKey(k->pkey, &der);
    if (length <= 0) {
        setError(error, errSecDecode);
        return NULL;
    }
    out = CFDataCreateMutable(NULL, 0);
    CFDataAppendBytes(out, der, length);
    free(der);
    if (id == EVP_PKEY_EC && k->isPrivate) {
        BIGNUM *scalar = NULL;
        int size = (C.EVP_PKEY_get_bits(k->pkey) + 7) / 8;
        if (C.EVP_PKEY_get_bn_param(k->pkey, "priv", &scalar) <= 0 || size <= 0) {
            CFRelease(out);
            setError(error, errSecDecode);
            return NULL;
        }
        CFIndex at = CFDataGetLength(out);
        CFDataSetLength(out, at + size);
        int written = C.BN_bn2binpad(scalar, CFDataGetMutableBytePtr(out) + at, size);
        C.BN_clear_free(scalar);
        if (written != size) {
            CFRelease(out);
            setError(error, errSecDecode);
            return NULL;
        }
    }
    return out;
}

/* An EC key from ANSI X9.63 (04 || X || Y [|| K]), on the NIST curves
   SecKeyCopyExternalRepresentation writes (P-256, P-384, P-521). */
static EVP_PKEY *createECKey(const UInt8 *bytes, CFIndex length, Boolean isPrivate) {
    static const struct { size_t size; const char *group; } curves[] = {
        { 32, "prime256v1" }, { 48, "secp384r1" }, { 66, "secp521r1" },
    };
    const char *group = NULL;
    size_t size = 0;
    for (size_t i = 0; i < sizeof(curves) / sizeof(curves[0]); i++)
        if ((size_t)length == (isPrivate ? 3 : 2) * curves[i].size + 1) {
            group = curves[i].group;
            size = curves[i].size;
        }
    if (group == NULL || bytes[0] != 0x04)
        return NULL;
    /* An unsigned integer parameter is in the machine's byte order. */
    unsigned char scalar[66];
    for (size_t i = 0; isPrivate && i < size; i++)
        scalar[i] = bytes[1 + 2 * size + (size - 1 - i)];
    struct ossl_param_st params[4] = {
        { "group", OSSL_PARAM_UTF8_STRING, (void *)group, strlen(group), 0 },
        { "pub", OSSL_PARAM_OCTET_STRING, (void *)bytes, 1 + 2 * size, 0 },
        { NULL, 0, NULL, 0, 0 },
        { NULL, 0, NULL, 0, 0 },
    };
    if (isPrivate)
        params[2] = (struct ossl_param_st){ "priv", OSSL_PARAM_UNSIGNED_INTEGER, scalar, size, 0 };
    EVP_PKEY_CTX *ctx = C.EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *pkey = NULL;
    if (ctx != NULL && C.EVP_PKEY_fromdata_init(ctx) > 0)
        C.EVP_PKEY_fromdata(ctx, &pkey, isPrivate ? EVP_PKEY_KEYPAIR : EVP_PKEY_PUBLIC_KEY, params);
    if (ctx != NULL)
        C.EVP_PKEY_CTX_free(ctx);
    memset(scalar, 0, sizeof(scalar));
    return pkey;
}

SecKeyRef SecKeyCreateWithData(CFDataRef keyData, CFDictionaryRef attributes, CFErrorRef *error) {
    CFTypeRef type = attributes != NULL ? CFDictionaryGetValue(attributes, kSecAttrKeyType) : NULL;
    CFTypeRef keyClass = attributes != NULL ? CFDictionaryGetValue(attributes, kSecAttrKeyClass) : NULL;
    Boolean isPrivate;
    EVP_PKEY *pkey = NULL;

    if (keyData == NULL || type == NULL || keyClass == NULL ||
        (!CFEqual(keyClass, kSecAttrKeyClassPublic) && !CFEqual(keyClass, kSecAttrKeyClassPrivate))) {
        setError(error, errSecParam);
        return NULL;
    }
    if (!_SecCryptoAvailable()) {
        setError(error, errSecUnimplemented);
        return NULL;
    }
    isPrivate = CFEqual(keyClass, kSecAttrKeyClassPrivate);
    const UInt8 *bytes = CFDataGetBytePtr(keyData);
    CFIndex length = CFDataGetLength(keyData);
    if (length <= 0) {
        setError(error, errSecParam);
        return NULL;
    }
    if (CFEqual(type, kSecAttrKeyTypeRSA)) {
        const unsigned char *p = bytes;
        pkey = isPrivate ? C.d2i_PrivateKey(EVP_PKEY_RSA, NULL, &p, length) : C.d2i_PublicKey(EVP_PKEY_RSA, NULL, &p, length);
        if (pkey == NULL && !isPrivate) {
            p = bytes;
            pkey = C.d2i_PUBKEY(NULL, &p, length);
            if (pkey != NULL && C.EVP_PKEY_get_id(pkey) != EVP_PKEY_RSA) {
                C.EVP_PKEY_free(pkey);
                pkey = NULL;
            }
        }
    } else if (CFEqual(type, kSecAttrKeyTypeECSECPrimeRandom)) {
        pkey = createECKey(bytes, length, isPrivate);
    } else {
        setError(error, errSecUnsupportedKeyFormat);
        return NULL;
    }
    if (pkey == NULL) {
        setError(error, errSecDecode);
        return NULL;
    }
    return _SecKeyCreateWithPKey(pkey, isPrivate);
}

Boolean SecKeyVerifySignature(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef signedData, CFDataRef signature, CFErrorRef *error) {
    Boolean isDigest = algorithm != NULL && CFStringFind(algorithm, CFSTR(":digest-"), 0).location != kCFNotFound;
    if (key == NULL || signedData == NULL || signature == NULL || algorithm == NULL) {
        setError(error, errSecParam);
        return false;
    }
    int ok = _SecCryptoVerify(_SecKeyGetPKey(key), digestNameFor(algorithm), CFDataGetBytePtr(signedData), (size_t)CFDataGetLength(signedData),
                              isDigest, CFDataGetBytePtr(signature), (size_t)CFDataGetLength(signature));
    if (ok != 1)
        setError(error, errSecVerifyFailed);
    return ok == 1;
}

Boolean SecKeyIsAlgorithmSupported(SecKeyRef key, int operation, SecKeyAlgorithm algorithm) {
    return key != NULL && algorithm != NULL &&
           (paddingFor(algorithm) >= 0 || CFStringFind(algorithm, CFSTR("SHA256"), 0).location != kCFNotFound);
}

/* ---- Certificates ---- */

struct __SecCertificate {
    CFRuntimeBase base;
    X509 *x509;
    CFDataRef der;
};

static void certificateFinalize(CFTypeRef cf) {
    struct __SecCertificate *c = (struct __SecCertificate *)cf;
    if (c->x509 != NULL) C.X509_free(c->x509);
    if (c->der != NULL) CFRelease(c->der);
}

/* Two certificates are equal when their DER encodings are. */
static Boolean certificateEqual(CFTypeRef a, CFTypeRef b) {
    CFDataRef x = ((const struct __SecCertificate *)a)->der, y = ((const struct __SecCertificate *)b)->der;
    return x != NULL && y != NULL ? CFEqual(x, y) : a == b;
}

static CFHashCode certificateHash(CFTypeRef cf) {
    CFDataRef der = ((const struct __SecCertificate *)cf)->der;
    return der != NULL ? CFHash(der) : (CFHashCode)cf;
}

SEC_TYPE_EQUAL(SecCertificate, "SecCertificate", certificateFinalize, certificateEqual, certificateHash)

static SecCertificateRef createCertificate(X509 *x509) {
    unsigned char *der = NULL;
    int length = C.i2d_X509(x509, &der);
    struct __SecCertificate *c;
    if (length <= 0) {
        C.X509_free(x509);
        return NULL;
    }
    c = _SecCreateInstance(SecCertificateGetTypeID(), sizeof(struct __SecCertificate));
    c->x509 = x509;
    c->der = CFDataCreate(NULL, der, length);
    free(der);
    return c;
}

SecCertificateRef SecCertificateCreateWithData(CFAllocatorRef allocator, CFDataRef data) {
    const unsigned char *p;
    X509 *x509;
    if (data == NULL || !_SecCryptoAvailable())
        return NULL;
    p = CFDataGetBytePtr(data);
    x509 = C.d2i_X509(NULL, &p, CFDataGetLength(data));
    return x509 != NULL ? createCertificate(x509) : NULL;
}

SecCertificateRef SecCertificateCreateWithBytes(CFAllocatorRef allocator, const UInt8 *bytes, CFIndex length) {
    CFDataRef data;
    SecCertificateRef certificate;
    if (bytes == NULL || length <= 0)
        return NULL;
    data = CFDataCreate(allocator, bytes, length);
    certificate = SecCertificateCreateWithData(allocator, data);
    CFRelease(data);
    return certificate;
}

OSStatus SecCertificateCreateFromData(const CSSM_DATA *data, CSSM_CERT_TYPE type, CSSM_CERT_ENCODING encoding,
                                      SecCertificateRef *certificate) {
    if (data == NULL || certificate == NULL)
        return errSecParam;
    CFDataRef bytes = CFDataCreate(NULL, data->Data, (CFIndex)data->Length);
    *certificate = SecCertificateCreateWithData(NULL, bytes);
    CFRelease(bytes);
    return *certificate != NULL ? errSecSuccess : errSecDecode;
}

void *_SecCertificateGetX509(SecCertificateRef certificate) {
    return certificate != NULL ? ((struct __SecCertificate *)certificate)->x509 : NULL;
}

CFDataRef _SecCertificateGetDERData(SecCertificateRef certificate) {
    return certificate != NULL ? ((struct __SecCertificate *)certificate)->der : NULL;
}

const UInt8 *SecCertificateGetBytePtr(SecCertificateRef certificate) {
    return certificate != NULL ? CFDataGetBytePtr(((struct __SecCertificate *)certificate)->der) : NULL;
}

CFIndex SecCertificateGetLength(SecCertificateRef certificate) {
    return certificate != NULL ? CFDataGetLength(((struct __SecCertificate *)certificate)->der) : 0;
}

/* The DER stays the certificate's: valid as long as the certificate is. */
OSStatus SecCertificateGetData(SecCertificateRef certificate, CSSM_DATA *data) {
    if (certificate == NULL || data == NULL)
        return errSecParam;
    data->Data = (uint8_t *)SecCertificateGetBytePtr(certificate);
    data->Length = (size_t)SecCertificateGetLength(certificate);
    return errSecSuccess;
}

CFDataRef SecCertificateCopyData(SecCertificateRef certificate) {
    return certificate != NULL ? CFRetain(((struct __SecCertificate *)certificate)->der) : NULL;
}

OSStatus SecCertificateCopyCommonName(SecCertificateRef certificate, CFStringRef *commonName) {
    char name[256];
    if (certificate == NULL || commonName == NULL)
        return errSecParam;
    X509_NAME *subject = C.X509_get_subject_name(((struct __SecCertificate *)certificate)->x509);
    int length = subject != NULL ? C.X509_NAME_get_text_by_NID(subject, NID_commonName, name, sizeof(name)) : -1;
    *commonName = length >= 0 ? CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8) : NULL;
    return errSecSuccess;
}

CFStringRef SecCertificateCopySubjectSummary(SecCertificateRef certificate) {
    CFStringRef name = NULL;
    SecCertificateCopyCommonName(certificate, &name);
    return name;
}

SecKeyRef SecCertificateCopyKey(SecCertificateRef certificate) {
    EVP_PKEY *pkey = certificate != NULL ? C.X509_get_pubkey(((struct __SecCertificate *)certificate)->x509) : NULL;
    return pkey != NULL ? _SecKeyCreateWithPKey(pkey, false) : NULL;
}

OSStatus SecCertificateCopyPublicKey(SecCertificateRef certificate, SecKeyRef *key) {
    if (key == NULL)
        return errSecParam;
    *key = SecCertificateCopyKey(certificate);
    return *key != NULL ? errSecSuccess : errSecDecode;
}

/* ---- Import ---- */

static Boolean looksLikePEM(CFDataRef data) {
    const char *bytes = (const char *)CFDataGetBytePtr(data);
    CFIndex length = CFDataGetLength(data);
    for (CFIndex i = 0; i + 10 < length && i < 4096; i++)
        if (memcmp(bytes + i, "-----BEGIN", 10) == 0)
            return true;
    return false;
}

/* PEM (keys and certificates, several in sequence) or DER (a public key,
   a private key or a certificate). */
OSStatus SecItemImport(CFDataRef importedData, CFStringRef fileNameOrExtension, SecExternalFormat *inputFormat,
                       SecExternalItemType *itemType, SecItemImportExportFlags flags,
                       const SecItemImportExportKeyParameters *keyParams, SecKeychainRef importKeychain, CFArrayRef *outItems) {
    CFMutableArrayRef items;
    SecExternalItemType type = kSecItemTypeUnknown;

    if (importedData == NULL)
        return errSecParam;
    if (!_SecCryptoAvailable())
        return errSecUnimplemented;
    items = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    if (looksLikePEM(importedData)) {
        const char *text = (const char *)CFDataGetBytePtr(importedData);
        const char *end = text + CFDataGetLength(importedData), *p = text;
        while ((p = strstr(p, "-----BEGIN ")) != NULL && p < end) {
            const char *close = strstr(p, "-----END ");
            const char *stop = close != NULL ? strstr(close + 9, "-----") : NULL;
            if (stop == NULL)
                break;
            stop += 5;
            BIO *bio = C.BIO_new_mem_buf(p, (int)(stop - p));
            CFTypeRef item = NULL;
            if (strncmp(p, "-----BEGIN CERTIFICATE", 22) == 0) {
                X509 *x509 = C.PEM_read_bio_X509(bio, NULL, NULL, NULL);
                if (x509 != NULL) { item = createCertificate(x509); type = kSecItemTypeCertificate; }
            } else if (strncmp(p, "-----BEGIN PUBLIC KEY", 21) == 0) {
                EVP_PKEY *pkey = C.PEM_read_bio_PUBKEY(bio, NULL, NULL, NULL);
                if (pkey != NULL) { item = _SecKeyCreateWithPKey(pkey, false); type = kSecItemTypePublicKey; }
            } else {
                EVP_PKEY *pkey = C.PEM_read_bio_PrivateKey(bio, NULL, NULL, NULL);
                if (pkey != NULL) { item = _SecKeyCreateWithPKey(pkey, true); type = kSecItemTypePrivateKey; }
            }
            C.BIO_free(bio);
            if (item != NULL) {
                CFArrayAppendValue(items, item);
                CFRelease(item);
            }
            p = stop;
        }
        if (inputFormat != NULL)
            *inputFormat = CFArrayGetCount(items) > 1 ? kSecFormatPEMSequence : kSecFormatOpenSSL;
    } else {
        const unsigned char *der = CFDataGetBytePtr(importedData);
        long length = (long)CFDataGetLength(importedData);
        const unsigned char *p = der;
        EVP_PKEY *pkey = C.d2i_PUBKEY(NULL, &p, length);
        CFTypeRef item = NULL;
        if (pkey != NULL) {
            item = _SecKeyCreateWithPKey(pkey, false);
            type = kSecItemTypePublicKey;
        } else if ((p = der, pkey = C.d2i_AutoPrivateKey(NULL, &p, length)) != NULL) {
            item = _SecKeyCreateWithPKey(pkey, true);
            type = kSecItemTypePrivateKey;
        } else {
            X509 *x509 = (p = der, C.d2i_X509(NULL, &p, length));
            if (x509 != NULL) {
                item = createCertificate(x509);
                type = kSecItemTypeCertificate;
            }
        }
        if (item != NULL) {
            CFArrayAppendValue(items, item);
            CFRelease(item);
        }
        if (inputFormat != NULL)
            *inputFormat = type == kSecItemTypeCertificate ? kSecFormatX509Cert : kSecFormatOpenSSL;
    }
    if (CFArrayGetCount(items) == 0) {
        CFRelease(items);
        return errSecUnknownFormat;
    }
    if (itemType != NULL)
        *itemType = CFArrayGetCount(items) > 1 ? kSecItemTypeAggregate : type;
    if (outItems != NULL)
        *outItems = items;
    else
        CFRelease(items);
    return errSecSuccess;
}

/* A DER item as PEM: its label, base64 in lines of 64. */
static void appendPEM(CFMutableDataRef out, const char *label, const unsigned char *der, size_t length) {
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    char line[80];
    size_t used = 0;

    CFDataAppendBytes(out, (const UInt8 *)"-----BEGIN ", 11);
    CFDataAppendBytes(out, (const UInt8 *)label, (CFIndex)strlen(label));
    CFDataAppendBytes(out, (const UInt8 *)"-----\n", 6);
    for (size_t i = 0; i < length; i += 3) {
        uint32_t v = (uint32_t)der[i] << 16;
        if (i + 1 < length)
            v |= (uint32_t)der[i + 1] << 8;
        if (i + 2 < length)
            v |= der[i + 2];
        line[used++] = alphabet[(v >> 18) & 63];
        line[used++] = alphabet[(v >> 12) & 63];
        line[used++] = i + 1 < length ? alphabet[(v >> 6) & 63] : '=';
        line[used++] = i + 2 < length ? alphabet[v & 63] : '=';
        if (used == 64) {
            line[used++] = '\n';
            CFDataAppendBytes(out, (const UInt8 *)line, (CFIndex)used);
            used = 0;
        }
    }
    if (used > 0) {
        line[used++] = '\n';
        CFDataAppendBytes(out, (const UInt8 *)line, (CFIndex)used);
    }
    CFDataAppendBytes(out, (const UInt8 *)"-----END ", 9);
    CFDataAppendBytes(out, (const UInt8 *)label, (CFIndex)strlen(label));
    CFDataAppendBytes(out, (const UInt8 *)"-----\n", 6);
}

/* One item's DER and PEM label: a certificate as X.509; a public key as
   its SubjectPublicKeyInfo, a private key in OpenSSL's traditional form
   (PKCS #1 for RSA, SEC 1 for EC). */
static OSStatus itemDER(CFTypeRef item, unsigned char **der, int *length, const char **label, Boolean *isCertificate) {
    *der = NULL;
    if (CFGetTypeID(item) == SecCertificateGetTypeID()) {
        CFDataRef data = SecCertificateCopyData((SecCertificateRef)item);
        if (data == NULL)
            return errSecDecode;
        *length = (int)CFDataGetLength(data);
        *der = malloc((size_t)*length);
        if (*der != NULL)
            memcpy(*der, CFDataGetBytePtr(data), (size_t)*length);
        CFRelease(data);
        *label = "CERTIFICATE";
        *isCertificate = true;
        return *der != NULL ? errSecSuccess : errSecAllocate;
    }
    if (CFGetTypeID(item) == SecKeyGetTypeID()) {
        struct __SecKey *k = (struct __SecKey *)item;
        int id = C.EVP_PKEY_get_id(k->pkey);
        *isCertificate = false;
        if (!k->isPrivate) {
            *length = C.i2d_PUBKEY(k->pkey, der);
            *label = "PUBLIC KEY";
        } else if (id == EVP_PKEY_RSA || id == EVP_PKEY_EC) {
            *length = C.i2d_PrivateKey(k->pkey, der);
            *label = id == EVP_PKEY_RSA ? "RSA PRIVATE KEY" : "EC PRIVATE KEY";
        } else
            return errSecUnsupportedFormat;
        return *length > 0 ? errSecSuccess : errSecDecode;
    }
    return errSecUnsupportedFormat;
}

/*
 * SecItemExport: certificates and keys, unwrapped. The format is
 * X.509 (DER) for one certificate, OpenSSL for a key (a public key's
 * SubjectPublicKeyInfo, a private key's traditional form), or a PEM
 * sequence; kSecFormatUnknown takes the item's own one (a PEM sequence
 * for an array of more than one). kSecItemPemArmour wraps the DER forms
 * in PEM; a PEM sequence is always PEM. Wrapped keys, PKCS #7, PKCS #12,
 * SSH and identities are not exported (errSecUnsupportedFormat).
 */
OSStatus SecItemExport(CFTypeRef secItemOrArray, SecExternalFormat outputFormat, SecItemImportExportFlags flags,
                       const SecItemImportExportKeyParameters *keyParams, CFDataRef *exportedData) {
    CFArrayRef items;
    OSStatus status = errSecSuccess;

    if (secItemOrArray == NULL || exportedData == NULL)
        return errSecParam;
    *exportedData = NULL;
    if (!_SecCryptoAvailable())
        return errSecUnimplemented;
    if (CFGetTypeID(secItemOrArray) == CFArrayGetTypeID())
        items = CFRetain(secItemOrArray);
    else
        items = CFArrayCreate(NULL, &secItemOrArray, 1, &kCFTypeArrayCallBacks);
    CFIndex count = CFArrayGetCount(items);
    if (count == 0) {
        CFRelease(items);
        return errSecParam;
    }
    if (outputFormat == kSecFormatUnknown) {
        if (count > 1)
            outputFormat = kSecFormatPEMSequence;
        else
            outputFormat = CFGetTypeID(CFArrayGetValueAtIndex(items, 0)) == SecCertificateGetTypeID() ? kSecFormatX509Cert
                                                                                                    : kSecFormatOpenSSL;
    }
    if (outputFormat != kSecFormatX509Cert && outputFormat != kSecFormatOpenSSL && outputFormat != kSecFormatPEMSequence) {
        CFRelease(items);
        return errSecUnsupportedFormat;
    }
    if (count > 1 && outputFormat != kSecFormatPEMSequence) {
        CFRelease(items);
        return errSecParam;
    }
    Boolean pem = outputFormat == kSecFormatPEMSequence || (flags & kSecItemPemArmour) != 0;
    CFMutableDataRef out = CFDataCreateMutable(NULL, 0);
    for (CFIndex i = 0; i < count && status == errSecSuccess; i++) {
        unsigned char *der = NULL;
        int length = 0;
        const char *label = NULL;
        Boolean isCertificate = false;
        status = itemDER(CFArrayGetValueAtIndex(items, i), &der, &length, &label, &isCertificate);
        if (status == errSecSuccess && ((outputFormat == kSecFormatX509Cert && !isCertificate) ||
                                        (outputFormat == kSecFormatOpenSSL && isCertificate)))
            status = errSecParam;
        if (status == errSecSuccess) {
            if (pem)
                appendPEM(out, label, der, (size_t)length);
            else
                CFDataAppendBytes(out, der, length);
        }
        free(der);
    }
    CFRelease(items);
    if (status != errSecSuccess) {
        CFRelease(out);
        return status;
    }
    *exportedData = out;
    return errSecSuccess;
}

/* ---- New keys ---- */

static Boolean integerOf(CFTypeRef value, long *out) {
    if (value == NULL)
        return false;
    if (CFGetTypeID(value) == CFNumberGetTypeID())
        return CFNumberGetValue(value, kCFNumberLongType, out);
    if (CFGetTypeID(value) == CFStringGetTypeID()) {
        *out = (long)CFStringGetIntValue(value);
        return *out > 0;
    }
    return false;
}

static Boolean isTrue(CFTypeRef value) {
    return value != NULL && CFGetTypeID(value) == CFBooleanGetTypeID() && CFBooleanGetValue(value);
}

static CFDictionaryRef dictionaryIn(CFDictionaryRef parameters, CFStringRef key) {
    CFTypeRef value = CFDictionaryGetValue(parameters, key);
    return value != NULL && CFGetTypeID(value) == CFDictionaryGetTypeID() ? value : NULL;
}

/* The attributes a half of the pair is kept with: the parameters' own
   (but what says how to make the key), then the half's dictionary's. */
static void copyAttribute(const void *key, const void *value, void *context) {
    if (CFEqual(key, kSecPrivateKeyAttrs) || CFEqual(key, kSecPublicKeyAttrs) || CFEqual(key, kSecAttrKeyType) ||
        CFEqual(key, kSecAttrKeySizeInBits) || CFEqual(key, kSecAttrTokenID) || CFEqual(key, kSecAttrIsPermanent))
        return;
    CFDictionarySetValue(context, key, value);
}

static OSStatus keep(SecKeyRef key, CFDictionaryRef parameters, CFDictionaryRef own) {
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                  &kCFTypeDictionaryValueCallBacks);
    CFDictionaryApplyFunction(parameters, copyAttribute, attributes);
    if (own != NULL)
        CFDictionaryApplyFunction(own, copyAttribute, attributes);
    CFDictionarySetValue(attributes, kSecClass, kSecClassKey);
    CFDictionarySetValue(attributes, kSecValueRef, key);
    OSStatus status = SecItemAdd(attributes, NULL);
    CFRelease(attributes);
    return status;
}

/*
 * A new RSA or EC (P-256, P-384, P-521) key pair, made by libcrypto. It
 * is kept in the keychain when kSecAttrIsPermanent is true, in the
 * parameters or in kSecPrivateKeyAttrs (the private key) and
 * kSecPublicKeyAttrs (the public key). There are no tokens: no Secure
 * Enclave and no smart card, so a key asked of one is not made
 * (errSecUnimplemented).
 */
SecKeyRef SecKeyCreateRandomKey(CFDictionaryRef parameters, CFErrorRef *error) {
    CFTypeRef type;
    long bits = 0;
    EVP_PKEY *pkey = NULL;

    if (error != NULL)
        *error = NULL;
    if (parameters == NULL || (type = CFDictionaryGetValue(parameters, kSecAttrKeyType)) == NULL ||
        !integerOf(CFDictionaryGetValue(parameters, kSecAttrKeySizeInBits), &bits)) {
        setError(error, errSecParam);
        return NULL;
    }
    if (CFDictionaryGetValue(parameters, kSecAttrTokenID) != NULL) {
        setError(error, errSecUnimplemented);
        return NULL;
    }
    if (!_SecCryptoAvailable()) {
        setError(error, errSecUnimplemented);
        return NULL;
    }
    if (CFEqual(type, kSecAttrKeyTypeRSA)) {
        if (bits < 1024 || bits > 8192 || bits % 8 != 0) {
            setError(error, errSecParam);
            return NULL;
        }
        pkey = C.EVP_PKEY_Q_keygen(NULL, NULL, "RSA", (size_t)bits);
    } else if (CFEqual(type, kSecAttrKeyTypeECSECPrimeRandom)) {
        const char *curve = bits == 256 ? "P-256" : bits == 384 ? "P-384" : bits == 521 ? "P-521" : NULL;
        if (curve == NULL) {
            setError(error, errSecParam);
            return NULL;
        }
        pkey = C.EVP_PKEY_Q_keygen(NULL, NULL, "EC", curve);
    } else {
        setError(error, errSecParam);
        return NULL;
    }
    if (pkey == NULL) {
        setError(error, errSecInternalComponent);
        return NULL;
    }
    SecKeyRef key = _SecKeyCreateWithPKey(pkey, true);
    if (key == NULL) {
        setError(error, errSecAllocate);
        return NULL;
    }
    CFDictionaryRef privateAttrs = dictionaryIn(parameters, kSecPrivateKeyAttrs);
    CFDictionaryRef publicAttrs = dictionaryIn(parameters, kSecPublicKeyAttrs);
    Boolean permanent = isTrue(CFDictionaryGetValue(parameters, kSecAttrIsPermanent));
    CFTypeRef value;
    Boolean keepPrivate = permanent, keepPublic = permanent;
    if (privateAttrs != NULL && (value = CFDictionaryGetValue(privateAttrs, kSecAttrIsPermanent)) != NULL)
        keepPrivate = isTrue(value);
    if (publicAttrs != NULL && (value = CFDictionaryGetValue(publicAttrs, kSecAttrIsPermanent)) != NULL)
        keepPublic = isTrue(value);
    OSStatus status = errSecSuccess;
    if (keepPrivate)
        status = keep(key, parameters, privateAttrs);
    if (status == errSecSuccess && keepPublic) {
        SecKeyRef publicKey = SecKeyCopyPublicKey(key);
        status = publicKey != NULL ? keep(publicKey, parameters, publicAttrs) : errSecInternalComponent;
        if (publicKey != NULL)
            CFRelease(publicKey);
    }
    if (status != errSecSuccess) {
        CFRelease(key);
        setError(error, status);
        return NULL;
    }
    return key;
}

/* ---- PKCS #12 ---- */

/*
 * The identity (the certificate with its private key) and the certificate
 * chain in a PKCS #12 file, decrypted with kSecImportExportPassphrase. One
 * dictionary with kSecImportItemIdentity and kSecImportItemCertChain (the
 * identity's certificate first). The items are given back, not added to
 * a keychain: the keychain keeps no certificates. A wrong passphrase is
 * errSecAuthFailed, as documented; data that is not PKCS #12,
 * errSecDecode.
 */
OSStatus SecPKCS12Import(CFDataRef pkcs12_data, CFDictionaryRef options, CFArrayRef *items) {
    CFTypeRef passphrase = options != NULL ? CFDictionaryGetValue(options, kSecImportExportPassphrase) : NULL;
    char *password = NULL;
    PKCS12 *p12;
    EVP_PKEY *pkey = NULL;
    X509 *cert = NULL;
    OPENSSL_STACK *ca = NULL;
    OSStatus status = errSecSuccess;

    if (items != NULL)
        *items = NULL;
    if (pkcs12_data == NULL || items == NULL || CFGetTypeID(pkcs12_data) != CFDataGetTypeID() ||
        (passphrase != NULL && CFGetTypeID(passphrase) != CFStringGetTypeID()))
        return errSecParam;
    if (!_SecCryptoAvailable())
        return errSecUnimplemented;
    const unsigned char *p = CFDataGetBytePtr(pkcs12_data);
    if ((p12 = C.d2i_PKCS12(NULL, &p, CFDataGetLength(pkcs12_data))) == NULL)
        return errSecDecode;
    if (passphrase != NULL) {
        CFIndex size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(passphrase), kCFStringEncodingUTF8) + 1;
        password = malloc((size_t)size);
        if (password == NULL || !CFStringGetCString(passphrase, password, size, kCFStringEncodingUTF8)) {
            free(password);
            C.PKCS12_free(p12);
            return errSecParam;
        }
    }
    if (!C.PKCS12_verify_mac(p12, password, -1))
        status = errSecAuthFailed;
    else if (!C.PKCS12_parse(p12, password, &pkey, &cert, &ca))
        status = errSecDecode;
    if (password != NULL) {
        memset(password, 0, strlen(password));
        free(password);
    }
    C.PKCS12_free(p12);
    if (status != errSecSuccess)
        return status;

    CFMutableArrayRef chain = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFMutableDictionaryRef item = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                            &kCFTypeDictionaryValueCallBacks);
    SecCertificateRef leaf = cert != NULL ? createCertificate(cert) : NULL;
    if (leaf != NULL) {
        CFArrayAppendValue(chain, leaf);
        if (pkey != NULL) {
            SecKeyRef key = _SecKeyCreateWithPKey(pkey, true);
            pkey = NULL;
            if (key != NULL) {
                SecIdentityRef identity = _SecIdentityCreate(leaf, key);
                if (identity != NULL) {
                    CFDictionarySetValue(item, kSecImportItemIdentity, identity);
                    CFRelease(identity);
                }
                CFRelease(key);
            }
        }
        CFRelease(leaf);
    }
    if (pkey != NULL)
        C.EVP_PKEY_free(pkey);
    if (ca != NULL) {
        /* Each certificate is the new SecCertificate's own. */
        for (int i = 0, n = C.OPENSSL_sk_num(ca); i < n; i++) {
            SecCertificateRef other = createCertificate(C.OPENSSL_sk_value(ca, i));
            if (other != NULL) {
                CFArrayAppendValue(chain, other);
                CFRelease(other);
            }
        }
        C.OPENSSL_sk_free(ca);
    }
    CFDictionarySetValue(item, kSecImportItemCertChain, chain);
    CFRelease(chain);
    *items = CFArrayCreate(NULL, (const void **)&item, 1, &kCFTypeArrayCallBacks);
    CFRelease(item);
    return errSecSuccess;
}
