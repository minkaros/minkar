/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Browsers: Bonjour services of a type (and domain) found with DNS-SD
 * (DNSServiceBrowse, dns_sd.h), and with their TXT records when the
 * descriptor asks for them (DNSServiceQueryRecord of the service's TXT
 * record). A result is a service, with the interfaces it was seen on; the
 * results changed handler is called with the old and the new result of
 * each change (NULL for none), on the browser's queue, and says when a
 * batch of changes is complete.
 */

#include "internal.h"
#include <dns_sd.h>
#include <net/if.h>

/* ----------------------------------------------------------- descriptors */

struct nw_browse_descriptor_s {
	NW_HEADER;
	char *type, *domain;
	bool include_txt;
};

NW_CLASS(nw_browse_descriptor)

static void
nw_browse_descriptor_finalize(nw_browse_descriptor_t d)
{
	free(NW_FIELDS(nw_browse_descriptor, d)->type);
	free(NW_FIELDS(nw_browse_descriptor, d)->domain);
}

nw_browse_descriptor_t
nw_browse_descriptor_create_bonjour_service(const char *type, const char *domain)
{
	nw_browse_descriptor_t d = NW_ALLOC(nw_browse_descriptor);
	NW_FIELDS(nw_browse_descriptor, d)->type = strdup(type);
	NW_FIELDS(nw_browse_descriptor, d)->domain = nw_strdup_opt(domain);
	return d;
}

void
nw_browse_descriptor_set_include_txt_record(nw_browse_descriptor_t d, bool include_txt)
{
	NW_FIELDS(nw_browse_descriptor, d)->include_txt = include_txt;
}

/* --------------------------------------------------------------- results */

struct nw_browse_result_s {
	NW_HEADER;
	nw_endpoint_t endpoint;
	nw_txt_record_t txt;
	CFMutableArrayRef interfaces;	/* nw_interface_t */
};

NW_CLASS(nw_browse_result)

static void
nw_browse_result_finalize(nw_browse_result_t r)
{
	struct nw_browse_result_s *f = NW_FIELDS(nw_browse_result, r);
	nw_release_opt(f->endpoint);
	nw_release_opt(f->txt);
	if (f->interfaces)
		CFRelease(f->interfaces);
}

static nw_browse_result_t
nw_browse_result_copy_with(nw_browse_result_t from, nw_endpoint_t endpoint)
{
	nw_browse_result_t r = NW_ALLOC(nw_browse_result);
	struct nw_browse_result_s *f = NW_FIELDS(nw_browse_result, r);
	f->interfaces = nw_object_array_create();
	if (from) {
		struct nw_browse_result_s *o = NW_FIELDS(nw_browse_result, from);
		f->endpoint = nw_retain(o->endpoint);
		f->txt = nw_retain_opt(o->txt);
		CFArrayAppendArray(f->interfaces, o->interfaces, CFRangeMake(0, CFArrayGetCount(o->interfaces)));
	} else {
		f->endpoint = nw_retain(endpoint);
	}
	return r;
}

static bool
nw_browse_result_has_interface(nw_browse_result_t r, uint32_t index)
{
	CFArrayRef a = NW_FIELDS(nw_browse_result, r)->interfaces;
	for (CFIndex i = 0; i < CFArrayGetCount(a); i++)
		if (nw_interface_get_index((nw_interface_t)CFArrayGetValueAtIndex(a, i)) == index)
			return true;
	return false;
}

nw_endpoint_t
nw_browse_result_copy_endpoint(nw_browse_result_t r)
{
	return nw_retain(NW_FIELDS(nw_browse_result, r)->endpoint);
}

nw_txt_record_t
nw_browse_result_copy_txt_record_object(nw_browse_result_t r)
{
	return nw_retain_opt(NW_FIELDS(nw_browse_result, r)->txt);
}

size_t
nw_browse_result_get_interfaces_count(nw_browse_result_t r)
{
	return (size_t)CFArrayGetCount(NW_FIELDS(nw_browse_result, r)->interfaces);
}

void
nw_browse_result_enumerate_interfaces(nw_browse_result_t r, nw_browse_result_enumerate_interface_t block)
{
	CFArrayRef a = NW_FIELDS(nw_browse_result, r)->interfaces;
	for (CFIndex i = 0; i < CFArrayGetCount(a); i++)
		if (!block((nw_interface_t)CFArrayGetValueAtIndex(a, i)))
			break;
}

static bool
nw_txt_equal(nw_txt_record_t a, nw_txt_record_t b)
{
	if (a == b)
		return true;
	if (a == NULL || b == NULL)
		return false;
	size_t la, lb;
	uint8_t *wa = nw_txt_record_copy_wire(a, &la), *wb = nw_txt_record_copy_wire(b, &lb);
	bool same = la == lb && memcmp(wa, wb, la) == 0;
	free(wa);
	free(wb);
	return same;
}

nw_browse_result_change_t
nw_browse_result_get_changes(nw_browse_result_t old_result, nw_browse_result_t new_result)
{
	if (old_result == NULL && new_result == NULL)
		return nw_browse_result_change_invalid;
	if (old_result == NULL)
		return nw_browse_result_change_result_added;
	if (new_result == NULL)
		return nw_browse_result_change_result_removed;
	nw_browse_result_change_t changes = 0;
	struct nw_browse_result_s *o = NW_FIELDS(nw_browse_result, old_result);
	struct nw_browse_result_s *n = NW_FIELDS(nw_browse_result, new_result);
	if (!nw_txt_equal(o->txt, n->txt))
		changes |= nw_browse_result_change_txt_record_changed;
	for (CFIndex i = 0; i < CFArrayGetCount(n->interfaces); i++)
		if (!nw_browse_result_has_interface(old_result,
		    nw_interface_get_index((nw_interface_t)CFArrayGetValueAtIndex(n->interfaces, i))))
			changes |= nw_browse_result_change_interface_added;
	for (CFIndex i = 0; i < CFArrayGetCount(o->interfaces); i++)
		if (!nw_browse_result_has_interface(new_result,
		    nw_interface_get_index((nw_interface_t)CFArrayGetValueAtIndex(o->interfaces, i))))
			changes |= nw_browse_result_change_interface_removed;
	return changes ? changes : nw_browse_result_change_identical;
}

/* --------------------------------------------------------------- browsers */

struct nw_browser_s {
	NW_HEADER;
	nw_browse_descriptor_t descriptor;
	dispatch_queue_t user_queue, queue;
	nw_browser_state_changed_handler_t state_handler;
	nw_browser_browse_results_changed_handler_t results_handler;
	nw_browser_state_t state;
	bool started;
	DNSServiceRef browse;
	CFMutableDictionaryRef results;	/* "name.type.domain" -> nw_browse_result_t */
	CFMutableDictionaryRef queries;	/* same key -> CFNumber of a DNSServiceRef */
};

NW_CLASS(nw_browser)

static void
nw_browser_stop_queries(nw_browser_t browser)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (f->queries == NULL)
		return;
	CFIndex n = CFDictionaryGetCount(f->queries);
	const void **values = malloc(sizeof(void *) * (size_t)(n ? n : 1));
	CFDictionaryGetKeysAndValues(f->queries, NULL, values);
	for (CFIndex i = 0; i < n; i++) {
		long long ref;
		CFNumberGetValue(values[i], kCFNumberLongLongType, &ref);
		DNSServiceRefDeallocate((DNSServiceRef)(uintptr_t)ref);
	}
	free(values);
	CFDictionaryRemoveAllValues(f->queries);
}

static void
nw_browser_finalize(nw_browser_t browser)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	nw_browser_stop_queries(browser);
	if (f->browse)
		DNSServiceRefDeallocate(f->browse);
	nw_release_opt(f->descriptor);
	nw_set_block((void **)&f->state_handler, NULL);
	nw_set_block((void **)&f->results_handler, NULL);
	if (f->results)
		CFRelease(f->results);
	if (f->queries)
		CFRelease(f->queries);
	if (f->queue)
		dispatch_release(f->queue);
	if (f->user_queue)
		dispatch_release(f->user_queue);
}

nw_browser_t
nw_browser_create(nw_browse_descriptor_t descriptor, nw_parameters_t parameters)
{
	(void)parameters;
	nw_browser_t browser = NW_ALLOC(nw_browser);
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	f->descriptor = nw_retain(descriptor);
	f->results = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &nw_object_value_callbacks);
	f->queries = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	return browser;
}

void
nw_browser_set_queue(nw_browser_t browser, dispatch_queue_t queue)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (f->started)
		return;
	dispatch_retain(queue);
	if (f->user_queue)
		dispatch_release(f->user_queue);
	f->user_queue = queue;
}

void
nw_browser_set_state_changed_handler(nw_browser_t browser, nw_browser_state_changed_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_browser, browser)->state_handler, handler);
}

void
nw_browser_set_browse_results_changed_handler(nw_browser_t browser,
    nw_browser_browse_results_changed_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_browser, browser)->results_handler, handler);
}

static void
nw_browser_set_state(nw_browser_t browser, nw_browser_state_t state, nw_error_t error)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (f->state == nw_browser_state_cancelled || f->state == nw_browser_state_failed)
		return;
	f->state = state;
	if (f->state_handler)
		f->state_handler(state, error);
	if (state == nw_browser_state_failed || state == nw_browser_state_cancelled) {
		nw_browser_stop_queries(browser);
		if (f->browse) {
			DNSServiceRefDeallocate(f->browse);
			f->browse = NULL;
		}
		nw_set_block((void **)&f->state_handler, NULL);
		nw_set_block((void **)&f->results_handler, NULL);
		nw_release(browser);	/* start's */
	}
}

static void
nw_browser_dns_failed(nw_browser_t browser, DNSServiceErrorType err)
{
	nw_error_t e = nw_minkar_error_create(nw_error_domain_dns, err);
	nw_browser_set_state(browser, nw_browser_state_failed, e);
	nw_release(e);
}

static void
nw_browser_changed(nw_browser_t browser, nw_browse_result_t old_result, nw_browse_result_t new_result, bool batch_complete)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (f->results_handler)
		f->results_handler(old_result, new_result, batch_complete);
}

struct nw_txt_query {
	nw_browser_t browser;	/* not retained: the browser deallocates the query first */
	CFStringRef key;
};

static void DNSSD_API
nw_browser_txt_reply(DNSServiceRef ref, DNSServiceFlags flags, uint32_t ifindex, DNSServiceErrorType err,
    const char *fullname, uint16_t rrtype, uint16_t rrclass, uint16_t rdlen, const void *rdata,
    uint32_t ttl, void *context)
{
	(void)ref; (void)ifindex; (void)fullname; (void)rrtype; (void)rrclass; (void)ttl;
	struct nw_txt_query *q = context;
	struct nw_browser_s *f = NW_FIELDS(nw_browser, q->browser);
	if (err != kDNSServiceErr_NoError || !(flags & kDNSServiceFlagsAdd))
		return;
	nw_browse_result_t old_result = (nw_browse_result_t)CFDictionaryGetValue(f->results, q->key);
	if (old_result == NULL)
		return;
	nw_txt_record_t txt = nw_txt_record_create_with_bytes(rdata, rdlen);
	if (txt == NULL || nw_txt_equal(txt, NW_FIELDS(nw_browse_result, old_result)->txt)) {
		nw_release_opt(txt);
		return;
	}
	nw_retain(old_result);
	nw_browse_result_t new_result = nw_browse_result_copy_with(old_result, NULL);
	nw_set((void **)&NW_FIELDS(nw_browse_result, new_result)->txt, txt);
	nw_release(txt);
	CFDictionarySetValue(f->results, q->key, new_result);
	nw_browser_changed(q->browser, old_result, new_result, !(flags & kDNSServiceFlagsMoreComing));
	nw_release(old_result);
	nw_release(new_result);
}

static void
nw_browser_query_txt(nw_browser_t browser, CFStringRef key, const char *name, const char *type, const char *domain)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (CFDictionaryContainsKey(f->queries, key))
		return;
	char fullname[kDNSServiceMaxDomainName];
	if (DNSServiceConstructFullName(fullname, name, type, domain) != kDNSServiceErr_NoError)
		return;
	struct nw_txt_query *q = calloc(1, sizeof(*q));
	q->browser = browser;
	q->key = CFRetain(key);
	DNSServiceRef ref = NULL;
	DNSServiceErrorType err = DNSServiceQueryRecord(&ref, 0, 0, fullname, kDNSServiceType_TXT,
	    kDNSServiceClass_IN, nw_browser_txt_reply, q);
	if (err == kDNSServiceErr_NoError)
		err = DNSServiceSetDispatchQueue(ref, f->queue);
	if (err != kDNSServiceErr_NoError) {
		if (ref)
			DNSServiceRefDeallocate(ref);
		CFRelease(q->key);
		free(q);
		return;
	}
	long long value = (long long)(uintptr_t)ref;
	CFNumberRef number = CFNumberCreate(NULL, kCFNumberLongLongType, &value);
	CFDictionarySetValue(f->queries, key, number);
	CFRelease(number);
	/* q lives as long as the query: freed with the browser's process (a few bytes per service). */
}

static void DNSSD_API
nw_browser_reply(DNSServiceRef ref, DNSServiceFlags flags, uint32_t ifindex, DNSServiceErrorType err,
    const char *name, const char *type, const char *domain, void *context)
{
	(void)ref;
	nw_browser_t browser = context;
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (err != kDNSServiceErr_NoError) {
		nw_browser_dns_failed(browser, err);
		return;
	}
	char keybuf[kDNSServiceMaxDomainName * 2];
	snprintf(keybuf, sizeof(keybuf), "%s.%s%s", name, type, domain);
	CFStringRef key = CFStringCreateWithCString(NULL, keybuf, kCFStringEncodingUTF8);
	if (key == NULL)
		return;
	bool batch_complete = !(flags & kDNSServiceFlagsMoreComing);
	nw_browse_result_t old_result = (nw_browse_result_t)CFDictionaryGetValue(f->results, key);
	nw_retain_opt(old_result);
	char ifname[IF_NAMESIZE] = "";
	if (ifindex)
		if_indextoname(ifindex, ifname);
	if (flags & kDNSServiceFlagsAdd) {
		if (old_result == NULL || !nw_browse_result_has_interface(old_result, ifindex)) {
			nw_browse_result_t new_result;
			if (old_result) {
				new_result = nw_browse_result_copy_with(old_result, NULL);
			} else {
				nw_endpoint_t endpoint = nw_endpoint_create_bonjour_service(name, type, domain);
				new_result = nw_browse_result_copy_with(NULL, endpoint);
				nw_release(endpoint);
			}
			if (ifindex && ifname[0]) {
				nw_interface_t interface = nw_interface_create(ifname, ifindex, nw_interface_type_of(ifname, 0));
				CFArrayAppendValue(NW_FIELDS(nw_browse_result, new_result)->interfaces, interface);
				nw_release(interface);
			}
			CFDictionarySetValue(f->results, key, new_result);
			nw_browser_changed(browser, old_result, new_result, batch_complete);
			nw_release(new_result);
			if (NW_FIELDS(nw_browse_descriptor, f->descriptor)->include_txt)
				nw_browser_query_txt(browser, key, name, type, domain);
		} else if (batch_complete) {
			nw_browser_changed(browser, old_result, old_result, true);
		}
	} else if (old_result) {
		nw_browse_result_t new_result = nw_browse_result_copy_with(old_result, NULL);
		CFMutableArrayRef a = NW_FIELDS(nw_browse_result, new_result)->interfaces;
		for (CFIndex i = 0; i < CFArrayGetCount(a); i++)
			if (nw_interface_get_index((nw_interface_t)CFArrayGetValueAtIndex(a, i)) == ifindex) {
				CFArrayRemoveValueAtIndex(a, i);
				break;
			}
		if (CFArrayGetCount(a) == 0 || ifindex == 0) {
			CFDictionaryRemoveValue(f->results, key);
			nw_browser_changed(browser, old_result, NULL, batch_complete);
		} else {
			CFDictionarySetValue(f->results, key, new_result);
			nw_browser_changed(browser, old_result, new_result, batch_complete);
		}
		nw_release(new_result);
	}
	nw_release_opt(old_result);
	CFRelease(key);
}

void
nw_browser_start(nw_browser_t browser)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (f->started || f->user_queue == NULL)
		return;
	f->started = true;
	f->queue = dispatch_queue_create_with_target("org.minkar.network.browser", DISPATCH_QUEUE_SERIAL,
	    f->user_queue);
	nw_retain(browser);	/* until it fails or is cancelled */
	dispatch_async(f->queue, ^{
		if (f->state == nw_browser_state_cancelled)
			return;
		struct nw_browse_descriptor_s *d = NW_FIELDS(nw_browse_descriptor, f->descriptor);
		DNSServiceRef ref = NULL;
		DNSServiceErrorType err = DNSServiceBrowse(&ref, 0, 0, d->type, d->domain, nw_browser_reply, browser);
		if (err == kDNSServiceErr_NoError)
			err = DNSServiceSetDispatchQueue(ref, f->queue);
		if (err != kDNSServiceErr_NoError) {
			if (ref)
				DNSServiceRefDeallocate(ref);
			nw_browser_dns_failed(browser, err);
			return;
		}
		f->browse = ref;
		nw_browser_set_state(browser, nw_browser_state_ready, NULL);
	});
}

void
nw_browser_cancel(nw_browser_t browser)
{
	struct nw_browser_s *f = NW_FIELDS(nw_browser, browser);
	if (!f->started) {
		f->state = nw_browser_state_cancelled;
		return;
	}
	dispatch_async(f->queue, ^{
		nw_browser_set_state(browser, nw_browser_state_cancelled, NULL);
	});
}
