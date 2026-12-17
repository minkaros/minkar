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
