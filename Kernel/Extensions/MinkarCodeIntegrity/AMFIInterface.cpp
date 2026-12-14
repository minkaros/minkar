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
 * The kernel's code signing interfaces, provided by Minkar's policy.
 *
 * Darwin 25's kernel does not read entitlements or trust caches itself: it
 * calls through two tables a kext registers, the AMFI interface (amfi_t,
 * libkern/libkern/amfi/amfi.h) and the image4 interface (img4_interface_t,
 * libkern/libkern/img4/interface.h). trust_cache_runtime_init()
 * (bsd/kern/kern_trustcache.c) panics when either is missing, so both are
 * registered from the kext's start, which mac_policy_initmach() runs
 * (osfmk/kern/startup.c) before it.
 *
 * What each entry does was worked out from its callers in xnu-12377.121.6
 * only; the file and line are given with each. Entries no x86-64 caller
 * reaches are noisy stubs: they log once and fail.
 *
 * Entitlements: the policy attaches an empty MinkarEntitlements object to
 * every signature it accepts (csblob_os_entitlements_set, which retains an
 * OSObject: bsd/kern/kern_cs.c:806). The kernel then calls adjustContext
 * once the signature's storage is final (accelerate_entitlement_queries,
 * bsd/kern/ubc_subr.c:4431), and that is where the XML entitlements are
 * read. Queries by process go through the process's main signature
 * (csproc_get_blob).
 *
 * Trust caches: modules use the version 1 format of kern/trustcache.h
 * (struct trust_cache_module1), the one Minkar's image build writes.
 * x86-64 machines are not expected to bring any at boot
 * (load_static_trust_cache, bsd/kern/kern_trustcache.c:1214), so these
 * functions serve trust caches loaded later.
 */

#include "MinkarCodeIntegrity.h"

#include <IOKit/IOLocks.h>
#include <libkern/c++/OSArray.h>
#include <libkern/c++/OSBoolean.h>
#include <libkern/c++/OSCollectionIterator.h>
#include <libkern/c++/OSDictionary.h>
#include <libkern/c++/OSString.h>
#include <libkern/c++/OSSymbol.h>
#include <libkern/c++/OSUnserialize.h>
#include <libkern/OSAtomic.h>

extern "C" {
#include <sys/proc.h>
#include <kern/trustcache.h>
/*
 * amfi_t holds a coreentitlements_t, which amfi.h declares only for the
 * kernel itself (XNU_KERNEL_PRIVATE); a provider needs its layout too.
 */
#define CORE_ENTITLEMENTS_I_KNOW_WHAT_IM_DOING
#include <CoreEntitlements/CoreEntitlementsPriv.h>
#include <libkern/amfi/amfi.h>
#include <libkern/img4/interface.h>
}

#define ENTITLEMENTS_MAX	(256 * 1024)

/* Logs a stub's name the first time it is called. */
#define STUB_ONCE(name) do { \
	static volatile SInt32 logged; \
	if (OSCompareAndSwap(0, 1, &logged)) { \
	        LOG("stub: %s is not implemented", name); \
	} \
} while (0)

#pragma mark Entitlements

int
mci_copy_entitlements(struct cs_blob *blob, OSDictionary **dict,
    CS_GenericBlob **xml, size_t *xml_len)
{
	void *start = NULL;
	size_t length = 0;
	char *text;
	OSObject *obj;
	OSString *errorString = NULL;
	int error;

	*dict = NULL;
	if (xml != NULL) {
		*xml = NULL;
		*xml_len = 0;
	}
	error = csblob_get_entitlements(blob, &start, &length);
	if (error || start == NULL) {
		return error;
	}
	if (length <= offsetof(CS_GenericBlob, data) || length > ENTITLEMENTS_MAX) {
		return length > ENTITLEMENTS_MAX ? E2BIG : EBADEXEC;
	}
	size_t text_len = length - offsetof(CS_GenericBlob, data);

	/* OSUnserializeXML wants a terminated string. */
	text = (char *)IOMallocData(text_len + 1);
	if (text == NULL) {
		return ENOMEM;
	}
	memcpy(text, ((CS_GenericBlob *)start)->data, text_len);
	text[text_len] = '\0';
	obj = OSUnserializeXML(text, text_len + 1, &errorString);
	IOFreeData(text, text_len + 1);
	if (errorString != NULL) {
		errorString->release();
	}
	*dict = OSDynamicCast(OSDictionary, obj);
	if (*dict == NULL) {
		if (obj != NULL) {
			obj->release();
		}
		return EBADEXEC;
	}
	if (xml != NULL) {
		*xml = (CS_GenericBlob *)IOMallocData(length);
		if (*xml == NULL) {
			(*dict)->release();
			*dict = NULL;
			return ENOMEM;
		}
		memcpy(*xml, start, length);
		*xml_len = length;
	}
	return 0;
}

/*
 * A signature's entitlements. Empty until adjustContext reads them; once
 * read they do not change, so queries take no lock. Invalidated when the
 * kernel marks the signature invalid (bsd/kern/kern_cs.c:514,
 * bsd/kern/ubc_subr.c:3958): it then answers no query.
 */
class MinkarEntitlements : public OSObject
{
	OSDeclareDefaultStructors(MinkarEntitlements);

public:
	OSDictionary   *fDict;
	CS_GenericBlob *fXML;
	size_t          fXMLLength;
	CS_GenericBlob * volatile fDER;	/* made from fDict on first request */
	size_t          fDERLength;
	volatile SInt32 fState;		/* kStateEmpty, kStateRead, kStateInvalid */

	enum { kStateEmpty = 0, kStateRead = 1, kStateInvalid = 2 };

	static MinkarEntitlements *create(void);
	virtual void free() APPLE_KEXT_OVERRIDE;

	/* The entitlement's value, not retained; NULL when absent. */
	OSObject *lookup(const char *name) const;
};

OSDefineMetaClassAndStructors(MinkarEntitlements, OSObject);

void
MinkarEntitlements::free()
{
	OSSafeReleaseNULL(fDict);
	if (fXML != NULL) {
		IOFreeData(fXML, fXMLLength);
		fXML = NULL;
	}
	if (fDER != NULL) {
		IOFreeData(fDER, fDERLength);
		fDER = NULL;
	}
	OSObject::free();
}

OSObject *
MinkarEntitlements::lookup(const char *name) const
{
	if (fState != kStateRead || fDict == NULL || name == NULL) {
		return NULL;
	}
	return fDict->getObject(name);
}

MinkarEntitlements *
MinkarEntitlements::create(void)
{
	MinkarEntitlements *ent = OSTypeAlloc(MinkarEntitlements);
	if (ent != NULL && !ent->init()) {
		ent->release();
		ent = NULL;
	}
	return ent;
}

OSObject *
mci_entitlements_create(void)
{
	return MinkarEntitlements::create();
}

static MinkarEntitlements *
entitlements_of(const void *os_entitlements)
{
	return OSDynamicCast(MinkarEntitlements,
	           (OSMetaClassBase *)const_cast<void *>(os_entitlements));
}

static MinkarEntitlements *
entitlements_of_proc(const proc_t proc)
{
	struct cs_blob *blob = csproc_get_blob(proc);
	if (blob == NULL) {
		return NULL;
	}
	return entitlements_of(csblob_os_entitlements_get(blob));
}

/* bsd/kern/kern_cs.c:514, bsd/kern/ubc_subr.c:3958 */
static void
ent_invalidate(void *os_entitlements)
{
	MinkarEntitlements *ent = entitlements_of(os_entitlements);
	if (ent != NULL) {
		ent->fState = MinkarEntitlements::kStateInvalid;
		OSSynchronizeIO();
	}
}

/*
 * csblob_entitlements_dictionary_copy (bsd/kern/kern_cs.c:787): a copy,
 * so the dictionary is returned retained.
 */
static void *
ent_asdict(void *os_entitlements)
{
	MinkarEntitlements *ent = entitlements_of(os_entitlements);
	if (ent == NULL || ent->fState != MinkarEntitlements::kStateRead || ent->fDict == NULL) {
		return NULL;
	}
	ent->fDict->retain();
	return ent->fDict;
}

/*
 * CS_OPS_ENTITLEMENTS_BLOB (bsd/kern/kern_proc.c:3928): the caller copies
 * the blob out and frees it with kfree_data(blob, ntohl(blob->length)),
 * so it gets its own copy from the data heap.
 */
static bool
ent_get_xml(void *os_entitlements, CS_GenericBlob **blob)
{
	MinkarEntitlements *ent = entitlements_of(os_entitlements);
	if (ent == NULL || ent->fState != MinkarEntitlements::kStateRead || ent->fXML == NULL) {
		return false;
	}
	CS_GenericBlob *copy = (CS_GenericBlob *)IOMallocData(ent->fXMLLength);
	if (copy == NULL) {
		return false;
	}
	memcpy(copy, ent->fXML, ent->fXMLLength);
	*blob = copy;
	return true;
}

#pragma mark DER entitlements

/*
 * The DER form of the entitlements, as signatures carry it next to the XML
 * (CSSLOT_DER_ENTITLEMENTS): [APPLICATION 16] { INTEGER 1, dictionary },
 * a dictionary being [CONTEXT 16] { SEQUENCE { UTF8String key, value } ... }
 * with its entries in the byte order of their keys, a value a BOOLEAN, a
 * UTF8String, a SEQUENCE (an array) or a dictionary. Worked out from the 33
 * distinct pairs of XML and DER entitlements in the designated apps'
 * signatures (third-party binaries, 12 Dec 2026), which this encoding
 * reproduces byte for byte. Those pairs hold no number, data, date or real:
 * entitlements with one are not encoded.
 */
#define DER_MAX_DEPTH	32

static size_t
der_length_size(size_t len)
{
	size_t n = 1;
	if (len >= 0x80) {
		for (size_t v = len; v != 0; v >>= 8) {
			n++;
		}
	}
	return n;
}

static size_t
der_tlv_size(size_t len)
{
	return 1 + der_length_size(len) + len;
}

/* Writes a tag and a length; returns where the contents go. */
static uint8_t *
der_put_header(uint8_t *p, uint8_t tag, size_t len)
{
	*p++ = tag;
	if (len < 0x80) {
		*p++ = (uint8_t)len;
		return p;
	}
	size_t n = der_length_size(len) - 1;
	*p++ = (uint8_t)(0x80 | n);
	for (size_t i = n; i > 0; i--) {
		*p++ = (uint8_t)(len >> ((i - 1) * 8));
	}
	return p;
}

/* A dictionary's keys in byte order (strcmp compares as unsigned char). */
static const OSSymbol **
der_sorted_keys(OSDictionary *dict, unsigned int *count)
{
	unsigned int n = dict->getCount();
	*count = n;
	if (n == 0) {
		return NULL;
	}
	const OSSymbol **keys = (const OSSymbol **)IOMallocZeroData(n * sizeof(*keys));
	if (keys == NULL) {
		return NULL;
	}
	OSCollectionIterator *it = OSCollectionIterator::withCollection(dict);
	unsigned int i = 0;
	const OSSymbol *key;
	while (it != NULL && i < n && (key = OSDynamicCast(OSSymbol, it->getNextObject())) != NULL) {
		unsigned int j = i++;
		while (j > 0 && strcmp(keys[j - 1]->getCStringNoCopy(), key->getCStringNoCopy()) > 0) {
			keys[j] = keys[j - 1];
			j--;
		}
		keys[j] = key;
	}
	OSSafeReleaseNULL(it);
	if (i != n) {
		IOFreeData(keys, n * sizeof(*keys));
		return NULL;
	}
	return keys;
}

static bool der_contents_size(OSObject *obj, unsigned int depth, uint8_t *tag, size_t *len);

static bool
der_dict_contents_size(OSDictionary *dict, unsigned int depth, size_t *len)
{
	unsigned int n;
	const OSSymbol **keys = der_sorted_keys(dict, &n);
	size_t total = 0;
	bool ok = keys != NULL || n == 0;

	for (unsigned int i = 0; ok && i < n; i++) {
		uint8_t tag;
		size_t vlen;
		ok = der_contents_size(dict->getObject(keys[i]), depth + 1, &tag, &vlen);
		if (ok) {
			total += der_tlv_size(der_tlv_size(keys[i]->getLength()) + der_tlv_size(vlen));
		}
	}
	if (keys != NULL) {
		IOFreeData(keys, n * sizeof(*keys));
	}
	*len = total;
	return ok;
}

/* A value's tag and the length of its contents; false for what is not encoded. */
static bool
der_contents_size(OSObject *obj, unsigned int depth, uint8_t *tag, size_t *len)
{
	if (obj == NULL || depth > DER_MAX_DEPTH) {
		return false;
	}
	if (OSDynamicCast(OSBoolean, obj) != NULL) {
		*tag = 0x01;
		*len = 1;
		return true;
	}
	if (OSString *str = OSDynamicCast(OSString, obj)) {
		*tag = 0x0c;
		*len = str->getLength();
		return true;
	}
	if (OSArray *array = OSDynamicCast(OSArray, obj)) {
		size_t total = 0;
		for (unsigned int i = 0; i < array->getCount(); i++) {
			uint8_t t;
			size_t l;
			if (!der_contents_size(array->getObject(i), depth + 1, &t, &l)) {
				return false;
			}
			total += der_tlv_size(l);
		}
		*tag = 0x30;
		*len = total;
		return true;
	}
	if (OSDictionary *dict = OSDynamicCast(OSDictionary, obj)) {
		*tag = 0xb0;
		return der_dict_contents_size(dict, depth, len);
	}
	LOG("entitlements with a %s value are not encoded in DER",
	    obj->getMetaClass()->getClassName());
	return false;
}

/* Writes a value whose size der_contents_size gave; returns the end. */
static uint8_t *
der_put(uint8_t *p, OSObject *obj, unsigned int depth)
{
	uint8_t tag;
	size_t len;

	if (!der_contents_size(obj, depth, &tag, &len)) {
		return NULL;
	}
	p = der_put_header(p, tag, len);
	if (OSBoolean *b = OSDynamicCast(OSBoolean, obj)) {
		*p++ = b->isTrue() ? 0xff : 0x00;
	} else if (OSString *str = OSDynamicCast(OSString, obj)) {
		memcpy(p, str->getCStringNoCopy(), len);
		p += len;
	} else if (OSArray *array = OSDynamicCast(OSArray, obj)) {
		for (unsigned int i = 0; p != NULL && i < array->getCount(); i++) {
			p = der_put(p, array->getObject(i), depth + 1);
		}
	} else if (OSDictionary *dict = OSDynamicCast(OSDictionary, obj)) {
		unsigned int n;
		const OSSymbol **keys = der_sorted_keys(dict, &n);
		if (keys == NULL && n != 0) {
			return NULL;
		}
		for (unsigned int i = 0; p != NULL && i < n; i++) {
			OSObject *value = dict->getObject(keys[i]);
			uint8_t vtag;
			size_t vlen, klen = keys[i]->getLength();
			if (!der_contents_size(value, depth + 1, &vtag, &vlen)) {
				p = NULL;
				break;
			}
			p = der_put_header(p, 0x30, der_tlv_size(klen) + der_tlv_size(vlen));
			p = der_put_header(p, 0x0c, klen);
			memcpy(p, keys[i]->getCStringNoCopy(), klen);
			p += klen;
			p = der_put(p, value, depth + 1);
		}
		if (keys != NULL) {
			IOFreeData(keys, n * sizeof(*keys));
		}
	}
	return p;
}

/* The DER blob for a dictionary, in a CS_GenericBlob; NULL when it cannot be made. */
static CS_GenericBlob *
der_blob(OSDictionary *dict, size_t *blob_len)
{
	static const uint8_t version[] = { 0x02, 0x01, 0x01 };
	uint8_t tag;
	size_t dlen;

	if (!der_contents_size(dict, 0, &tag, &dlen)) {
		return NULL;
	}
	size_t inner = sizeof(version) + der_tlv_size(dlen);
	size_t total = sizeof(CS_GenericBlob) + der_tlv_size(inner);
	if (total > ENTITLEMENTS_MAX) {
		return NULL;
	}
	CS_GenericBlob *blob = (CS_GenericBlob *)IOMallocZeroData(total);
	if (blob == NULL) {
		return NULL;
	}
	uint8_t *start = (uint8_t *)blob + sizeof(CS_GenericBlob);
	uint8_t *p = der_put_header(start, 0x70, inner);
	memcpy(p, version, sizeof(version));
	p = der_put(p + sizeof(version), dict, 0);
	if (p != (uint8_t *)blob + total) {
		IOFreeData(blob, total);
		return NULL;
	}
	blob->magic = htonl(CSMAGIC_EMBEDDED_DER_ENTITLEMENTS);
	blob->length = htonl((uint32_t)total);
	*blob_len = total;
	return blob;
}

/*
 * CS_OPS_DER_ENTITLEMENTS_BLOB (bsd/kern/kern_proc.c:3964) asks for the
 * XML entitlements converted to DER when the signature has no DER blob. The
 * caller copies the blob out and does not free it: it stays with the
 * entitlements, made once.
 */
static bool
ent_get_transmuted(void *os_entitlements, const CS_GenericBlob **blob)
{
	MinkarEntitlements *ent = entitlements_of(os_entitlements);
	if (ent == NULL || ent->fState != MinkarEntitlements::kStateRead || ent->fDict == NULL) {
		return false;
	}
	if (ent->fDER == NULL) {
		size_t len = 0;
		CS_GenericBlob *der = der_blob(ent->fDict, &len);
		if (der == NULL) {
			return false;
		}
		ent->fDERLength = len;
		if (!OSCompareAndSwapPtr(NULL, der, &ent->fDER)) {
			IOFreeData(der, len);
		}
	}
	*blob = ent->fDER;
	return true;
}

/*
 * accelerate_entitlement_queries (bsd/kern/ubc_subr.c:4487): called with no
 * monitor context once the signature's storage is final. A signature no
 * policy attached an object to (csb_entitlements NULL) has nothing to read.
 * The blob passed is a temporary copy (ubc_cs_blob_add's tmp_blob), so
 * nothing keeps a pointer to it.
 */
static kern_return_t
ent_adjust_context(void *os_entitlements, struct cs_blob *blob,
    const CEContext_t *ce_ctx)
{
	if (os_entitlements == NULL) {
		return KERN_SUCCESS;
	}
	if (ce_ctx != NULL) {
		/* Only with a code signing monitor: CODE_SIGNING_MONITOR is 0. */
		STUB_ONCE("OSEntitlements.adjustContext with a monitor context");
		return KERN_NOT_SUPPORTED;
	}
	MinkarEntitlements *ent = entitlements_of(os_entitlements);
	if (ent == NULL) {
		return KERN_INVALID_ARGUMENT;
	}
	if (ent->fState != MinkarEntitlements::kStateEmpty) {
		return KERN_SUCCESS;
	}
	OSDictionary *dict = NULL;
	CS_GenericBlob *xml = NULL;
	size_t xml_len = 0;
	int error = mci_copy_entitlements(blob, &dict, &xml, &xml_len);
	if (error) {
		LOG("cannot read a signature's entitlements (error %d)", error);
		return KERN_FAILURE;
	}
	if (dict == NULL) {
		const CS_GenericBlob *der = NULL;
		size_t der_len = 0;
		if (csblob_get_der_entitlements(blob, &der, &der_len) == 0 && der != NULL) {
			/*
			 * None of the 966 Mach-O files of the designated apps
			 * has DER entitlements without XML (12 Dec 2026): the
			 * stub says so if one comes.
			 */
			STUB_ONCE("DER-only entitlements (read as none)");
		}
	}
	ent->fDict = dict;
	ent->fXML = xml;
	ent->fXMLLength = xml_len;
	OSCompareAndSwap(MinkarEntitlements::kStateEmpty, MinkarEntitlements::kStateRead, &ent->fState);
	return KERN_SUCCESS;
}

/*
 * ubc_subr.c:4461, inside #if CODE_SIGNING_MONITOR, which is 0 on every
 * kernel Minkar builds (bsd/sys/code_signing.h): never compiled in.
 */
static kern_return_t
ent_adjust_context_with_monitor(void *os_entitlements __unused,
    const CEQueryContext_t ce_ctx __unused, const void *monitor_sig_obj __unused,
    const char *identity __unused, const uint32_t code_signing_flags __unused)
{
	STUB_ONCE("OSEntitlements.adjustContextWithMonitor");
	return KERN_NOT_SUPPORTED;
}

/*
 * The queries: KERN_SUCCESS when the entitlement holds, KERN_NOT_FOUND when
 * it does not (iokit/bsddev/IOKitBSDInit.cpp:1581-1752 and
 * iokit/Kernel/IOUserClient.cpp:1594 test for KERN_SUCCESS only).
 */
static kern_return_t
query_boolean(MinkarEntitlements *ent, const char *name)
{
	if (ent == NULL) {
		return KERN_NOT_FOUND;
	}
	return ent->lookup(name) == kOSBooleanTrue ? KERN_SUCCESS : KERN_NOT_FOUND;
}

/*
 * A string entitlement holds a value when it is that string, or (Minkar's
 * choice, no source) an array of strings that has it.
 */
static kern_return_t
query_string(MinkarEntitlements *ent, const char *name, const char *value)
{
	if (ent == NULL || value == NULL) {
		return KERN_NOT_FOUND;
	}
	OSObject *obj = ent->lookup(name);
	OSString *str = OSDynamicCast(OSString, obj);
	if (str != NULL) {
		return str->isEqualTo(value) ? KERN_SUCCESS : KERN_NOT_FOUND;
	}
	OSArray *array = OSDynamicCast(OSArray, obj);
	if (array != NULL) {
		for (unsigned int i = 0; i < array->getCount(); i++) {
			str = OSDynamicCast(OSString, array->getObject(i));
			if (str != NULL && str->isEqualTo(value)) {
				return KERN_SUCCESS;
			}
		}
	}
	return KERN_NOT_FOUND;
}

/* The callers release the object (IOKitBSDInit.cpp:1760). */
static kern_return_t
copy_object(MinkarEntitlements *ent, const char *name, void **object)
{
	if (ent == NULL) {
		return KERN_NOT_FOUND;
	}
	OSObject *obj = ent->lookup(name);
	if (obj == NULL) {
		return KERN_NOT_FOUND;
	}
	obj->retain();
	*object = obj;
	return KERN_SUCCESS;
}

static kern_return_t
ent_query_boolean(const void *os_entitlements, const char *name)
{
	return query_boolean(entitlements_of(os_entitlements), name);
}

static kern_return_t
ent_query_boolean_proc(const proc_t proc, const char *name)
{
	return query_boolean(entitlements_of_proc(proc), name);
}

static kern_return_t
ent_query_string(const void *os_entitlements, const char *name, const char *value)
{
	return query_string(entitlements_of(os_entitlements), name, value);
}

static kern_return_t
ent_query_string_proc(const proc_t proc, const char *name, const char *value)
{
	return query_string(entitlements_of_proc(proc), name, value);
}

static kern_return_t
ent_copy_object(const void *os_entitlements, const char *name, void **object)
{
	return copy_object(entitlements_of(os_entitlements), name, object);
}

static kern_return_t
ent_copy_object_proc(const proc_t proc, const char *name, void **object)
{
	return copy_object(entitlements_of_proc(proc), name, object);
}

/*
 * No caller in the kernel: amfi.h declares get_legacy_profile_exemptions,
 * get_udid and query_context_to_object, and nothing in xnu-12377.121.6
 * calls them.
 */
static bool
stub_legacy_profile_exemptions(const uint8_t **profile __unused, size_t *length __unused)
{
	STUB_ONCE("get_legacy_profile_exemptions");
	return false;
}

static bool
stub_get_udid(const uint8_t **udid __unused, size_t *length __unused)
{
	STUB_ONCE("get_udid");
	return false;
}

static void *
stub_query_context_to_object(CEQueryContext_t ctx __unused)
{
	STUB_ONCE("query_context_to_object");
	return NULL;
}

/*
 * Memory tagging (kern_exec.c:1355, 4190): x86-64 has none, so no process
 * opts out of it or runs it in soft mode.
 */
static bool
mte_soft_mode(const proc_t proc __unused)
{
	return false;
}

static bool
mte_blob_false(struct cs_blob *blob __unused)
{
	return false;
}

#pragma mark Trust caches

static TCReturn_t
tc_return(TCReturnCode_t code, uint32_t unique)
{
	TCReturn_t ret = {};
	ret.component = 0;
	ret.error = code;
	ret.uniqueError = unique;
	return ret;
}

#define TC_OK		tc_return(kTCReturnSuccess, 0)

/* A version 1 module: its size matches its entry count. */
static TCReturn_t
tc_check_module(const uint8_t *addr, size_t size)
{
	const struct trust_cache_module1 *module = (const struct trust_cache_module1 *)addr;

	if (addr == NULL || size < sizeof(*module)) {
		return tc_return(kTCReturnError, 1);
	}
	if (module->version != 1) {
		return tc_return(kTCReturnError, 2);
	}
	if (module->num_entries > (size - sizeof(*module)) / sizeof(module->entries[0])) {
		return tc_return(kTCReturnError, 3);
	}
	return TC_OK;
}

static size_t
tc_module_size(const uint8_t *addr)
{
	const struct trust_cache_module1 *module = (const struct trust_cache_module1 *)addr;
	return sizeof(*module) + module->num_entries * sizeof(module->entries[0]);
}

static TCReturn_t
tc_extract_module(TrustCache_t *tc, const uint8_t *addr, size_t size)
{
	TCReturn_t ret = tc_check_module(addr, size);
	if (ret.error != kTCReturnSuccess) {
		return ret;
	}
	const struct trust_cache_module1 *module = (const struct trust_cache_module1 *)addr;
	tc->next = NULL;
	memcpy(tc->uuid, module->uuid, kUUIDSize);
	tc->capabilities = kTCCapabilityNone;
	tc->module = addr;
	tc->moduleSize = tc_module_size(addr);
	return TC_OK;
}

static const TrustCache_t *
tc_find_uuid(const TrustCache_t *list, const uint8_t uuid[kUUIDSize])
{
	for (; list != NULL; list = list->next) {
		if (memcmp(list->uuid, uuid, kUUIDSize) == 0) {
			return list;
		}
	}
	return NULL;
}

static const TrustCache_t *
tc_find_runtime_uuid(const TrustCacheRuntime_t *rt, const uint8_t uuid[kUUIDSize])
{
	const TrustCache_t *tc = tc_find_uuid(rt->staticTrustCaches, uuid);
	if (tc == NULL && rt->mutableRT != NULL) {
		tc = tc_find_uuid(rt->mutableRT->loadedTrustCaches, uuid);
	}
	return tc;
}

/*
 * kern_trustcache.c:1270 (boot modules, static and engineering) and :698
 * (legacy modules). The caller owns the TrustCache_t and the module's
 * memory, and keeps them while loaded. Called with the runtime locked, or
 * at boot before anything else runs.
 */
static TCReturn_t
tc_load_module(TrustCacheRuntime_t *rt, const TCType_t type, TrustCache_t *tc,
    const uintptr_t addr, const size_t size)
{
	if (rt == NULL || tc == NULL || type == kTCTypeInvalid || type >= kTCTypeTotal) {
		return tc_return(kTCReturnError, 10);
	}
	if (type == kTCTypeLegacy && !rt->allowLegacyTC) {
		return tc_return(kTCReturnError, 11);
	}
	if (type == kTCTypeEngineering && !rt->allowEngineeringTC) {
		return tc_return(kTCReturnError, 12);
	}
	TCReturn_t ret = tc_extract_module(tc, (const uint8_t *)addr, size);
	if (ret.error != kTCReturnSuccess) {
		return ret;
	}
	if (tc_find_runtime_uuid(rt, tc->uuid) != NULL) {
		return tc_return(kTCReturnDuplicate, 0);
	}
	tc->type = type;
	if (type == kTCTypeStatic) {
		tc->next = const_cast<TrustCache_t *>(rt->staticTrustCaches);
		rt->staticTrustCaches = tc;
	} else {
		if (rt->mutableRT == NULL) {
			return tc_return(kTCReturnError, 13);
		}
		tc->next = rt->mutableRT->loadedTrustCaches;
		rt->mutableRT->loadedTrustCaches = tc;
		rt->mutableRT->loadedCount++;
	}
	return TC_OK;
}

/*
 * An image4 payload and its manifest. The kernel's only caller is the arm
 * pmap's (osfmk/arm/pmap/pmap.c, PMAP_CS_PPL_MONITOR); no x86-64 path
 * reaches it, and Minkar's image4 interface validates no manifests.
 */
static TCReturn_t
tc_load(TrustCacheRuntime_t *rt __unused, TCType_t type __unused, TrustCache_t *tc __unused,
    const uintptr_t payload __unused, const size_t payload_size __unused,
    const uintptr_t manifest __unused, const size_t manifest_size __unused)
{
	STUB_ONCE("TrustCache.load (image4 trust caches)");
	return tc_return(kTCReturnError, 20);
}

static const struct trust_cache_entry1 *
tc_lookup(const TrustCache_t *tc, const uint8_t cdhash[kTCEntryHashSize])
{
	const struct trust_cache_module1 *module = (const struct trust_cache_module1 *)tc->module;
	const struct trust_cache_entry1 *found = NULL;

	/* Linear: a module is not required to be sorted. */
	for (uint32_t i = 0; i < module->num_entries && found == NULL; i++) {
		if (memcmp(module->entries[i].cdhash, cdhash, kTCEntryHashSize) == 0) {
			found = &module->entries[i];
		}
	}
	return found;
}

static bool
tc_query_list(const TrustCache_t *list, const uint8_t cdhash[kTCEntryHashSize],
    TrustCacheQueryToken_t *token)
{
	for (; list != NULL; list = list->next) {
		const struct trust_cache_entry1 *entry = tc_lookup(list, cdhash);
		if (entry != NULL) {
			if (token != NULL) {
				token->trustCache = list;
				token->trustCacheEntry = entry;
			}
			return true;
		}
	}
	return false;
}

/* kern_trustcache.c:748, called with the runtime locked shared. */
static TCReturn_t
tc_query(const TrustCacheRuntime_t *rt, TCQueryType_t type,
    const uint8_t cdhash[kTCEntryHashSize], TrustCacheQueryToken_t *token)
{
	if (rt == NULL || cdhash == NULL || type >= kTCQueryTypeTotal) {
		return tc_return(kTCReturnError, 30);
	}
	if ((type == kTCQueryTypeStatic || type == kTCQueryTypeAll) &&
	    tc_query_list(rt->staticTrustCaches, cdhash, token)) {
		return TC_OK;
	}
	if ((type == kTCQueryTypeLoadable || type == kTCQueryTypeAll) && rt->mutableRT != NULL &&
	    tc_query_list(rt->mutableRT->loadedTrustCaches, cdhash, token)) {
		return TC_OK;
	}
	return tc_return(kTCReturnNotFound, 0);
}

/* kern_trustcache.c:1339: Minkar's modules declare no capabilities. */
static TCReturn_t
tc_get_capabilities(const TrustCache_t *tc, TCCapabilities_t *caps)
{
	if (tc == NULL || caps == NULL) {
		return tc_return(kTCReturnError, 40);
	}
	*caps = tc->capabilities;
	return TC_OK;
}

static const struct trust_cache_entry1 *
token_entry(const TrustCacheQueryToken_t *token)
{
	if (token == NULL || token->trustCache == NULL) {
		return NULL;
	}
	return (const struct trust_cache_entry1 *)token->trustCacheEntry;
}

/* bsd/vm/vm_unix.c:1625 */
static TCReturn_t
tc_query_get_type(const TrustCacheQueryToken_t *token, TCType_t *type)
{
	if (token_entry(token) == NULL || type == NULL) {
		return tc_return(kTCReturnError, 50);
	}
	*type = token->trustCache->type;
	return TC_OK;
}

static TCReturn_t
tc_query_get_capabilities(const TrustCacheQueryToken_t *token, TCCapabilities_t *caps)
{
	if (token_entry(token) == NULL || caps == NULL) {
		return tc_return(kTCReturnError, 51);
	}
	*caps = token->trustCache->capabilities;
	return TC_OK;
}

static TCReturn_t
tc_query_get_hash_type(const TrustCacheQueryToken_t *token, uint8_t *hash_type)
{
	const struct trust_cache_entry1 *entry = token_entry(token);
	if (entry == NULL || hash_type == NULL) {
		return tc_return(kTCReturnError, 52);
	}
	*hash_type = entry->hash_type;
	return TC_OK;
}

static TCReturn_t
tc_query_get_flags(const TrustCacheQueryToken_t *token, uint64_t *flags)
{
	const struct trust_cache_entry1 *entry = token_entry(token);
	if (entry == NULL || flags == NULL) {
		return tc_return(kTCReturnError, 53);
	}
	*flags = entry->flags;
	return TC_OK;
}

/* Version 1 entries carry no launch constraint category: 0. */
static TCReturn_t
tc_query_get_constraint_category(const TrustCacheQueryToken_t *token, uint8_t *category)
{
	if (token_entry(token) == NULL || category == NULL) {
		return tc_return(kTCReturnError, 54);
	}
	*category = 0;
	return TC_OK;
}

static TCReturn_t
tc_query_get_uuid(const TrustCacheQueryToken_t *token, uint8_t uuid[kUUIDSize])
{
	if (token_entry(token) == NULL || uuid == NULL) {
		return tc_return(kTCReturnError, 55);
	}
	memcpy(uuid, token->trustCache->uuid, kUUIDSize);
	return TC_OK;
}

/* A trust cache that answers no query, for its module's UUID only. */
static TCReturn_t
tc_construct_invalid(TrustCache_t *tc, const uint8_t *addr, size_t size)
{
	if (tc == NULL) {
		return tc_return(kTCReturnError, 60);
	}
	TCReturn_t ret = tc_extract_module(tc, addr, size);
	tc->type = kTCTypeInvalid;
	tc->module = NULL;
	tc->moduleSize = 0;
	return ret;
}

/* kern_trustcache.c:779 */
static TCReturn_t
tc_check_runtime_for_uuid(const TrustCacheRuntime_t *rt, const uint8_t uuid[kUUIDSize],
    const TrustCache_t **found)
{
	if (rt == NULL || uuid == NULL) {
		return tc_return(kTCReturnError, 70);
	}
	const TrustCache_t *tc = tc_find_runtime_uuid(rt, uuid);
	if (found != NULL) {
		*found = tc;
	}
	return tc != NULL ? TC_OK : tc_return(kTCReturnNotFound, 0);
}

static TCReturn_t
tc_get_module(const TrustCache_t *tc, const uint8_t **addr, size_t *size)
{
	if (tc == NULL || tc->module == NULL || addr == NULL || size == NULL) {
		return tc_return(kTCReturnError, 80);
	}
	*addr = tc->module;
	*size = tc->moduleSize;
	return TC_OK;
}

static TCReturn_t
tc_get_uuid(const TrustCache_t *tc, uint8_t uuid[kUUIDSize])
{
	if (tc == NULL || uuid == NULL) {
		return tc_return(kTCReturnError, 81);
	}
	memcpy(uuid, tc->uuid, kUUIDSize);
	return TC_OK;
}

#pragma mark The interfaces

static const amfi_t sAMFI = {
	.OSEntitlements_invalidate = ent_invalidate,
	.OSEntitlements_asdict = ent_asdict,
	/*
	 * A CoreEntitlements query: only the arm64 code signing monitor's paths
	 * call it, and its error values are the library's own, which Minkar
	 * does not have. Left NULL, like the CoreEntitlements table below.
	 */
	.OSEntitlements_query = NULL,
	.OSEntitlements_get_transmuted = ent_get_transmuted,
	.OSEntitlements_get_xml = ent_get_xml,
	.CoreEntitlements = {},
	.get_legacy_profile_exemptions = stub_legacy_profile_exemptions,
	.get_udid = stub_get_udid,
	.query_context_to_object = stub_query_context_to_object,
	.TrustCache = {
		.version = TRUST_CACHE_INTERFACE_VERSION,
		.loadModule = tc_load_module,
		.load = tc_load,
		.query = tc_query,
		.getCapabilities = tc_get_capabilities,
		.queryGetTCType = tc_query_get_type,
		.queryGetCapabilities = tc_query_get_capabilities,
		.queryGetHashType = tc_query_get_hash_type,
		.queryGetFlags = tc_query_get_flags,
		.queryGetConstraintCategory = tc_query_get_constraint_category,
		.queryGetUUID = tc_query_get_uuid,
		.constructInvalid = tc_construct_invalid,
		.checkRuntimeForUUID = tc_check_runtime_for_uuid,
		.extractModule = tc_extract_module,
		.getModule = tc_get_module,
		.getUUID = tc_get_uuid,
	},
	.OSEntitlements = {
		.version = OSENTITLEMENTS_INTERFACE_VERSION,
		.adjustContext = ent_adjust_context,
		.adjustContextWithMonitor = ent_adjust_context_with_monitor,
		.adjustContextWithoutMonitor = NULL,	/* adjustContext is used when set */
		.queryEntitlementBoolean = ent_query_boolean,
		.queryEntitlementBooleanWithProc = ent_query_boolean_proc,
		.queryEntitlementString = ent_query_string,
		.queryEntitlementStringWithProc = ent_query_string_proc,
		.copyEntitlementAsOSObject = ent_copy_object,
		.copyEntitlementAsOSObjectWithProc = ent_copy_object_proc,
	},
	.has_mte_soft_mode = mte_soft_mode,
	.has_mte_opt_out = mte_blob_false,
	.has_mte_inheritance_opt_out = mte_blob_false,
	.has_mte_data_tagging_opt_out = mte_blob_false,
	.has_mte_alias_restriction_opt_in = mte_blob_false,
};

/*
 * The image4 interface. The kernel only checks that it is registered
 * (kern_trustcache.c:583) and, before taking an image4 object apart, that
 * its version is at least 15 (kern_trustcache.c:945); below that the load
 * is refused. Minkar validates no image4 objects, so its version is 1 (a
 * choice, no source) and every function is NULL.
 */
static const img4_interface_t sImage4 = {
	.i4if_version = 1,
};

void
mci_register_interfaces(void)
{
	img4_interface_register(&sImage4);
	amfi_interface_register(&sAMFI);
	LOG("AMFI interface %u (trust cache %u, entitlements %u) and image4 interface registered",
	    KERN_AMFI_INTERFACE_VERSION, sAMFI.TrustCache.version, sAMFI.OSEntitlements.version);
}

/*
 * dyld's policy (amfi_check_dyld_policy_self, Libraries/dyld/minkar/
 * dyld_stubs.c, through mpo_policy_syscall in MinkarCodeIntegrity.cpp): what
 * the calling process lets dyld do with its environment and paths. Block 4
 * of stage 3 (ADR 0003, section 13; decided 12 Dec 2026, option A).
 *
 * Restricted: dyld takes no DYLD_* variable from the environment, does not
 * expand @executable_path or the main executable's @loader_path rpaths, and
 * has no fallback paths; only interposing. A process is restricted when
 *   - it is setuid or setgid, its main executable has a __RESTRICT segment
 *     (dyld's input) or the kernel marks it CS_RESTRICT: the rule of
 *     dyld-750's fallback, configureProcessRestrictions in dyld2.cpp
 *     (published, APSL 2.0), which this replaces;
 *   - it is a platform binary (in the trust cache) and System Integrity
 *     Protection is on (CSR_ALLOW_TASK_FOR_PID refused), as dyld-750 tied
 *     CS_RESTRICT to SIP. No main executable of the system uses @-paths.
 * Hardened: a process with the hardened runtime and without
 * com.apple.security.cs.allow-dyld-environment-variables, the entitlement
 * the public documentation of the hardened runtime names for it, gets no
 * DYLD_* variable (paths, printing, the shared cache's directory); it keeps
 * its @-paths (apps load their own frameworks through them), the fallback
 * paths and interposing.
 * Anything else gets what dyld-750's fallback gave an unrestricted process:
 * all of the above, and no failed insertions, as there. dyld-750's
 * loosening for library validation (CS_REQUIRE_LV) is not carried: stricter,
 * never less safe. The embedded, development and libSystem-override
 * variables stay refused to everyone.
 */
#define MCI_DYLD_IN_RESTRICT_SEG	(1ULL << 1)	/* dyld/minkar/include/libamfi.h */
#define MCI_DYLD_OUT_AT_PATH		(1ULL << 0)
#define MCI_DYLD_OUT_PATH_VARS		(1ULL << 1)
#define MCI_DYLD_OUT_CUSTOM_CACHE	(1ULL << 2)
#define MCI_DYLD_OUT_FALLBACK_PATHS	(1ULL << 3)
#define MCI_DYLD_OUT_PRINT_VARS		(1ULL << 4)
#define MCI_DYLD_OUT_INTERPOSING	(1ULL << 6)

extern "C" int csr_check(uint32_t mask);
#define MCI_CSR_ALLOW_TASK_FOR_PID	(1 << 2)	/* bsd/sys/csr.h */

uint64_t
mci_dyld_policy(struct proc *p, uint64_t input)
{
	if ((input & MCI_DYLD_IN_RESTRICT_SEG) || proc_issetugid(p) || cs_restricted(p) ||
	    (csproc_get_platform_binary(p) && csr_check(MCI_CSR_ALLOW_TASK_FOR_PID) != 0)) {
		return MCI_DYLD_OUT_INTERPOSING;
	}
	if (csproc_hardened_runtime(p) &&
	    query_boolean(entitlements_of_proc(p),
	    "com.apple.security.cs.allow-dyld-environment-variables") != KERN_SUCCESS) {
		return MCI_DYLD_OUT_AT_PATH | MCI_DYLD_OUT_FALLBACK_PATHS | MCI_DYLD_OUT_INTERPOSING;
	}
	return MCI_DYLD_OUT_AT_PATH | MCI_DYLD_OUT_PATH_VARS | MCI_DYLD_OUT_CUSTOM_CACHE |
	       MCI_DYLD_OUT_FALLBACK_PATHS | MCI_DYLD_OUT_PRINT_VARS | MCI_DYLD_OUT_INTERPOSING;
}
