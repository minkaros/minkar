/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What Network.framework's sources share. Not installed.
 *
 * Every object is an OS object (a subclass of libdispatch's OS_object),
 * allocated with libdispatch's _os_object_alloc, as mDNSResponder's
 * dnssd objects are: its first words are OS_object's header (the isa and
 * the two reference counts, os/object_private.h of the tree's
 * libdispatch, Apache-2.0), then the object's own fields. The sources are
 * built without ARC: blocks and objects in the fields are retained and
 * released by hand.
 */

#ifndef _NW_INTERNAL_H_
#define _NW_INTERNAL_H_

#include <Network/NetworkPrivate.h>
#include <Security/SecureTransport.h>
#include <Block.h>
#include <CoreFoundation/CoreFoundation.h>
#include <errno.h>
#include <net/if.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <objc/runtime.h>

__BEGIN_DECLS

/* libdispatch's (exported; declared in its os/object_private.h, not installed). */
extern void *_os_object_alloc(const void *cls, size_t size);
/* libsystem_trace's noisy stub entry point (<minkar/stub.h>). */
extern void _minkar_stub(const char *what, const void *caller);
#define NW_STUB(what) _minkar_stub((what), (const void *)&nw_release)

#define NW_HEADER \
	const void *nw_isa; \
	int volatile nw_ref_cnt; \
	int volatile nw_xref_cnt

/*
 * Declares and implements the class of nw_<name>_t, whose fields are
 * struct nw_<name>_s: dealloc calls nw_<name>_finalize (which the source
 * defines, static) and frees the object.
 */
#define NW_CLASS(name) \
	@interface OS_OBJECT_CLASS(name) : OS_object <OS_OBJECT_CLASS(name)> \
	@end \
	static void name##_finalize(name##_t object); \
	@implementation OS_OBJECT_CLASS(name) \
	- (void)dealloc { name##_finalize((name##_t)self); [super dealloc]; } \
	@end

#define NW_ALLOC(name) \
	((name##_t)_os_object_alloc((const void *)[OS_OBJECT_CLASS(name) class], sizeof(struct name##_s)))
#define NW_FIELDS(name, object) ((struct name##_s *)(void *)(object))

static inline void *
nw_retain_opt(void *object)
{
	return object ? (void *)[(id)object retain] : NULL;
}

static inline void
nw_release_opt(void *object)
{
	if (object)
		[(id)object release];
}

/* Replaces *slot with object, retained. */
static inline void
nw_set(void **slot, void *object)
{
	void *old = *slot;
	*slot = nw_retain_opt(object);
	nw_release_opt(old);
}

static inline void
nw_set_block(void **slot, void *block)
{
	void *old = *slot;
	*slot = block ? Block_copy(block) : NULL;
	if (old)
		Block_release(old);
}

static inline char *
nw_strdup_opt(const char *s)
{
	return s ? strdup(s) : NULL;
}

static inline void
nw_set_string(char **slot, const char *s)
{
	char *old = *slot;
	*slot = nw_strdup_opt(s);
	free(old);
}

/* ------------------------------------------------------------- objects */

struct nw_error_s {
	NW_HEADER;
	nw_error_domain_t domain;
	int code;
};
nw_error_t nw_error_create_posix(int code);

struct nw_interface_s {
	NW_HEADER;
	char name[32];
	uint32_t index;
	nw_interface_type_t type;
};
nw_interface_t nw_interface_create(const char *name, uint32_t index, nw_interface_type_t type);

struct nw_path_s {
	NW_HEADER;
	nw_path_status_t status;
	nw_path_unsatisfied_reason_t reason;
	CFMutableArrayRef interfaces;	/* nw_interface_t, retained by the array */
	bool ipv4, ipv6, dns, expensive, constrained;
	nw_endpoint_t local;
	nw_endpoint_t remote;
};
/* The system's path now, for the given requirements (type other: any). */
nw_path_t nw_path_create_current(nw_interface_type_t required, uint32_t prohibited_mask,
    const char *required_name);
/* A connection's path: the interface of its local address. */
nw_path_t nw_path_create_for_connection(const struct sockaddr *local, const struct sockaddr *remote,
    nw_endpoint_t local_endpoint, nw_endpoint_t remote_endpoint);
nw_interface_type_t nw_interface_type_of(const char *ifname, unsigned int flags);
CFMutableArrayRef nw_object_array_create(void);
extern const CFArrayCallBacks nw_object_array_callbacks;
extern const CFDictionaryValueCallBacks nw_object_value_callbacks;

struct nw_endpoint_s {
	NW_HEADER;
	nw_endpoint_type_t type;
	char *hostname;
	char *port;
	struct sockaddr_storage address;
	char *service_name, *service_type, *service_domain;
	char *url;
	char *interface_name;
};

/* -------------------------------------------------------- protocols */

typedef enum {
	NW_PROTO_TCP = 1,
	NW_PROTO_UDP,
	NW_PROTO_IP,
	NW_PROTO_TLS,
	NW_PROTO_WS,
	NW_PROTO_FRAMER,
} nw_proto_kind_t;

struct nw_protocol_definition_s {
	NW_HEADER;
	nw_proto_kind_t kind;
	char *identifier;
	nw_framer_start_handler_t start_handler;	/* framers */
};

struct nw_protocol_options_s {
	NW_HEADER;
	nw_protocol_definition_t definition;
	/* TCP */
	bool no_delay, keepalive;
	uint32_t connection_timeout;
	/* TLS */
	char *server_name;
	id sec_options;
	/* WebSocket */
	nw_ws_version_t ws_version;
	bool auto_reply_ping;
	size_t maximum_message_size;
	CFMutableArrayRef subprotocols;	/* CFString */
};

struct nw_protocol_metadata_s {
	NW_HEADER;
	nw_protocol_definition_t definition;
	nw_ws_opcode_t opcode;
	uint16_t close_code;
	CFMutableDictionaryRef values;	/* framer messages: key -> object */
	/* TLS: what was negotiated */
	int tls_version;
	uint16_t tls_cipher;
	id sec_metadata;
};

nw_protocol_definition_t nw_definition_shared(nw_proto_kind_t kind);
nw_protocol_options_t nw_options_create(nw_protocol_definition_t definition);
nw_protocol_options_t nw_options_copy(nw_protocol_options_t options);
/* protocols.m: drops an options' or metadata's Security object. */
void nw_sec_object_drop(id object);

/*
 * Security's, Minkar's own (Security/minkar/SecProtocol.m): what a program
 * set through sec_protocol_options, applied to a TLS connection.
 */
void _sec_protocol_options_copy_settings(sec_protocol_options_t from, sec_protocol_options_t to);
OSStatus _sec_protocol_options_configure(sec_protocol_options_t options, SSLContextRef context, bool server,
    bool *verify, bool *challenge);
void _sec_protocol_options_verify(sec_protocol_options_t options, sec_protocol_metadata_t metadata, SecTrustRef trust,
    void (^done)(bool result));
void _sec_protocol_options_challenge(sec_protocol_options_t options, sec_protocol_metadata_t metadata,
    void (^done)(SecIdentityRef identity));
void _sec_protocol_metadata_set_peer_certificates(sec_protocol_metadata_t metadata, CFArrayRef certificates);
nw_protocol_metadata_t nw_metadata_create(nw_protocol_definition_t definition);
nw_proto_kind_t nw_options_kind(nw_protocol_options_t options);

struct nw_parameters_s {
	NW_HEADER;
	nw_protocol_stack_t stack;
	bool include_peer_to_peer;
	bool reuse_local_address;
	nw_endpoint_t local_endpoint;
	nw_interface_type_t required_type;
	char *required_interface;
};

struct nw_protocol_stack_s {
	NW_HEADER;
	CFMutableArrayRef application;	/* nw_protocol_options_t, from the top */
	nw_protocol_options_t transport;
};

struct nw_content_context_s {
	NW_HEADER;
	char *identifier;
	bool is_final;
	uint64_t expiration;
	double priority;
	nw_content_context_t antecedent;
	CFMutableArrayRef metadata;	/* nw_protocol_metadata_t */
	int special;	/* 1 default message, 2 final message, 3 default stream */
};

struct nw_txt_record_s {
	NW_HEADER;
	CFMutableArrayRef keys;		/* CFString, in order */
	CFMutableDictionaryRef values;	/* CFString -> CFData, or kCFNull for a key without value */
};
/* The record as DNS-SD's wire format (malloc'ed). */
uint8_t *nw_txt_record_copy_wire(nw_txt_record_t txt, size_t *length);

/* -------------------------------------------------------- connections */

struct nw_layer;

/*
 * A protocol of a connection's stack, below the application and above the
 * socket. Data goes up with nw_layer_input_up (from the layer below, or the
 * socket) and down with nw_layer_output_down. Each layer's functions run on
 * the connection's queue.
 */
struct nw_layer_ops {
	/* The layer below is ready: begin (a handshake), then nw_layer_ready. */
	void (*start)(struct nw_layer *layer);
	/* Bytes from below; eof once the peer finished sending. */
	void (*input)(struct nw_layer *layer, dispatch_data_t data, bool eof);
	/* A message (or part) from above. */
	void (*output)(struct nw_layer *layer, dispatch_data_t data, nw_content_context_t context,
	    bool is_complete);
	/* The connection is closing; NULL: nothing to do. */
	void (*stop)(struct nw_layer *layer);
	void (*finalize)(struct nw_layer *layer);
};

struct nw_layer {
	const struct nw_layer_ops *ops;
	struct nw_layer *below;		/* NULL: the socket */
	struct nw_layer *above;		/* NULL: the application */
	nw_connection_t connection;	/* not retained: the connection owns its layers */
	nw_protocol_options_t options;
	bool ready;
	bool input_closed;
	void *state;
};

struct nw_pending_receive {
	struct nw_pending_receive *next;
	uint32_t minimum, maximum;
	bool message;
	nw_connection_receive_completion_t completion;
};

struct nw_inbound {
	struct nw_inbound *next;
	dispatch_data_t data;
	nw_content_context_t context;
	bool is_complete;
};

struct nw_outbound {
	struct nw_outbound *next;
	dispatch_data_t data;
	size_t offset;
	nw_connection_send_completion_t completion;	/* when written */
	bool shutdown_after;	/* the final message: shut down writing */
};

struct nw_connection_s {
	NW_HEADER;
	nw_endpoint_t endpoint;
	nw_parameters_t parameters;
	dispatch_queue_t user_queue;
	dispatch_queue_t queue;		/* serial, targets user_queue */
	nw_connection_state_changed_handler_t state_handler;
	nw_connection_state_t state;
	nw_error_t error;
	bool started, inbound, udp, cancelling;
	int fd;
	/* An accepted UDP connection sends through its listener's socket. */
	nw_listener_t udp_listener;
	struct sockaddr_storage peer;
	struct sockaddr_storage local;
	dispatch_source_t read_source, write_source;
	bool write_suspended;
	struct nw_outbound *out_head, *out_tail;
	struct nw_layer *top;		/* the application protocol closest to the app */
	struct nw_layer *bottom;
	struct nw_inbound *in_head, *in_tail;
	bool in_eof;			/* the peer finished sending */
	struct nw_pending_receive *recv_head, *recv_tail;
	/* Address candidates while connecting. */
	struct addrinfo *candidates, *candidate;
	nw_error_t last_attempt_error;
};

nw_connection_t nw_connection_create_inbound(int fd, nw_parameters_t parameters,
    const struct sockaddr *peer, const struct sockaddr *local);
nw_connection_t nw_connection_create_inbound_udp(nw_listener_t listener, nw_parameters_t parameters,
    const struct sockaddr *peer);
/* A datagram from the listener's socket, for an accepted UDP connection. */
void nw_connection_udp_deliver(nw_connection_t connection, dispatch_data_t data);
int nw_listener_udp_fd(nw_listener_t listener);

/* For the layers. */
void nw_layer_ready(struct nw_layer *layer);
void nw_layer_input_up(struct nw_layer *from, dispatch_data_t data, nw_content_context_t context,
    bool is_complete, bool eof);
void nw_layer_output_down(struct nw_layer *from, dispatch_data_t data, bool is_complete);
void nw_layer_fail(struct nw_layer *layer, nw_error_t error);
/* What the connection's peer and local addresses are, for the layers. */
nw_endpoint_t nw_connection_remote_endpoint(nw_connection_t connection);
nw_endpoint_t nw_connection_local_endpoint(nw_connection_t connection);
dispatch_queue_t nw_connection_queue(nw_connection_t connection);

extern const struct nw_layer_ops nw_tls_layer_ops;
extern const struct nw_layer_ops nw_ws_layer_ops;
extern const struct nw_layer_ops nw_framer_layer_ops;
nw_protocol_metadata_t nw_tls_layer_copy_metadata(struct nw_layer *layer);

/* dispatch_data helpers */
dispatch_data_t nw_data_create(const void *bytes, size_t length);
dispatch_data_t nw_data_concat(dispatch_data_t a, dispatch_data_t b);

/* An address in text (malloc'ed). */
char *nw_sockaddr_copy_string(const struct sockaddr *sa, bool with_port);
nw_endpoint_t nw_endpoint_from_sockaddr(const struct sockaddr *sa);

__END_DECLS

#endif /* _NW_INTERNAL_H_ */
