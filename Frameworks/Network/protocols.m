/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Protocol definitions, options and metadata; parameters and their
 * protocol stack; content contexts; proxy configurations.
 */

#include "internal.h"
#include <pthread.h>

/* --------------------------------------------------------- definitions */

NW_CLASS(nw_protocol_definition)

static void
nw_protocol_definition_finalize(nw_protocol_definition_t definition)
{
	struct nw_protocol_definition_s *f = NW_FIELDS(nw_protocol_definition, definition);
	free(f->identifier);
	nw_set_block((void **)&f->start_handler, NULL);
}

static nw_protocol_definition_t
nw_definition_create(nw_proto_kind_t kind, const char *identifier)
{
	nw_protocol_definition_t definition = NW_ALLOC(nw_protocol_definition);
	NW_FIELDS(nw_protocol_definition, definition)->kind = kind;
	NW_FIELDS(nw_protocol_definition, definition)->identifier = strdup(identifier);
	return definition;
}

/* The built-in protocols' definitions, one each (not retained: they live forever). */
nw_protocol_definition_t
nw_definition_shared(nw_proto_kind_t kind)
{
	static nw_protocol_definition_t shared[NW_PROTO_FRAMER];
	static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
	static const char *names[] = { "", "tcp", "udp", "ip", "tls", "websocket" };
	pthread_mutex_lock(&lock);
	if (shared[kind] == NULL)
		shared[kind] = nw_definition_create(kind, names[kind]);
	pthread_mutex_unlock(&lock);
	return shared[kind];
}

nw_protocol_definition_t nw_protocol_copy_tcp_definition(void) { return nw_retain(nw_definition_shared(NW_PROTO_TCP)); }
nw_protocol_definition_t nw_protocol_copy_udp_definition(void) { return nw_retain(nw_definition_shared(NW_PROTO_UDP)); }
nw_protocol_definition_t nw_protocol_copy_ip_definition(void) { return nw_retain(nw_definition_shared(NW_PROTO_IP)); }
nw_protocol_definition_t nw_protocol_copy_tls_definition(void) { return nw_retain(nw_definition_shared(NW_PROTO_TLS)); }
nw_protocol_definition_t nw_protocol_copy_ws_definition(void) { return nw_retain(nw_definition_shared(NW_PROTO_WS)); }

bool
nw_protocol_definition_is_equal(nw_protocol_definition_t a, nw_protocol_definition_t b)
{
	return a == b;
}

nw_protocol_definition_t
nw_framer_create_definition(const char *identifier, uint32_t flags, nw_framer_start_handler_t start_handler)
{
	(void)flags;
	nw_protocol_definition_t definition = nw_definition_create(NW_PROTO_FRAMER, identifier);
	nw_set_block((void **)&NW_FIELDS(nw_protocol_definition, definition)->start_handler, start_handler);
	return definition;
}

/* ------------------------------------------------------------- options */

NW_CLASS(nw_protocol_options)

static void
nw_protocol_options_finalize(nw_protocol_options_t options)
{
	struct nw_protocol_options_s *f = NW_FIELDS(nw_protocol_options, options);
	nw_release_opt(f->definition);
	free(f->server_name);
	if (f->subprotocols)
		CFRelease(f->subprotocols);
	nw_sec_object_drop(f->sec_options);
}

nw_protocol_options_t
nw_options_create(nw_protocol_definition_t definition)
{
	nw_protocol_options_t options = NW_ALLOC(nw_protocol_options);
	struct nw_protocol_options_s *f = NW_FIELDS(nw_protocol_options, options);
	f->definition = nw_retain(definition);
	f->ws_version = nw_ws_version_13;
	return options;
}

nw_protocol_options_t
nw_options_copy(nw_protocol_options_t options)
{
	struct nw_protocol_options_s *f = NW_FIELDS(nw_protocol_options, options);
	nw_protocol_options_t copy = nw_options_create(f->definition);
	struct nw_protocol_options_s *c = NW_FIELDS(nw_protocol_options, copy);
	c->no_delay = f->no_delay;
	c->keepalive = f->keepalive;
	c->connection_timeout = f->connection_timeout;
	c->server_name = nw_strdup_opt(f->server_name);
	c->ws_version = f->ws_version;
	c->auto_reply_ping = f->auto_reply_ping;
	c->maximum_message_size = f->maximum_message_size;
	if (f->subprotocols)
		c->subprotocols = CFArrayCreateMutableCopy(NULL, 0, f->subprotocols);
	if (f->sec_options) {
		sec_protocol_options_t to = nw_tls_copy_sec_protocol_options(copy);
		_sec_protocol_options_copy_settings((sec_protocol_options_t)f->sec_options, to);
		nw_release(to);
	}
	return copy;
}

nw_proto_kind_t
nw_options_kind(nw_protocol_options_t options)
{
	return NW_FIELDS(nw_protocol_definition, NW_FIELDS(nw_protocol_options, options)->definition)->kind;
}

nw_protocol_definition_t
nw_protocol_options_copy_definition(nw_protocol_options_t options)
{
	return nw_retain(NW_FIELDS(nw_protocol_options, options)->definition);
}

nw_protocol_options_t nw_tcp_create_options(void) { return nw_options_create(nw_definition_shared(NW_PROTO_TCP)); }
nw_protocol_options_t nw_udp_create_options(void) { return nw_options_create(nw_definition_shared(NW_PROTO_UDP)); }
nw_protocol_options_t nw_tls_create_options(void) { return nw_options_create(nw_definition_shared(NW_PROTO_TLS)); }

void
nw_tcp_options_set_no_delay(nw_protocol_options_t options, bool no_delay)
{
	NW_FIELDS(nw_protocol_options, options)->no_delay = no_delay;
}

void
nw_tcp_options_set_enable_keepalive(nw_protocol_options_t options, bool keepalive)
{
	NW_FIELDS(nw_protocol_options, options)->keepalive = keepalive;
}

void
nw_tcp_options_set_connection_timeout(nw_protocol_options_t options, uint32_t timeout)
{
	NW_FIELDS(nw_protocol_options, options)->connection_timeout = timeout;
}

void
nw_minkar_tls_options_set_server_name(nw_protocol_options_t options, const char *name)
{
	nw_set_string(&NW_FIELDS(nw_protocol_options, options)->server_name, name);
}

nw_protocol_options_t
nw_ws_create_options(nw_ws_version_t version)
{
	nw_protocol_options_t options = nw_options_create(nw_definition_shared(NW_PROTO_WS));
	NW_FIELDS(nw_protocol_options, options)->ws_version = version;
	return options;
}

void
nw_ws_options_set_auto_reply_ping(nw_protocol_options_t options, bool auto_reply_ping)
{
	NW_FIELDS(nw_protocol_options, options)->auto_reply_ping = auto_reply_ping;
}

void
nw_ws_options_set_maximum_message_size(nw_protocol_options_t options, size_t size)
{
	NW_FIELDS(nw_protocol_options, options)->maximum_message_size = size;
}

void
nw_ws_options_add_subprotocol(nw_protocol_options_t options, const char *subprotocol)
{
	struct nw_protocol_options_s *f = NW_FIELDS(nw_protocol_options, options);
	if (f->subprotocols == NULL)
		f->subprotocols = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	CFStringRef s = CFStringCreateWithCString(NULL, subprotocol, kCFStringEncodingUTF8);
	if (s) {
		CFArrayAppendValue(f->subprotocols, s);
		CFRelease(s);
	}
}

nw_protocol_options_t
nw_framer_create_options(nw_protocol_definition_t definition)
{
	return nw_options_create(definition);
}

/* ------------------------------------------------------------ metadata */

NW_CLASS(nw_protocol_metadata)

static void
nw_protocol_metadata_finalize(nw_protocol_metadata_t metadata)
{
	struct nw_protocol_metadata_s *f = NW_FIELDS(nw_protocol_metadata, metadata);
	nw_release_opt(f->definition);
	if (f->values)
		CFRelease(f->values);
	nw_sec_object_drop(f->sec_metadata);
}

nw_protocol_metadata_t
nw_metadata_create(nw_protocol_definition_t definition)
{
	nw_protocol_metadata_t metadata = NW_ALLOC(nw_protocol_metadata);
	NW_FIELDS(nw_protocol_metadata, metadata)->definition = nw_retain(definition);
	NW_FIELDS(nw_protocol_metadata, metadata)->opcode = nw_ws_opcode_invalid;
	return metadata;
}

static nw_proto_kind_t
nw_metadata_kind(nw_protocol_metadata_t metadata)
{
	return NW_FIELDS(nw_protocol_definition, NW_FIELDS(nw_protocol_metadata, metadata)->definition)->kind;
}

nw_protocol_definition_t
nw_protocol_metadata_copy_definition(nw_protocol_metadata_t metadata)
{
	return nw_retain(NW_FIELDS(nw_protocol_metadata, metadata)->definition);
}

bool nw_protocol_metadata_is_tls(nw_protocol_metadata_t m) { return nw_metadata_kind(m) == NW_PROTO_TLS; }
bool nw_protocol_metadata_is_ws(nw_protocol_metadata_t m) { return nw_metadata_kind(m) == NW_PROTO_WS; }
bool nw_protocol_metadata_is_framer_message(nw_protocol_metadata_t m) { return nw_metadata_kind(m) == NW_PROTO_FRAMER; }

nw_protocol_metadata_t
nw_ws_create_metadata(nw_ws_opcode_t opcode)
{
	nw_protocol_metadata_t metadata = nw_metadata_create(nw_definition_shared(NW_PROTO_WS));
	NW_FIELDS(nw_protocol_metadata, metadata)->opcode = opcode;
	return metadata;
}

nw_ws_opcode_t
nw_ws_metadata_get_opcode(nw_protocol_metadata_t metadata)
{
	return NW_FIELDS(nw_protocol_metadata, metadata)->opcode;
}

void
nw_ws_metadata_set_close_code(nw_protocol_metadata_t metadata, uint16_t code)
{
	NW_FIELDS(nw_protocol_metadata, metadata)->close_code = code;
}

uint16_t
nw_ws_metadata_get_close_code(nw_protocol_metadata_t metadata)
{
	return NW_FIELDS(nw_protocol_metadata, metadata)->close_code;
}

nw_framer_message_t
nw_framer_protocol_create_message(nw_protocol_definition_t definition)
{
	nw_protocol_metadata_t message = nw_metadata_create(definition);
	NW_FIELDS(nw_protocol_metadata, message)->values = CFDictionaryCreateMutable(NULL, 0,
	    &kCFTypeDictionaryKeyCallBacks, &nw_object_value_callbacks);
	return message;
}

void
nw_minkar_framer_message_set_object(nw_framer_message_t message, const char *key, void *object)
{
	struct nw_protocol_metadata_s *f = NW_FIELDS(nw_protocol_metadata, message);
	if (f->values == NULL)
		f->values = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
		    &nw_object_value_callbacks);
	CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
	if (object)
		CFDictionarySetValue(f->values, k, object);
	else
		CFDictionaryRemoveValue(f->values, k);
	CFRelease(k);
}

void *
nw_minkar_framer_message_get_object(nw_framer_message_t message, const char *key)
{
	struct nw_protocol_metadata_s *f = NW_FIELDS(nw_protocol_metadata, message);
	if (f->values == NULL)
		return NULL;
	CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
	void *object = (void *)CFDictionaryGetValue(f->values, k);
	CFRelease(k);
	return object;
}

/* ------------------------------------------------- the Security objects */

/*
 * sec_protocol_options_t and sec_protocol_metadata_t are Security's
 * types, and the objects that stand for a TLS layer's options and metadata
 * are Network's own, conforming to Security's protocols. Each options or
 * metadata object has one, kept in its sec_options or sec_metadata, so
 * what a program sets through Security (SecProtocol.m, which keeps it on
 * the object) is there for the TLS layer. The object does not retain what
 * it stands for, which would be a cycle; owner is cleared when that goes.
 */
struct nw_sec_object_s {
	NW_HEADER;
	void *owner;
};

static pthread_mutex_t nw_sec_lock = PTHREAD_MUTEX_INITIALIZER;

@interface OS_nw_minkar_sec_protocol_options : OS_object <OS_sec_protocol_options>
@end
@implementation OS_nw_minkar_sec_protocol_options
@end

@interface OS_nw_minkar_sec_protocol_metadata : OS_object <OS_sec_protocol_metadata>
@end
@implementation OS_nw_minkar_sec_protocol_metadata
@end

void
nw_sec_object_drop(id object)
{
	if (object == nil)
		return;
	pthread_mutex_lock(&nw_sec_lock);
	((struct nw_sec_object_s *)(void *)object)->owner = NULL;
	pthread_mutex_unlock(&nw_sec_lock);
	[object release];
}

static id
nw_sec_object_of(void *owner, id *slot, Class cls)
{
	pthread_mutex_lock(&nw_sec_lock);
	if (*slot == nil) {
		struct nw_sec_object_s *o = _os_object_alloc((const void *)cls, sizeof(struct nw_sec_object_s));
		o->owner = owner;
		*slot = (id)o;
	}
	id object = [*slot retain];
	pthread_mutex_unlock(&nw_sec_lock);
	return object;
}

sec_protocol_options_t
nw_tls_copy_sec_protocol_options(nw_protocol_options_t options)
{
	if (options == NULL)
		return NULL;
	return (sec_protocol_options_t)nw_sec_object_of(options, &NW_FIELDS(nw_protocol_options, options)->sec_options,
	    [OS_nw_minkar_sec_protocol_options class]);
}

sec_protocol_metadata_t
nw_tls_copy_sec_protocol_metadata(nw_protocol_metadata_t metadata)
{
	if (metadata == NULL)
		return NULL;
	return (sec_protocol_metadata_t)nw_sec_object_of(metadata, &NW_FIELDS(nw_protocol_metadata, metadata)->sec_metadata,
	    [OS_nw_minkar_sec_protocol_metadata class]);
}

/* ------------------------------------------------ the protocol stack */

NW_CLASS(nw_protocol_stack)

static void
nw_protocol_stack_finalize(nw_protocol_stack_t stack)
{
	struct nw_protocol_stack_s *f = NW_FIELDS(nw_protocol_stack, stack);
	if (f->application)
		CFRelease(f->application);
	nw_release_opt(f->transport);
}

static nw_protocol_stack_t
nw_protocol_stack_create(void)
{
	nw_protocol_stack_t stack = NW_ALLOC(nw_protocol_stack);
	NW_FIELDS(nw_protocol_stack, stack)->application = nw_object_array_create();
	return stack;
}

size_t
nw_minkar_protocol_stack_application_count(nw_protocol_stack_t stack)
{
	return (size_t)CFArrayGetCount(NW_FIELDS(nw_protocol_stack, stack)->application);
}

nw_protocol_options_t
nw_minkar_protocol_stack_copy_application(nw_protocol_stack_t stack, size_t index)
{
	return nw_retain((void *)CFArrayGetValueAtIndex(NW_FIELDS(nw_protocol_stack, stack)->application,
	    (CFIndex)index));
}

void
nw_minkar_protocol_stack_set_applications(nw_protocol_stack_t stack, const nw_protocol_options_t *protocols,
    size_t count)
{
	CFMutableArrayRef a = NW_FIELDS(nw_protocol_stack, stack)->application;
	CFArrayRemoveAllValues(a);
	for (size_t i = 0; i < count; i++)
		CFArrayAppendValue(a, (const void *)protocols[i]);
}

nw_protocol_options_t
nw_protocol_stack_copy_transport_protocol(nw_protocol_stack_t stack)
{
	return nw_retain_opt(NW_FIELDS(nw_protocol_stack, stack)->transport);
}

void
nw_protocol_stack_set_transport_protocol(nw_protocol_stack_t stack, nw_protocol_options_t protocol)
{
	nw_set((void **)&NW_FIELDS(nw_protocol_stack, stack)->transport, protocol);
}

/* --------------------------------------------------------- parameters */

NW_CLASS(nw_parameters)

static void
nw_parameters_finalize(nw_parameters_t parameters)
{
	struct nw_parameters_s *f = NW_FIELDS(nw_parameters, parameters);
	nw_release_opt(f->stack);
	nw_release_opt(f->local_endpoint);
	free(f->required_interface);
}

nw_parameters_t
nw_minkar_parameters_create(void)
{
	nw_parameters_t parameters = NW_ALLOC(nw_parameters);
	NW_FIELDS(nw_parameters, parameters)->stack = nw_protocol_stack_create();
	NW_FIELDS(nw_parameters, parameters)->required_type = nw_interface_type_other;
	return parameters;
}

static nw_parameters_t
nw_parameters_create_with(nw_protocol_options_t security, nw_protocol_options_t transport)
{
	nw_parameters_t parameters = nw_minkar_parameters_create();
	nw_protocol_stack_t stack = NW_FIELDS(nw_parameters, parameters)->stack;
	if (security)
		CFArrayAppendValue(NW_FIELDS(nw_protocol_stack, stack)->application, security);
	nw_protocol_stack_set_transport_protocol(stack, transport);
	return parameters;
}

nw_parameters_t
nw_minkar_parameters_create_tcp(nw_protocol_options_t tls, nw_protocol_options_t tcp)
{
	nw_protocol_options_t t = tcp ? nw_retain(tcp) : nw_tcp_create_options();
	nw_parameters_t parameters = nw_parameters_create_with(tls, t);
	nw_release(t);
	return parameters;
}

nw_parameters_t
nw_minkar_parameters_create_udp(nw_protocol_options_t dtls, nw_protocol_options_t udp)
{
	if (dtls)
		NW_STUB("Network: DTLS");
	nw_protocol_options_t u = udp ? nw_retain(udp) : nw_udp_create_options();
	nw_parameters_t parameters = nw_parameters_create_with(NULL, u);
	nw_release(u);
	return parameters;
}

nw_parameters_t
nw_parameters_copy(nw_parameters_t parameters)
{
	struct nw_parameters_s *f = NW_FIELDS(nw_parameters, parameters);
	nw_parameters_t copy = nw_minkar_parameters_create();
	struct nw_parameters_s *c = NW_FIELDS(nw_parameters, copy);
	struct nw_protocol_stack_s *s = NW_FIELDS(nw_protocol_stack, f->stack);
	struct nw_protocol_stack_s *cs = NW_FIELDS(nw_protocol_stack, c->stack);
	for (CFIndex i = 0; i < CFArrayGetCount(s->application); i++) {
		nw_protocol_options_t o = nw_options_copy((nw_protocol_options_t)CFArrayGetValueAtIndex(s->application, i));
		CFArrayAppendValue(cs->application, o);
		nw_release(o);
	}
	if (s->transport) {
		cs->transport = nw_options_copy(s->transport);
	}
	c->include_peer_to_peer = f->include_peer_to_peer;
	c->reuse_local_address = f->reuse_local_address;
	c->local_endpoint = nw_retain_opt(f->local_endpoint);
	c->required_type = f->required_type;
	c->required_interface = nw_strdup_opt(f->required_interface);
	return copy;
}

nw_protocol_stack_t
nw_parameters_copy_default_protocol_stack(nw_parameters_t parameters)
{
	return nw_retain(NW_FIELDS(nw_parameters, parameters)->stack);
}

void nw_parameters_set_include_peer_to_peer(nw_parameters_t p, bool v) { NW_FIELDS(nw_parameters, p)->include_peer_to_peer = v; }
bool nw_parameters_get_include_peer_to_peer(nw_parameters_t p) { return NW_FIELDS(nw_parameters, p)->include_peer_to_peer; }
void nw_parameters_set_reuse_local_address(nw_parameters_t p, bool v) { NW_FIELDS(nw_parameters, p)->reuse_local_address = v; }
bool nw_parameters_get_reuse_local_address(nw_parameters_t p) { return NW_FIELDS(nw_parameters, p)->reuse_local_address; }
void nw_parameters_set_required_interface_type(nw_parameters_t p, nw_interface_type_t t) { NW_FIELDS(nw_parameters, p)->required_type = t; }
nw_interface_type_t nw_parameters_get_required_interface_type(nw_parameters_t p) { return NW_FIELDS(nw_parameters, p)->required_type; }

void
nw_parameters_set_local_endpoint(nw_parameters_t parameters, nw_endpoint_t endpoint)
{
	nw_set((void **)&NW_FIELDS(nw_parameters, parameters)->local_endpoint, endpoint);
}

nw_endpoint_t
nw_parameters_copy_local_endpoint(nw_parameters_t parameters)
{
	return nw_retain_opt(NW_FIELDS(nw_parameters, parameters)->local_endpoint);
}

void
nw_parameters_require_interface(nw_parameters_t parameters, nw_interface_t interface)
{
	nw_set_string(&NW_FIELDS(nw_parameters, parameters)->required_interface,
	    interface ? nw_interface_get_name(interface) : NULL);
}

/* ---------------------------------------------------- content contexts */

NW_CLASS(nw_content_context)

static void
nw_content_context_finalize(nw_content_context_t context)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	free(f->identifier);
	nw_release_opt(f->antecedent);
	if (f->metadata)
		CFRelease(f->metadata);
}

nw_content_context_t
nw_content_context_create(const char *identifier)
{
	nw_content_context_t context = NW_ALLOC(nw_content_context);
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	f->identifier = strdup(identifier);
	f->priority = 0.5;
	f->metadata = nw_object_array_create();
	return context;
}

static nw_content_context_t
nw_content_context_special(int which, const char *identifier, bool is_final)
{
	static nw_content_context_t contexts[4];
	static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
	pthread_mutex_lock(&lock);
	if (contexts[which] == NULL) {
		contexts[which] = nw_content_context_create(identifier);
		NW_FIELDS(nw_content_context, contexts[which])->special = which;
		NW_FIELDS(nw_content_context, contexts[which])->is_final = is_final;
	}
	pthread_mutex_unlock(&lock);
	return nw_retain(contexts[which]);
}

nw_content_context_t nw_minkar_content_context_default_message(void) { return nw_content_context_special(1, "default", false); }
nw_content_context_t nw_minkar_content_context_final_message(void) { return nw_content_context_special(2, "final", true); }
nw_content_context_t nw_minkar_content_context_default_stream(void) { return nw_content_context_special(3, "stream", false); }

const char *
nw_content_context_get_identifier(nw_content_context_t context)
{
	return NW_FIELDS(nw_content_context, context)->identifier;
}

bool
nw_content_context_get_is_final(nw_content_context_t context)
{
	return NW_FIELDS(nw_content_context, context)->is_final;
}

/* The shared contexts do not change. */
#define NW_CONTEXT_MUTABLE(f) if ((f)->special) return

void
nw_content_context_set_is_final(nw_content_context_t context, bool is_final)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	NW_CONTEXT_MUTABLE(f);
	f->is_final = is_final;
}

uint64_t
nw_content_context_get_expiration_milliseconds(nw_content_context_t context)
{
	return NW_FIELDS(nw_content_context, context)->expiration;
}

void
nw_content_context_set_expiration_milliseconds(nw_content_context_t context, uint64_t expiration)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	NW_CONTEXT_MUTABLE(f);
	f->expiration = expiration;
}

double
nw_content_context_get_relative_priority(nw_content_context_t context)
{
	return NW_FIELDS(nw_content_context, context)->priority;
}

void
nw_content_context_set_relative_priority(nw_content_context_t context, double priority)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	NW_CONTEXT_MUTABLE(f);
	f->priority = priority;
}

void
nw_content_context_set_antecedent(nw_content_context_t context, nw_content_context_t antecedent)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	NW_CONTEXT_MUTABLE(f);
	nw_set((void **)&f->antecedent, antecedent);
}

nw_content_context_t
nw_content_context_copy_antecedent(nw_content_context_t context)
{
	return nw_retain_opt(NW_FIELDS(nw_content_context, context)->antecedent);
}

void
nw_content_context_set_metadata_for_protocol(nw_content_context_t context, nw_protocol_metadata_t metadata)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	NW_CONTEXT_MUTABLE(f);
	nw_protocol_definition_t definition = NW_FIELDS(nw_protocol_metadata, metadata)->definition;
	for (CFIndex i = 0; i < CFArrayGetCount(f->metadata); i++) {
		nw_protocol_metadata_t m = (nw_protocol_metadata_t)CFArrayGetValueAtIndex(f->metadata, i);
		if (NW_FIELDS(nw_protocol_metadata, m)->definition == definition) {
			CFArraySetValueAtIndex(f->metadata, i, metadata);
			return;
		}
	}
	CFArrayAppendValue(f->metadata, metadata);
}

nw_protocol_metadata_t
nw_content_context_copy_protocol_metadata(nw_content_context_t context, nw_protocol_definition_t definition)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	for (CFIndex i = 0; i < CFArrayGetCount(f->metadata); i++) {
		nw_protocol_metadata_t m = (nw_protocol_metadata_t)CFArrayGetValueAtIndex(f->metadata, i);
		if (NW_FIELDS(nw_protocol_metadata, m)->definition == definition)
			return nw_retain(m);
	}
	return NULL;
}

void
nw_content_context_foreach_protocol_metadata(nw_content_context_t context,
    nw_content_context_foreach_metadata_block_t block)
{
	struct nw_content_context_s *f = NW_FIELDS(nw_content_context, context);
	for (CFIndex i = 0; i < CFArrayGetCount(f->metadata); i++)
		block((nw_protocol_metadata_t)CFArrayGetValueAtIndex(f->metadata, i));
}

/* ------------------------------------------------ proxy configurations */

struct nw_proxy_config_s {
	NW_HEADER;
	nw_endpoint_t endpoint;
	nw_protocol_options_t tls;
};

NW_CLASS(nw_proxy_config)

static void
nw_proxy_config_finalize(nw_proxy_config_t config)
{
	nw_release_opt(NW_FIELDS(nw_proxy_config, config)->endpoint);
	nw_release_opt(NW_FIELDS(nw_proxy_config, config)->tls);
}

nw_proxy_config_t
nw_proxy_config_create_http_connect(nw_endpoint_t endpoint, nw_protocol_options_t tls)
{
	nw_proxy_config_t config = NW_ALLOC(nw_proxy_config);
	NW_FIELDS(nw_proxy_config, config)->endpoint = nw_retain(endpoint);
	NW_FIELDS(nw_proxy_config, config)->tls = nw_retain_opt(tls);
	return config;
}

nw_endpoint_t
nw_minkar_proxy_config_copy_endpoint(nw_proxy_config_t config)
{
	return nw_retain(NW_FIELDS(nw_proxy_config, config)->endpoint);
}

bool
nw_minkar_proxy_config_uses_tls(nw_proxy_config_t config)
{
	return NW_FIELDS(nw_proxy_config, config)->tls != NULL;
}
