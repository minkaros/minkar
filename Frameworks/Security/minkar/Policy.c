/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Values as in the reference platform's open-source Security (APSL):
 * policies are named by object identifiers under 1.2.840.113635.100.1.
 */

#include "Security.h"
#include "SecInternal.h"

const CFStringRef kSecPolicyOid = CFSTR("SecPolicyOid");
const CFStringRef kSecPolicyName = CFSTR("SecPolicyName");
const CFStringRef kSecPolicyClient = CFSTR("SecPolicyClient");

const CFStringRef kSecPolicyAppleX509Basic = CFSTR("1.2.840.113635.100.1.2");
const CFStringRef kSecPolicyAppleSSL = CFSTR("1.2.840.113635.100.1.3");
const CFStringRef kSecPolicyAppleCodeSigning = CFSTR("1.2.840.113635.100.1.16");
const CFStringRef kSecPolicyAppleTimeStamping = CFSTR("1.2.840.113635.100.1.20");
const CFStringRef kSecPolicyAppleSoftwareSigning = CFSTR("1.2.840.113635.100.1.64");

/* A policy: its identifier, and for SSL whether it checks a server and
   which name. */
struct __SecPolicy {
    CFRuntimeBase base;
    CFStringRef oid;
    Boolean server;
    CFStringRef hostname;
};

static void policyFinalize(CFTypeRef cf) {
    struct __SecPolicy *p = (struct __SecPolicy *)cf;
    if (p->oid) CFRelease(p->oid);
    if (p->hostname) CFRelease(p->hostname);
}

SEC_TYPE(SecPolicy, "SecPolicy", policyFinalize)

static SecPolicyRef createPolicy(CFStringRef oid, Boolean server, CFStringRef hostname) {
    struct __SecPolicy *p = _SecCreateInstance(SecPolicyGetTypeID(), sizeof(struct __SecPolicy));
    if (p == NULL)
        return NULL;
    p->oid = oid != NULL ? CFRetain(oid) : NULL;
    p->server = server;
    p->hostname = hostname != NULL ? CFStringCreateCopy(NULL, hostname) : NULL;
    return p;
}

SecPolicyRef SecPolicyCreateBasicX509(void) {
    return createPolicy(kSecPolicyAppleX509Basic, false, NULL);
}

SecPolicyRef SecPolicyCreateSSL(Boolean server, CFStringRef hostname) {
    return createPolicy(kSecPolicyAppleSSL, server, hostname);
}

/* A revocation policy. Trust evaluation checks no revocation (no OCSP or
   CRL client yet): a revocation policy adds no check, as when the status
   cannot be fetched and no positive response is required. It has no
   identifier among the properties (the documentation gives none). */
SecPolicyRef SecPolicyCreateRevocation(CFOptionFlags revocationFlags) {
    (void)revocationFlags;
    return createPolicy(NULL, false, NULL);
}

/* Code signing (a signer's chain to the vendor's roots, the leaf for
   code signing) and time stamping (a time-stamping authority's chain to
   them, the leaf for time stamping): see Trust.c. */
SecPolicyRef SecPolicyCreateAppleTimeStamping(void) {
    return createPolicy(kSecPolicyAppleTimeStamping, false, NULL);
}

/* The vendor's own software-signing certificates: Minkar trusts none, so
   no chain satisfies this policy. */
SecPolicyRef SecPolicyCreateAppleSoftwareSigning(void) {
    return createPolicy(kSecPolicyAppleSoftwareSigning, false, NULL);
}

/* A policy by its identifier: the ones above; for SSL, the name and side
   from the properties. NULL for any other. */
SecPolicyRef SecPolicyCreateWithProperties(CFTypeRef policyIdentifier, CFDictionaryRef properties) {
    CFTypeRef name = properties != NULL ? CFDictionaryGetValue(properties, kSecPolicyName) : NULL;
    CFTypeRef client = properties != NULL ? CFDictionaryGetValue(properties, kSecPolicyClient) : NULL;
    if (policyIdentifier == NULL || CFGetTypeID(policyIdentifier) != CFStringGetTypeID())
        return NULL;
    if (CFEqual(policyIdentifier, kSecPolicyAppleX509Basic))
        return SecPolicyCreateBasicX509();
    if (CFEqual(policyIdentifier, kSecPolicyAppleSSL))
        return SecPolicyCreateSSL(!(client != NULL && CFEqual(client, kCFBooleanTrue)),
                                  name != NULL && CFGetTypeID(name) == CFStringGetTypeID() ? name : NULL);
    if (CFEqual(policyIdentifier, kSecPolicyAppleCodeSigning) || CFEqual(policyIdentifier, kSecPolicyAppleTimeStamping) ||
        CFEqual(policyIdentifier, kSecPolicyAppleSoftwareSigning))
        return createPolicy(policyIdentifier, false, NULL);
    return NULL;
}

Boolean _SecPolicyHasOid(SecPolicyRef policy, CFStringRef oid) {
    CFStringRef own = policy != NULL ? ((struct __SecPolicy *)policy)->oid : NULL;
    return own != NULL && CFEqual(own, oid);
}

CFDictionaryRef SecPolicyCopyProperties(SecPolicyRef policyRef) {
    struct __SecPolicy *p = (struct __SecPolicy *)policyRef;
    CFMutableDictionaryRef d;
    if (p == NULL)
        return NULL;
    d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (p->oid)
        CFDictionarySetValue(d, kSecPolicyOid, p->oid);
    if (p->hostname)
        CFDictionarySetValue(d, kSecPolicyName, p->hostname);
    if (p->oid != NULL && CFEqual(p->oid, kSecPolicyAppleSSL))
        CFDictionarySetValue(d, kSecPolicyClient, p->server ? kCFBooleanFalse : kCFBooleanTrue);
    return d;
}

Boolean _SecPolicyIsSSL(SecPolicyRef policy) {
    CFStringRef oid = policy != NULL ? ((struct __SecPolicy *)policy)->oid : NULL;
    return oid != NULL && CFEqual(oid, kSecPolicyAppleSSL);
}

Boolean _SecPolicyIsServer(SecPolicyRef policy) {
    return policy != NULL && ((struct __SecPolicy *)policy)->server;
}

CFStringRef _SecPolicyGetHostname(SecPolicyRef policy) {
    return policy != NULL ? ((struct __SecPolicy *)policy)->hostname : NULL;
}

/* ---- Policy searches (SecPolicySearch.h) ---- */

/*
 * Group cr/cyberduck-skim-swift, 19 Dec 2026 (Cyberduck imports
 * SecPolicySearchCreate and SecPolicySearchCopyNext). The functions and
 * their documented behaviour are those of the tree's APSL 2.0 Security
 * (OSX/libsecurity_keychain/lib/SecPolicySearch.h): the policy named by an
 * object identifier, given as its DER contents, then errSecPolicyNotFound.
 * A search finds the policies SecPolicyCreateWithProperties makes (the
 * identifiers above), for X.509 version 3 certificates only.
 */
struct __SecPolicySearch {
    CFRuntimeBase base;
    SecPolicyRef policy;    /* NULL once given, or when none matched */
};

static void policySearchFinalize(CFTypeRef cf) {
    struct __SecPolicySearch *s = (struct __SecPolicySearch *)cf;
    if (s->policy != NULL)
        CFRelease(s->policy);
}

SEC_TYPE(SecPolicySearch, "SecPolicySearch", policySearchFinalize)

/* An object identifier's DER contents (X.690, section 8.19) in dotted
   form; NULL when they are not well formed. */
static CFStringRef copyDottedOID(const uint8_t *bytes, size_t length) {
    CFMutableStringRef dotted;
    uint64_t arc = 0;
    Boolean first = true;
    if (bytes == NULL || length == 0 || (bytes[length - 1] & 0x80) != 0)
        return NULL;
    dotted = CFStringCreateMutable(NULL, 0);
    for (size_t i = 0; i < length; i++) {
        if (arc == 0 && bytes[i] == 0x80) {     /* a leading 0x80 pads the arc */
            CFRelease(dotted);
            return NULL;
        }
        if (arc > (UINT64_MAX >> 7)) {
            CFRelease(dotted);
            return NULL;
        }
        arc = (arc << 7) | (bytes[i] & 0x7f);
        if (bytes[i] & 0x80)
            continue;
        if (first) {
            /* The first two arcs share a subidentifier: 40 * X + Y. */
            uint64_t x = arc < 40 ? 0 : arc < 80 ? 1 : 2;
            CFStringAppendFormat(dotted, NULL, CFSTR("%llu.%llu"), (unsigned long long)x,
                                 (unsigned long long)(arc - 40 * x));
            first = false;
        } else
            CFStringAppendFormat(dotted, NULL, CFSTR(".%llu"), (unsigned long long)arc);
        arc = 0;
    }
    return dotted;
}

OSStatus SecPolicySearchCreate(CSSM_CERT_TYPE certType, const CSSM_OID *policyOID, const CSSM_DATA *value,
                               SecPolicySearchRef *searchRef) {
    (void)value;
    if (searchRef == NULL)
        return errSecParam;
    *searchRef = NULL;
    if (policyOID == NULL)
        return errSecParam;
    CFStringRef oid = copyDottedOID(policyOID->Data, policyOID->Length);
    if (oid == NULL)
        return errSecParam;
    struct __SecPolicySearch *s = _SecCreateInstance(SecPolicySearchGetTypeID(), sizeof(struct __SecPolicySearch));
    if (s == NULL) {
        CFRelease(oid);
        return errSecAllocate;
    }
    s->policy = certType == CSSM_CERT_X_509v3 ? SecPolicyCreateWithProperties(oid, NULL) : NULL;
    CFRelease(oid);
    *searchRef = s;
    return errSecSuccess;
}

OSStatus SecPolicySearchCopyNext(SecPolicySearchRef searchRef, SecPolicyRef *policyRef) {
    struct __SecPolicySearch *s = (struct __SecPolicySearch *)searchRef;
    if (policyRef != NULL)
        *policyRef = NULL;
    if (s == NULL || policyRef == NULL)
        return errSecParam;
    if (CFGetTypeID(searchRef) != SecPolicySearchGetTypeID())
        return errSecInvalidSearchRef;
    if (s->policy == NULL)
        return errSecPolicyNotFound;
    *policyRef = s->policy;     /* the search's reference is handed over */
    s->policy = NULL;
    return errSecSuccess;
}
