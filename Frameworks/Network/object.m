/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Network's objects: retain and release, errors, interfaces, endpoints,
 * TXT records, and the helpers the other sources share.
 */

#include "internal.h"
#include <arpa/inet.h>
#include <net/if.h>
#include <netinet/in.h>
#include <sys/un.h>

/* ------------------------------------------------------ retain, release */

#undef nw_retain
#undef nw_release

void *
nw_retain(void *obj)
{
	return (void *)[(id)obj retain];
}

void
nw_release(void *obj)
{
	[(id)obj release];
}

/* The class nw_object_t names; no object is one of it alone. */
@interface OS_OBJECT_CLASS(nw_object) : OS_object <OS_OBJECT_CLASS(nw_object)>
@end
@implementation OS_OBJECT_CLASS(nw_object)
@end

/* Arrays and dictionaries of Objective-C objects: retained with -retain. */
static const void *
nw_cf_retain(CFAllocatorRef allocator, const void *value)
{
	(void)allocator;
	return (const void *)[(id)value retain];
}

static void
nw_cf_release(CFAllocatorRef allocator, const void *value)
{
	(void)allocator;
	[(id)value release];
}

const CFArrayCallBacks nw_object_array_callbacks = {
	0, nw_cf_retain, nw_cf_release, NULL, NULL
};
const CFDictionaryValueCallBacks nw_object_value_callbacks = {
	0, nw_cf_retain, nw_cf_release, NULL, NULL
};

CFMutableArrayRef
nw_object_array_create(void)
{
	return CFArrayCreateMutable(NULL, 0, &nw_object_array_callbacks);
}

/* -------------------------------------------------------------- errors */

NW_CLASS(nw_error)

static void
nw_error_finalize(nw_error_t error)
{
	(void)error;
}

nw_error_t
nw_minkar_error_create(nw_error_domain_t domain, int code)
{
	nw_error_t error = NW_ALLOC(nw_error);
	NW_FIELDS(nw_error, error)->domain = domain;
	NW_FIELDS(nw_error, error)->code = code;
	return error;
}

nw_error_t
nw_error_create_posix(int code)
{
	return nw_minkar_error_create(nw_error_domain_posix, code);
}

nw_error_domain_t
nw_error_get_error_domain(nw_error_t error)
{
	return NW_FIELDS(nw_error, error)->domain;
}

int
nw_error_get_error_code(nw_error_t error)
{
	return NW_FIELDS(nw_error, error)->code;
}

/* ---------------------------------------------------------- interfaces */

NW_CLASS(nw_interface)

static void
nw_interface_finalize(nw_interface_t interface)
{
	(void)interface;
}

nw_interface_t
nw_interface_create(const char *name, uint32_t index, nw_interface_type_t type)
{
	nw_interface_t interface = NW_ALLOC(nw_interface);
	struct nw_interface_s *f = NW_FIELDS(nw_interface, interface);
	strlcpy(f->name, name, sizeof(f->name));
	f->index = index;
	f->type = type;
	return interface;
}

nw_interface_t
nw_minkar_interface_create_with_name(const char *name)
{
	unsigned int index = if_nametoindex(name);
	if (index == 0)
		return NULL;
	return nw_interface_create(name, index, nw_interface_type_of(name, 0));
}

nw_interface_type_t
nw_interface_get_type(nw_interface_t interface)
{
	return NW_FIELDS(nw_interface, interface)->type;
}

const char *
nw_interface_get_name(nw_interface_t interface)
{
	return NW_FIELDS(nw_interface, interface)->name;
}

uint32_t
nw_interface_get_index(nw_interface_t interface)
{
	return NW_FIELDS(nw_interface, interface)->index;
}

/* ----------------------------------------------------------- endpoints */

NW_CLASS(nw_endpoint)

static void
nw_endpoint_finalize(nw_endpoint_t endpoint)
{
	struct nw_endpoint_s *f = NW_FIELDS(nw_endpoint, endpoint);
	free(f->hostname);
	free(f->port);
	free(f->service_name);
	free(f->service_type);
	free(f->service_domain);
	free(f->url);
	free(f->interface_name);
}

static nw_endpoint_t
nw_endpoint_alloc(nw_endpoint_type_t type)
{
	nw_endpoint_t endpoint = NW_ALLOC(nw_endpoint);
	NW_FIELDS(nw_endpoint, endpoint)->type = type;
	return endpoint;
}

/*
 * A host endpoint whose name is an address in text is an address endpoint
 * (as the documentation of nw_endpoint_create_host says of numeric hosts).
 */
nw_endpoint_t
nw_endpoint_create_host(const char *hostname, const char *port)
{
	struct sockaddr_storage ss;
	memset(&ss, 0, sizeof(ss));
	unsigned long portnum = strtoul(port, NULL, 10);
	struct sockaddr_in *sin = (struct sockaddr_in *)&ss;
	struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)&ss;
	char host[256];
	strlcpy(host, hostname, sizeof(host));
	char *scope = strchr(host, '%');
	if (scope)
		*scope++ = '\0';
	if (inet_pton(AF_INET, host, &sin->sin_addr) == 1 && scope == NULL) {
		sin->sin_len = sizeof(*sin);
		sin->sin_family = AF_INET;
		sin->sin_port = htons((uint16_t)portnum);
		return nw_endpoint_create_address((struct sockaddr *)sin);
	}
	if (inet_pton(AF_INET6, host, &sin6->sin6_addr) == 1) {
		sin6->sin6_len = sizeof(*sin6);
		sin6->sin6_family = AF_INET6;
		sin6->sin6_port = htons((uint16_t)portnum);
		if (scope)
			sin6->sin6_scope_id = if_nametoindex(scope);
		return nw_endpoint_create_address((struct sockaddr *)sin6);
	}
	nw_endpoint_t endpoint = nw_endpoint_alloc(nw_endpoint_type_host);
	NW_FIELDS(nw_endpoint, endpoint)->hostname = strdup(hostname);
	NW_FIELDS(nw_endpoint, endpoint)->port = strdup(port);
	return endpoint;
}

nw_endpoint_t
nw_endpoint_create_address(const struct sockaddr *address)
{
	size_t len;
	switch (address->sa_family) {
	case AF_INET: len = sizeof(struct sockaddr_in); break;
	case AF_INET6: len = sizeof(struct sockaddr_in6); break;
	case AF_UNIX: len = sizeof(struct sockaddr_un); break;
	default: return NULL;
	}
	nw_endpoint_t endpoint = nw_endpoint_alloc(nw_endpoint_type_address);
	struct nw_endpoint_s *f = NW_FIELDS(nw_endpoint, endpoint);
	memcpy(&f->address, address, len);
	f->address.ss_len = (uint8_t)len;
	return endpoint;
}

nw_endpoint_t
nw_endpoint_from_sockaddr(const struct sockaddr *sa)
{
	return sa->sa_family ? nw_endpoint_create_address(sa) : NULL;
}

nw_endpoint_t
nw_endpoint_create_bonjour_service(const char *name, const char *type, const char *domain)
{
	nw_endpoint_t endpoint = nw_endpoint_alloc(nw_endpoint_type_bonjour_service);
	struct nw_endpoint_s *f = NW_FIELDS(nw_endpoint, endpoint);
	f->service_name = strdup(name);
	f->service_type = strdup(type);
	f->service_domain = strdup(domain && *domain ? domain : "local.");
	return endpoint;
}

/* A URL endpoint: its host and port are the URL's (the port by its scheme if it has none). */
nw_endpoint_t
nw_endpoint_create_url(const char *url)
{
	const char *p = strstr(url, "://");
	if (p == NULL)
		return NULL;
	char scheme[16];
	size_t slen = (size_t)(p - url);
	if (slen == 0 || slen >= sizeof(scheme))
		return NULL;
	memcpy(scheme, url, slen);
	scheme[slen] = '\0';
	p += 3;
	const char *end = p + strcspn(p, "/?#");
	const char *at = memchr(p, '@', (size_t)(end - p));
	if (at)
		p = at + 1;
	char host[256] = "", port[8] = "";
	const char *colon = NULL;
	if (*p == '[') {
		const char *close = memchr(p, ']', (size_t)(end - p));
		if (close == NULL || (size_t)(close - p - 1) >= sizeof(host))
			return NULL;
		memcpy(host, p + 1, (size_t)(close - p - 1));
		host[close - p - 1] = '\0';
		if (close + 1 < end && close[1] == ':')
			colon = close + 1;
	} else {
		colon = memchr(p, ':', (size_t)(end - p));
		const char *hend = colon ? colon : end;
		if ((size_t)(hend - p) >= sizeof(host))
			return NULL;
		memcpy(host, p, (size_t)(hend - p));
		host[hend - p] = '\0';
	}
	if (colon && (size_t)(end - colon - 1) < sizeof(port)) {
		memcpy(port, colon + 1, (size_t)(end - colon - 1));
		port[end - colon - 1] = '\0';
	}
	if (port[0] == '\0') {
		if (strcasecmp(scheme, "https") == 0 || strcasecmp(scheme, "wss") == 0)
			strlcpy(port, "443", sizeof(port));
		else if (strcasecmp(scheme, "http") == 0 || strcasecmp(scheme, "ws") == 0)
			strlcpy(port, "80", sizeof(port));
		else
			strlcpy(port, "0", sizeof(port));
	}
	nw_endpoint_t endpoint = nw_endpoint_alloc(nw_endpoint_type_url);
	struct nw_endpoint_s *f = NW_FIELDS(nw_endpoint, endpoint);
	f->url = strdup(url);
	f->hostname = strdup(host);
	f->port = strdup(port);
	return endpoint;
}

nw_endpoint_type_t
nw_endpoint_get_type(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->type;
}

const char *
nw_endpoint_get_hostname(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->hostname;
}

uint16_t
nw_endpoint_get_port(nw_endpoint_t endpoint)
{
	struct nw_endpoint_s *f = NW_FIELDS(nw_endpoint, endpoint);
	if (f->type == nw_endpoint_type_address) {
		if (f->address.ss_family == AF_INET)
			return ntohs(((struct sockaddr_in *)&f->address)->sin_port);
		if (f->address.ss_family == AF_INET6)
			return ntohs(((struct sockaddr_in6 *)&f->address)->sin6_port);
		return 0;
	}
	return f->port ? (uint16_t)strtoul(f->port, NULL, 10) : 0;
}

char *
nw_endpoint_copy_port_string(nw_endpoint_t endpoint)
{
	char buf[8];
	snprintf(buf, sizeof(buf), "%u", nw_endpoint_get_port(endpoint));
	return strdup(buf);
}

const struct sockaddr *
nw_endpoint_get_address(nw_endpoint_t endpoint)
{
	struct nw_endpoint_s *f = NW_FIELDS(nw_endpoint, endpoint);
	return f->type == nw_endpoint_type_address ? (const struct sockaddr *)&f->address : NULL;
}

char *
nw_sockaddr_copy_string(const struct sockaddr *sa, bool with_port)
{
	char buf[INET6_ADDRSTRLEN + IF_NAMESIZE + 16], ifname[IF_NAMESIZE];
	switch (sa->sa_family) {
	case AF_INET: {
		const struct sockaddr_in *sin = (const void *)sa;
		inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf));
		if (with_port)
			snprintf(buf + strlen(buf), sizeof(buf) - strlen(buf), ":%u", ntohs(sin->sin_port));
		break;
	}
	case AF_INET6: {
		const struct sockaddr_in6 *sin6 = (const void *)sa;
		char addr[INET6_ADDRSTRLEN];
		inet_ntop(AF_INET6, &sin6->sin6_addr, addr, sizeof(addr));
		if (sin6->sin6_scope_id && if_indextoname(sin6->sin6_scope_id, ifname))
			snprintf(addr + strlen(addr), sizeof(addr) - strlen(addr), "%%%s", ifname);
		if (with_port)
			snprintf(buf, sizeof(buf), "[%s]:%u", addr, ntohs(sin6->sin6_port));
		else
			strlcpy(buf, addr, sizeof(buf));
		break;
	}
	case AF_UNIX:
		strlcpy(buf, ((const struct sockaddr_un *)(const void *)sa)->sun_path, sizeof(buf));
		break;
	default:
		return NULL;
	}
	return strdup(buf);
}

char *
nw_endpoint_copy_address_string(nw_endpoint_t endpoint)
{
	const struct sockaddr *sa = nw_endpoint_get_address(endpoint);
	return sa ? nw_sockaddr_copy_string(sa, false) : NULL;
}

const char *
nw_endpoint_get_bonjour_service_name(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->service_name;
}

const char *
nw_endpoint_get_bonjour_service_type(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->service_type;
}

const char *
nw_endpoint_get_bonjour_service_domain(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->service_domain;
}

const char *
nw_endpoint_get_url(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->url;
}

void
nw_minkar_endpoint_set_interface_name(nw_endpoint_t endpoint, const char *name)
{
	nw_set_string(&NW_FIELDS(nw_endpoint, endpoint)->interface_name, name);
}

const char *
nw_minkar_endpoint_get_interface_name(nw_endpoint_t endpoint)
{
	return NW_FIELDS(nw_endpoint, endpoint)->interface_name;
}

/* --------------------------------------------------------- TXT records */

NW_CLASS(nw_txt_record)

static void
nw_txt_record_finalize(nw_txt_record_t txt)
{
	struct nw_txt_record_s *f = NW_FIELDS(nw_txt_record, txt);
	if (f->keys)
		CFRelease(f->keys);
	if (f->values)
		CFRelease(f->values);
}

nw_txt_record_t
nw_txt_record_create_dictionary(void)
{
	nw_txt_record_t txt = NW_ALLOC(nw_txt_record);
	struct nw_txt_record_s *f = NW_FIELDS(nw_txt_record, txt);
	f->keys = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	f->values = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
	    &kCFTypeDictionaryValueCallBacks);
	return txt;
}

/* The wire format: length-prefixed "key=value" strings (RFC 6763, section 6). */
nw_txt_record_t
nw_txt_record_create_with_bytes(const uint8_t *bytes, size_t len)
{
	nw_txt_record_t txt = nw_txt_record_create_dictionary();
	size_t i = 0;
	while (i < len) {
		size_t n = bytes[i++];
		if (n > len - i) {
			nw_release(txt);
			return NULL;
		}
		const uint8_t *entry = bytes + i;
		const uint8_t *eq = memchr(entry, '=', n);
		size_t klen = eq ? (size_t)(eq - entry) : n;
		if (klen > 0) {
			char key[256];
			memcpy(key, entry, klen);
			key[klen] = '\0';
			if (eq)
				nw_txt_record_set_key(txt, key, eq + 1, n - klen - 1);
			else
				nw_txt_record_set_key(txt, key, NULL, 0);
		}
		i += n;
	}
	return txt;
}

bool
nw_txt_record_set_key(nw_txt_record_t txt, const char *key, const uint8_t *value, size_t value_len)
{
	struct nw_txt_record_s *f = NW_FIELDS(nw_txt_record, txt);
	if (*key == '\0' || strchr(key, '=') || strlen(key) + value_len + 1 > 255)
		return false;
	CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
	if (k == NULL)
		return false;
	CFTypeRef v = value ? (CFTypeRef)CFDataCreate(NULL, value, (CFIndex)value_len) : CFRetain(kCFNull);
	if (!CFDictionaryContainsKey(f->values, k))
		CFArrayAppendValue(f->keys, k);
	CFDictionarySetValue(f->values, k, v);
	CFRelease(v);
	CFRelease(k);
	return true;
}

bool
nw_txt_record_apply(nw_txt_record_t txt, nw_txt_record_applier_t applier)
{
	struct nw_txt_record_s *f = NW_FIELDS(nw_txt_record, txt);
	for (CFIndex i = 0; i < CFArrayGetCount(f->keys); i++) {
		CFStringRef k = CFArrayGetValueAtIndex(f->keys, i);
		CFTypeRef v = CFDictionaryGetValue(f->values, k);
		char key[256];
		CFStringGetCString(k, key, sizeof(key), kCFStringEncodingUTF8);
		bool more;
		if (v == kCFNull)
			more = applier(key, NULL, 0);
		else
			more = applier(key, CFDataGetBytePtr(v), (size_t)CFDataGetLength(v));
		if (!more)
			return false;
	}
	return true;
}

uint8_t *
nw_txt_record_copy_wire(nw_txt_record_t txt, size_t *length)
{
	__block size_t total = 0;
	nw_txt_record_apply(txt, ^bool(const char *key, const uint8_t *value, size_t vlen) {
		total += 1 + strlen(key) + (value ? 1 + vlen : 0);
		return true;
	});
	uint8_t *wire = malloc(total ? total : 1);
	__block size_t at = 0;
	nw_txt_record_apply(txt, ^bool(const char *key, const uint8_t *value, size_t vlen) {
		size_t klen = strlen(key);
		wire[at++] = (uint8_t)(klen + (value ? 1 + vlen : 0));
		memcpy(wire + at, key, klen);
		at += klen;
		if (value) {
			wire[at++] = '=';
			memcpy(wire + at, value, vlen);
			at += vlen;
		}
		return true;
	});
	*length = total;
	return wire;
}

bool
nw_txt_record_access_bytes(nw_txt_record_t txt, nw_txt_record_access_bytes_t access)
{
	size_t len;
	uint8_t *wire = nw_txt_record_copy_wire(txt, &len);
	bool result = access(wire, len);
	free(wire);
	return result;
}

/* ------------------------------------------------------ dispatch data */

dispatch_data_t
nw_data_create(const void *bytes, size_t length)
{
	if (length == 0)
		return dispatch_data_empty;
	return dispatch_data_create(bytes, length, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
}

/* Both kept; the result is retained (+1). */
dispatch_data_t
nw_data_concat(dispatch_data_t a, dispatch_data_t b)
{
	if (a == NULL)
		return b ? (dispatch_data_t)nw_retain(b) : NULL;
	if (b == NULL)
		return (dispatch_data_t)nw_retain(a);
	return dispatch_data_create_concat(a, b);
}
