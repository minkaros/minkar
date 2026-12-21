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
 * A launch judged by its provisioning profile (Docs/ProvisioningProfiles.md).
 *
 * 1. The code signature: verified by Security (libsecurity_codesigning on
 *    the tree's CMS), drawing to the vendor's roots ("anchor apple
 *    generic"); its certificate judged at its time stamp's date when the
 *    stamp verifies, else now (kSecCSConsiderExpiration); and it must be
 *    the signature the kernel loaded (the same CodeDirectory hash). The
 *    executable's pages are the kernel's to check, and the bundle's
 *    resources are not looked at. Kept by CodeDirectory hash.
 * 2. The profile, Contents/embedded.provisionprofile, read at every
 *    launch: a CMS message whose signer draws to the vendor's roots at
 *    the profile's CreationDate (R2) and is the vendor's profile signer;
 *    not expired now (R2); for macOS and every device; of the signature's
 *    team, with the signature's certificate among its own (R3); for this
 *    app (R4); and allowing every restricted entitlement asked for.
 */

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include <Security/Security.h>

#include "check.h"
#include "match.h"

/* Security's (OSX/utilities/SecAppleAnchor.c, minkar/CMS.c). */
extern CFArrayRef SecGetAppleTrustAnchors(bool allowNonProduction);
extern OSStatus SecCMSVerifyCopyDataAndAttributes(CFDataRef message, CFDataRef detached_contents,
    CFTypeRef policy, SecTrustRef *trustref, CFDataRef *attached_contents,
    CFDictionaryRef *signed_attributes);

#define kProfileMax	(1024 * 1024)
#define kCachedMax	256

/* What a verified signature gives, kept by its CodeDirectory hash. */
static CFMutableDictionaryRef sSignatures;

static bool
fail(char *reason, size_t reasonlen, const char *fmt, ...)
{
	va_list ap;

	va_start(ap, fmt);
	vsnprintf(reason, reasonlen, fmt, ap);
	va_end(ap);
	return false;
}

/* The C string of a CFString (in buf), or NULL. */
static const char *
cstr(CFTypeRef s, char *buf, size_t len)
{
	if (s == NULL || CFGetTypeID(s) != CFStringGetTypeID() ||
	    !CFStringGetCString((CFStringRef)s, buf, (CFIndex)len, kCFStringEncodingUTF8))
		return NULL;
	return buf;
}

static CFTypeRef
get(CFDictionaryRef d, const char *key)
{
	CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
	CFTypeRef v = k != NULL ? CFDictionaryGetValue(d, k) : NULL;

	if (k != NULL)
		CFRelease(k);
	return v;
}

static bool
is(CFTypeRef v, CFTypeID type)
{
	return v != NULL && CFGetTypeID(v) == type;
}

/* The bundle of an executable at BUNDLE/Contents/MacOS/NAME. */
static bool
bundle_of(const char *path, char *bundle, size_t len)
{
	const char *marker = "/Contents/MacOS/";
	const char *at = NULL, *p = path;

	while ((p = strstr(p, marker)) != NULL) {
		at = p;
		p++;
	}
	if (at == NULL || at == path || strchr(at + strlen(marker), '/') != NULL ||
	    at[strlen(marker)] == '\0' || (size_t)(at - path) >= len)
		return false;
	memcpy(bundle, path, (size_t)(at - path));
	bundle[at - path] = '\0';
	return true;
}

/*
 * The verified signature of the bundle's code, as a dictionary: "cdhash",
 * "team", "leaf" (DER), "entitlements", "bundle-id", "executable".
 */
static CFDictionaryRef
copy_signature(const char *bundle, char *reason, size_t reasonlen)
{
	CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)bundle,
	    (CFIndex)strlen(bundle), true);
	SecStaticCodeRef code = NULL;
	SecRequirementRef requirement = NULL;
	CFDictionaryRef info = NULL;
	CFMutableDictionaryRef out = NULL;
	CFDataRef leaf = NULL;
	OSStatus status;

	if (url == NULL) {
		fail(reason, reasonlen, "its bundle's path is not usable");
		goto done;
	}
	if ((status = SecStaticCodeCreateWithPath(url, kSecCSDefaultFlags, &code)) != errSecSuccess) {
		fail(reason, reasonlen, "its code cannot be read (OSStatus %d)", (int)status);
		goto done;
	}
	if ((status = SecRequirementCreateWithString(CFSTR("anchor apple generic"),
	    kSecCSDefaultFlags, &requirement)) != errSecSuccess) {
		fail(reason, reasonlen, "the signing requirement cannot be made (OSStatus %d)", (int)status);
		goto done;
	}
	status = SecStaticCodeCheckValidity(code, kSecCSDoNotValidateExecutable |
	    kSecCSDoNotValidateResources | kSecCSConsiderExpiration, requirement);
	if (status != errSecSuccess) {
		fail(reason, reasonlen, "its code signature does not verify (OSStatus %d)", (int)status);
		goto done;
	}
	if ((status = SecCodeCopySigningInformation(code, kSecCSSigningInformation, &info)) != errSecSuccess) {
		fail(reason, reasonlen, "its signing information cannot be read (OSStatus %d)", (int)status);
		goto done;
	}

	CFDataRef cdhash = CFDictionaryGetValue(info, kSecCodeInfoUnique);
	CFStringRef team = CFDictionaryGetValue(info, kSecCodeInfoTeamIdentifier);
	CFArrayRef certificates = CFDictionaryGetValue(info, kSecCodeInfoCertificates);
	CFDictionaryRef entitlements = CFDictionaryGetValue(info, kSecCodeInfoEntitlementsDict);
	CFDictionaryRef plist = CFDictionaryGetValue(info, kSecCodeInfoPList);
	CFURLRef executable = CFDictionaryGetValue(info, kSecCodeInfoMainExecutable);
	CFTypeRef bundleID = is(plist, CFDictionaryGetTypeID()) ?
	    CFDictionaryGetValue(plist, CFSTR("CFBundleIdentifier")) : NULL;
	char exe[PATH_MAX];

	if (!is(cdhash, CFDataGetTypeID()) || CFDataGetLength(cdhash) != 20) {
		fail(reason, reasonlen, "its signature has no CodeDirectory hash");
		goto done;
	}
	if (!is(team, CFStringGetTypeID()) || CFStringGetLength(team) == 0) {
		fail(reason, reasonlen, "its signature names no team");
		goto done;
	}
	if (!is(certificates, CFArrayGetTypeID()) || CFArrayGetCount(certificates) == 0 ||
	    (leaf = SecCertificateCopyData((SecCertificateRef)CFArrayGetValueAtIndex(certificates, 0))) == NULL) {
		fail(reason, reasonlen, "its signature has no certificate");
		goto done;
	}
	if (!is(entitlements, CFDictionaryGetTypeID())) {
		fail(reason, reasonlen, "its signature has no entitlements");
		goto done;
	}
	if (!is(bundleID, CFStringGetTypeID())) {
		fail(reason, reasonlen, "its bundle has no identifier");
		goto done;
	}
	if (executable == NULL || !CFURLGetFileSystemRepresentation(executable, true, (UInt8 *)exe, sizeof(exe))) {
		fail(reason, reasonlen, "its bundle's executable is not known");
		goto done;
	}

	out = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	CFStringRef exeString = CFStringCreateWithFileSystemRepresentation(NULL, exe);
	CFDictionarySetValue(out, CFSTR("cdhash"), cdhash);
	CFDictionarySetValue(out, CFSTR("team"), team);
	CFDictionarySetValue(out, CFSTR("leaf"), leaf);
	CFDictionarySetValue(out, CFSTR("entitlements"), entitlements);
	CFDictionarySetValue(out, CFSTR("bundle-id"), bundleID);
	if (exeString != NULL) {
		CFDictionarySetValue(out, CFSTR("executable"), exeString);
		CFRelease(exeString);
	}
done:
	if (leaf != NULL)
		CFRelease(leaf);
	if (info != NULL)
		CFRelease(info);
	if (requirement != NULL)
		CFRelease(requirement);
	if (code != NULL)
		CFRelease(code);
	if (url != NULL)
		CFRelease(url);
	return out;
}

static CFDataRef
read_file(const char *path, char *reason, size_t reasonlen)
{
	int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
	struct stat st;
	CFMutableDataRef data = NULL;

	if (fd < 0) {
		fail(reason, reasonlen, errno == ENOENT ? "it has no provisioning profile" :
		    "its provisioning profile cannot be opened (%s)", strerror(errno));
		return NULL;
	}
	if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size <= 0 || st.st_size > kProfileMax) {
		fail(reason, reasonlen, "its provisioning profile is not a file of a usable size");
		close(fd);
		return NULL;
	}
	data = CFDataCreateMutable(NULL, st.st_size);
	CFDataSetLength(data, st.st_size);
	if (read(fd, CFDataGetMutableBytePtr(data), (size_t)st.st_size) != st.st_size) {
		fail(reason, reasonlen, "its provisioning profile cannot be read");
		CFRelease(data);
		data = NULL;
	}
	close(fd);
	return data;
}

/* ---- Reading certificates (DER, RFC 5280) ---- */

struct der {
	const uint8_t *p, *end;
};

/* The next element: its tag, and its contents in *item. */
static bool
der_next(struct der *d, uint8_t *tag, struct der *item)
{
	size_t len;

	if (d->end - d->p < 2)
		return false;
	*tag = *d->p++;
	len = *d->p++;
	if (len & 0x80) {
		size_t n = len & 0x7f;
		if (n == 0 || n > 4 || (size_t)(d->end - d->p) < n)
			return false;
		for (len = 0; n > 0; n--)
			len = (len << 8) | *d->p++;
	}
	if ((size_t)(d->end - d->p) < len)
		return false;
	item->p = d->p;
	item->end = d->p + len;
	d->p += len;
	return true;
}

/* tbsCertificate's issuer, subject and extensions (each NULL when absent). */
struct tbs {
	struct der issuer, subject, extensions;
	bool hasExtensions;
};

static bool
read_tbs(CFDataRef certificate, struct tbs *t)
{
	struct der d = { CFDataGetBytePtr(certificate), CFDataGetBytePtr(certificate) + CFDataGetLength(certificate) };
	struct der cert, tbs, item;
	uint8_t tag;

	memset(t, 0, sizeof(*t));
	if (!der_next(&d, &tag, &cert) || tag != 0x30 || !der_next(&cert, &tag, &tbs) || tag != 0x30)
		return false;
	if (!der_next(&tbs, &tag, &item))		/* [0] version, or the serial */
		return false;
	if (tag == 0xa0 && !der_next(&tbs, &tag, &item))	/* serial */
		return false;
	if (tag != 0x02 || !der_next(&tbs, &tag, &item) || tag != 0x30)	/* signature */
		return false;
	if (!der_next(&tbs, &tag, &t->issuer) || tag != 0x30 ||
	    !der_next(&tbs, &tag, &item) || tag != 0x30 ||	/* validity */
	    !der_next(&tbs, &tag, &t->subject) || tag != 0x30 ||
	    !der_next(&tbs, &tag, &item) || tag != 0x30)	/* subjectPublicKeyInfo */
		return false;
	while (tbs.p < tbs.end) {
		if (!der_next(&tbs, &tag, &item))
			return false;
		if (tag == 0xa3) {
			if (!der_next(&item, &tag, &t->extensions) || tag != 0x30)
				return false;
			t->hasExtensions = true;
		}
	}
	return true;
}

/* The value (the OCTET STRING's contents) of the extension with oid. */
static bool
find_extension(const struct tbs *t, const uint8_t *oid, size_t oidlen, struct der *value)
{
	struct der list = t->extensions, extension, item;
	uint8_t tag;

	if (!t->hasExtensions)
		return false;
	while (list.p < list.end) {
		if (!der_next(&list, &tag, &extension) || tag != 0x30 ||
		    !der_next(&extension, &tag, &item) || tag != 0x06)
			return false;
		if ((size_t)(item.end - item.p) != oidlen || memcmp(item.p, oid, oidlen) != 0)
			continue;
		if (!der_next(&extension, &tag, &item))
			return false;
		if (tag == 0x01 && !der_next(&extension, &tag, &item))	/* critical */
			return false;
		if (tag != 0x04)
			return false;
		*value = item;
		return true;
	}
	return false;
}

static bool
same_der(struct der a, struct der b)
{
	return a.end - a.p == b.end - b.p && memcmp(a.p, b.p, (size_t)(a.end - a.p)) == 0;
}

/*
 * Whether a Name is exactly these attributes, in this order (as encoded,
 * the first RDN first), one a set:
 * each (type's OID, value), the value's string type not compared.
 */
struct attribute {
	const uint8_t *oid;
	size_t oidlen;
	const char *value;
};

static bool
name_is(struct der name, const struct attribute *want, size_t count)
{
	struct der set, pair, item;
	uint8_t tag;
	size_t i = 0;

	while (name.p < name.end) {
		if (i == count || !der_next(&name, &tag, &set) || tag != 0x31 ||
		    !der_next(&set, &tag, &pair) || tag != 0x30 || set.p != set.end ||
		    !der_next(&pair, &tag, &item) || tag != 0x06 ||
		    (size_t)(item.end - item.p) != want[i].oidlen || memcmp(item.p, want[i].oid, want[i].oidlen) != 0 ||
		    !der_next(&pair, &tag, &item) || pair.p != pair.end ||
		    (size_t)(item.end - item.p) != strlen(want[i].value) ||
		    memcmp(item.p, want[i].value, strlen(want[i].value)) != 0)
			return false;
		i++;
	}
	return i == count;
}

/*
 * The vendor's profile signer (Docs/ProvisioningProfiles.md, R5). From the
 * vendor's published Security (APSL 2.0, in the tree),
 * OSX/sec/Security/SecPolicy.c, SecPolicyCreateOSXProvisioningProfileSigning:
 * "Require provisioning profile leaf marker OID (1.2.840.113635.100.4.11)",
 * "Require intermediate marker OID (1.2.840.113635.100.6.2.1)", "Require key
 * usage that allows signing" (kSecKeyUsageDigitalSignature), and a chain
 * from the vendor's root (checked before this). Its "Ensure that revocation
 * is checked (OCSP)" is not done: Minkar has no revocation checking yet.
 */
static const uint8_t kOIDLeafMarker[] = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x04, 0x0b };
static const uint8_t kOIDIntermediateMarker[] = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x02, 0x01 };
static const uint8_t kOIDKeyUsage[] = { 0x55, 0x1d, 0x0f };
static const uint8_t kOIDCountry[] = { 0x55, 0x04, 0x06 };
static const uint8_t kOIDOrganization[] = { 0x55, 0x04, 0x0a };
static const uint8_t kOIDCommonName[] = { 0x55, 0x04, 0x03 };
/*
 * The signer's exact subject, required as well: the maintainer's rule
 * (18 Dec 2026), stricter than the vendor's policy above. The name is the
 * one the vendor's published Security gives its profile signer,
 * OSX/libsecurity_keychain/regressions/si-20-sectrust-provisioning.c
 * (APSL 2.0), line 37: "subject:/CN=Mac OS X Provisioning Profile
 * Signing/O=Apple Inc./C=US", the certificate c0 (line 40) that, under
 * SecPolicyCreateOSXProvisioningProfileSigning, signs the test's
 * provisioning profile (lines 373 to 401). Its DER has the three
 * attributes in that order.
 */
static const struct attribute kSignerSubject[] = {
	{ kOIDCommonName, sizeof(kOIDCommonName), "Mac OS X Provisioning Profile Signing" },
	{ kOIDOrganization, sizeof(kOIDOrganization), "Apple Inc." },
	{ kOIDCountry, sizeof(kOIDCountry), "US" },
};

bool
pc_profile_signer_allowed(CFArrayRef chain, char *reason, size_t reasonlen)
{
	struct tbs leaf, intermediate;
	struct der value, bits;
	CFDataRef leafData = NULL, intermediateData = NULL;
	uint8_t tag;
	bool ok = false;

	if (chain == NULL || CFArrayGetCount(chain) < 3)
		return fail(reason, reasonlen, "its profile's signer has no intermediate authority");
	leafData = SecCertificateCopyData((SecCertificateRef)CFArrayGetValueAtIndex(chain, 0));
	intermediateData = SecCertificateCopyData((SecCertificateRef)CFArrayGetValueAtIndex(chain, 1));
	if (leafData == NULL || intermediateData == NULL ||
	    !read_tbs(leafData, &leaf) || !read_tbs(intermediateData, &intermediate)) {
		fail(reason, reasonlen, "its profile's signer's certificates cannot be read");
		goto done;
	}
	if (!find_extension(&leaf, kOIDLeafMarker, sizeof(kOIDLeafMarker), &value)) {
		fail(reason, reasonlen, "its profile's signer is not a profile signing certificate");
		goto done;
	}
	/* keyUsage: a BIT STRING whose first bit (digitalSignature) is set. */
	if (!find_extension(&leaf, kOIDKeyUsage, sizeof(kOIDKeyUsage), &value) ||
	    !der_next(&value, &tag, &bits) || tag != 0x03 || bits.end - bits.p < 2 || !(bits.p[1] & 0x80)) {
		fail(reason, reasonlen, "its profile's signer may not sign");
		goto done;
	}
	if (!name_is(leaf.subject, kSignerSubject, sizeof(kSignerSubject) / sizeof(kSignerSubject[0]))) {
		fail(reason, reasonlen, "its profile's signer has another name");
		goto done;
	}
	if (!find_extension(&intermediate, kOIDIntermediateMarker, sizeof(kOIDIntermediateMarker), &value) ||
	    !same_der(leaf.issuer, intermediate.subject)) {
		fail(reason, reasonlen, "its profile's signer is not issued by the developer authority");
		goto done;
	}
	ok = true;
done:
	if (leafData != NULL)
		CFRelease(leafData);
	if (intermediateData != NULL)
		CFRelease(intermediateData);
	return ok;
}

/* Whether the profile's value allows the one the signature asks for. */
static bool
allowed_string(CFTypeRef profile, CFStringRef value)
{
	char v[1024], p[1024];

	if (cstr(value, v, sizeof(v)) == NULL)
		return false;
	if (is(profile, CFStringGetTypeID()))
		return cstr(profile, p, sizeof(p)) != NULL && pc_string_allowed(p, v);
	if (is(profile, CFArrayGetTypeID())) {
		for (CFIndex i = 0; i < CFArrayGetCount(profile); i++)
			if (cstr(CFArrayGetValueAtIndex(profile, i), p, sizeof(p)) != NULL && pc_string_allowed(p, v))
				return true;
	}
	return false;
}

bool
pc_value_allowed(CFTypeRef profile, CFTypeRef value)
{
	if (profile == NULL)
		return false;
	if (is(value, CFBooleanGetTypeID()))
		return !CFBooleanGetValue(value) ||
		    (is(profile, CFBooleanGetTypeID()) && CFBooleanGetValue(profile));
	if (is(value, CFStringGetTypeID()))
		return allowed_string(profile, value);
	if (is(value, CFArrayGetTypeID())) {
		for (CFIndex i = 0; i < CFArrayGetCount(value); i++) {
			CFTypeRef item = CFArrayGetValueAtIndex(value, i);
			if (!is(item, CFStringGetTypeID()) || !allowed_string(profile, item))
				return false;
		}
		return true;
	}
	return false;
}

static bool
array_has_string(CFTypeRef array, CFStringRef s)
{
	if (!is(array, CFArrayGetTypeID()))
		return false;
	for (CFIndex i = 0; i < CFArrayGetCount(array); i++) {
		CFTypeRef item = CFArrayGetValueAtIndex(array, i);
		if (is(item, CFStringGetTypeID()) && CFEqual(item, s))
			return true;
	}
	return false;
}

struct entitlement_check {
	CFDictionaryRef profile;
	char *reason;
	size_t reasonlen;
	bool ok;
};

static void
check_entitlement(const void *key, const void *value, void *context)
{
	struct entitlement_check *c = context;
	char name[256];

	if (!c->ok)
		return;
	if (cstr(key, name, sizeof(name)) == NULL) {
		c->ok = fail(c->reason, c->reasonlen, "an entitlement's name is not readable");
		return;
	}
	if (pc_restricted(name) && !pc_value_allowed(CFDictionaryGetValue(c->profile, key), value))
		c->ok = fail(c->reason, c->reasonlen, "its provisioning profile does not allow %s", name);
}

/* The profile against the verified signature, at now. */
static bool
check_profile(const char *bundle, CFDictionaryRef signature, CFAbsoluteTime now,
    char *reason, size_t reasonlen)
{
	char path[PATH_MAX], team[64], bundleID[512], expected[600], appID[600];
	CFDataRef message = NULL, content = NULL;
	CFDictionaryRef profile = NULL;
	SecPolicyRef policy = NULL;
	SecTrustRef trust = NULL;
	bool ok = false;

	if ((size_t)snprintf(path, sizeof(path), "%s/Contents/embedded.provisionprofile", bundle) >= sizeof(path))
		return fail(reason, reasonlen, "its provisioning profile's path is too long");
	if ((message = read_file(path, reason, reasonlen)) == NULL)
		return false;

	policy = SecPolicyCreateBasicX509();
	if (policy == NULL || SecCMSVerifyCopyDataAndAttributes(message, NULL, policy, &trust, &content, NULL) != errSecSuccess ||
	    trust == NULL || content == NULL) {
		fail(reason, reasonlen, "its provisioning profile's signature does not verify");
		goto done;
	}
	profile = CFPropertyListCreateWithData(NULL, content, kCFPropertyListImmutable, NULL, NULL);
	if (!is(profile, CFDictionaryGetTypeID())) {
		fail(reason, reasonlen, "its provisioning profile is not a property list");
		goto done;
	}
	CFTypeRef created = get(profile, "CreationDate"), expires = get(profile, "ExpirationDate");
	if (!is(created, CFDateGetTypeID()) || !is(expires, CFDateGetTypeID())) {
		fail(reason, reasonlen, "its provisioning profile has no creation or expiration date");
		goto done;
	}

	/* R2: the signer's chain, to the vendor's roots only, at its creation. */
	CFArrayRef roots = SecGetAppleTrustAnchors(false);
	CFErrorRef error = NULL;
	if (roots == NULL || SecTrustSetAnchorCertificates(trust, roots) != errSecSuccess ||
	    SecTrustSetAnchorCertificatesOnly(trust, true) != errSecSuccess ||
	    SecTrustSetVerifyDate(trust, created) != errSecSuccess ||
	    !SecTrustEvaluateWithError(trust, &error)) {
		if (error != NULL)
			CFRelease(error);
		fail(reason, reasonlen, "its provisioning profile's signer does not draw to the vendor's roots at its creation");
		goto done;
	}
	CFMutableArrayRef chain = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	for (CFIndex i = 0; i < SecTrustGetCertificateCount(trust); i++)
		CFArrayAppendValue(chain, SecTrustGetCertificateAtIndex(trust, i));
	bool signer = pc_profile_signer_allowed(chain, reason, reasonlen);
	CFRelease(chain);
	if (!signer)
		goto done;

	/* R2: expired now. */
	if (CFDateGetAbsoluteTime(expires) <= now) {
		fail(reason, reasonlen, "its provisioning profile has expired");
		goto done;
	}
	/* For this system, and every device (Minkar has no device identifier). */
	if (!array_has_string(get(profile, "Platform"), CFSTR("OSX"))) {
		fail(reason, reasonlen, "its provisioning profile is not for this platform");
		goto done;
	}
	CFTypeRef all = get(profile, "ProvisionsAllDevices");
	if (!is(all, CFBooleanGetTypeID()) || !CFBooleanGetValue(all) || get(profile, "ProvisionedDevices") != NULL) {
		fail(reason, reasonlen, "its provisioning profile is for listed devices only");
		goto done;
	}

	/* R4 and R3: the signature's team, and its very certificate. */
	CFStringRef teamString = CFDictionaryGetValue(signature, CFSTR("team"));
	if (!array_has_string(get(profile, "TeamIdentifier"), teamString)) {
		fail(reason, reasonlen, "its provisioning profile is another team's");
		goto done;
	}
	CFTypeRef certificates = get(profile, "DeveloperCertificates");
	CFDataRef leaf = CFDictionaryGetValue(signature, CFSTR("leaf"));
	bool listed = false;
	for (CFIndex i = 0; is(certificates, CFArrayGetTypeID()) && i < CFArrayGetCount(certificates); i++)
		if (CFEqual(CFArrayGetValueAtIndex(certificates, i), leaf))
			listed = true;
	if (!listed) {
		fail(reason, reasonlen, "its signing certificate is not one of its provisioning profile's");
		goto done;
	}

	/* R4: this app. */
	CFTypeRef granted = get(profile, "Entitlements");
	if (!is(granted, CFDictionaryGetTypeID())) {
		fail(reason, reasonlen, "its provisioning profile has no entitlements");
		goto done;
	}
	CFTypeRef profileTeam = get(granted, "com.apple.developer.team-identifier");
	if (profileTeam != NULL && !(is(profileTeam, CFStringGetTypeID()) && CFEqual(profileTeam, teamString))) {
		fail(reason, reasonlen, "its provisioning profile's entitlements are another team's");
		goto done;
	}
	if (cstr(teamString, team, sizeof(team)) == NULL ||
	    cstr(CFDictionaryGetValue(signature, CFSTR("bundle-id")), bundleID, sizeof(bundleID)) == NULL ||
	    cstr(get(granted, "com.apple.application-identifier"), appID, sizeof(appID)) == NULL) {
		fail(reason, reasonlen, "its provisioning profile names no application");
		goto done;
	}
	snprintf(expected, sizeof(expected), "%s.%s", team, bundleID);
	if (!pc_string_allowed(appID, expected)) {
		fail(reason, reasonlen, "its provisioning profile is for another application (%s)", appID);
		goto done;
	}
	CFDictionaryRef asked = CFDictionaryGetValue(signature, CFSTR("entitlements"));
	CFTypeRef ownID = get(asked, "com.apple.application-identifier");
	char own[600];
	if (ownID != NULL && (cstr(ownID, own, sizeof(own)) == NULL || strcmp(own, expected) != 0)) {
		fail(reason, reasonlen, "its signature's application identifier is not its bundle's");
		goto done;
	}

	/* Every restricted entitlement it asks for. */
	struct entitlement_check c = { granted, reason, reasonlen, true };
	CFDictionaryApplyFunction(asked, check_entitlement, &c);
	ok = c.ok;
done:
	if (profile != NULL)
		CFRelease(profile);
	if (content != NULL)
		CFRelease(content);
	if (trust != NULL)
		CFRelease(trust);
	if (policy != NULL)
		CFRelease(policy);
	CFRelease(message);
	return ok;
}

bool
pc_check(const char *path, const uint8_t *cdhash, CFAbsoluteTime now, char *reason, size_t reasonlen)
{
	char bundle[PATH_MAX], real[PATH_MAX], exe[PATH_MAX], realExe[PATH_MAX];
	CFDataRef key = NULL;
	CFDictionaryRef signature = NULL;
	bool ok = false;

	reason[0] = '\0';
	if (!bundle_of(path, bundle, sizeof(bundle)))
		return fail(reason, reasonlen, "it is not an app bundle's executable");
	if (sSignatures == NULL)
		sSignatures = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
		    &kCFTypeDictionaryValueCallBacks);

	if (cdhash != NULL) {
		key = CFDataCreate(NULL, cdhash, 20);
		signature = CFDictionaryGetValue(sSignatures, key);
		if (signature != NULL)
			CFRetain(signature);
	}
	if (signature == NULL) {
		signature = copy_signature(bundle, reason, reasonlen);
		if (signature == NULL)
			goto done;
		/* The bundle's executable is the one launched... */
		CFStringRef exeString = CFDictionaryGetValue(signature, CFSTR("executable"));
		if (realpath(path, real) == NULL || exeString == NULL ||
		    !CFStringGetFileSystemRepresentation(exeString, exe, sizeof(exe)) ||
		    realpath(exe, realExe) == NULL || strcmp(real, realExe) != 0) {
			fail(reason, reasonlen, "it is not its bundle's main executable");
			goto done;
		}
		/* ...with the signature the kernel loaded. */
		CFDataRef found = CFDictionaryGetValue(signature, CFSTR("cdhash"));
		if (key != NULL && !CFEqual(found, key)) {
			fail(reason, reasonlen, "the signature on disk is not the one launched");
			goto done;
		}
		if (key != NULL) {
			if (CFDictionaryGetCount(sSignatures) >= kCachedMax)
				CFDictionaryRemoveAllValues(sSignatures);
			CFDictionarySetValue(sSignatures, key, signature);
		}
	}
	ok = check_profile(bundle, signature, now, reason, reasonlen);
done:
	if (signature != NULL)
		CFRelease(signature);
	if (key != NULL)
		CFRelease(key);
	return ok;
}
