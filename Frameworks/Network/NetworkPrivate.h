/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The rest of Network.framework's C API: what its Swift overlay
 * (libswiftNetwork) stands on. The functions take the names the public
 * documentation of the Network framework gives them; the few without one
 * there start with nw_minkar_.
 *
 * Installed as a private header only (PrivateHeaders): no designated app
 * calls these functions from C (~/network-importados.tsv of 18 Dec 2026
 * names only the path monitor's). So the values of the enumerations here
 * are Minkar's own, chosen for this file, and nothing outside the tree
 * reads them: MINKAR-OWN-INTERFACE (Docs/Licensing.md; read by
 * Network.framework and libswiftNetwork only). The WebSocket opcodes are
 * those of the wire (RFC 6455, section 5.2). If an app ever calls these
 * functions from C, their values become interface and need a source.
 */

#ifndef __NETWORK_PRIVATE_H__
#define __NETWORK_PRIVATE_H__

#include <Network/Network.h>
#include <sys/socket.h>
#include <Security/SecProtocolOptions.h>
#include <Security/SecProtocolMetadata.h>

NW_ASSUME_NONNULL_BEGIN
__BEGIN_DECLS

/* -------------------------------------------------------------- errors */

NW_OBJECT_DECL(nw_error);

typedef enum {
	nw_error_domain_invalid = 0,
	nw_error_domain_posix = 1,	/* errno values */
	nw_error_domain_dns = 2,	/* DNSServiceErrorType (dns_sd.h) */
	nw_error_domain_tls = 3,	/* OSStatus (SecureTransport.h) */
} nw_error_domain_t;

NW_EXPORT nw_error_domain_t nw_error_get_error_domain(nw_error_t error);
NW_EXPORT int nw_error_get_error_code(nw_error_t error);
NW_EXPORT NW_RETURNS_RETAINED nw_error_t nw_minkar_error_create(nw_error_domain_t domain, int code);

/* ----------------------------------------------------------- endpoints */

NW_OBJECT_DECL(nw_endpoint);

typedef enum {
	nw_endpoint_type_invalid = 0,
	nw_endpoint_type_address = 1,
	nw_endpoint_type_host = 2,
	nw_endpoint_type_bonjour_service = 3,
	nw_endpoint_type_url = 4,
} nw_endpoint_type_t;

NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t nw_endpoint_create_host(const char *hostname, const char *port);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t _Nullable nw_endpoint_create_address(const struct sockaddr *address);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t nw_endpoint_create_bonjour_service(const char *name,
    const char *type, const char * _Nullable domain);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t _Nullable nw_endpoint_create_url(const char *url);
NW_EXPORT nw_endpoint_type_t nw_endpoint_get_type(nw_endpoint_t endpoint);
NW_EXPORT const char * _Nullable nw_endpoint_get_hostname(nw_endpoint_t endpoint);
NW_EXPORT uint16_t nw_endpoint_get_port(nw_endpoint_t endpoint);
NW_EXPORT const struct sockaddr * _Nullable nw_endpoint_get_address(nw_endpoint_t endpoint);
/* malloc'ed; the caller frees them. */
NW_EXPORT char *nw_endpoint_copy_port_string(nw_endpoint_t endpoint);
NW_EXPORT char * _Nullable nw_endpoint_copy_address_string(nw_endpoint_t endpoint);
NW_EXPORT const char * _Nullable nw_endpoint_get_bonjour_service_name(nw_endpoint_t endpoint);
NW_EXPORT const char * _Nullable nw_endpoint_get_bonjour_service_type(nw_endpoint_t endpoint);
NW_EXPORT const char * _Nullable nw_endpoint_get_bonjour_service_domain(nw_endpoint_t endpoint);
NW_EXPORT const char * _Nullable nw_endpoint_get_url(nw_endpoint_t endpoint);
/* The interface a host or service endpoint is reached through (by name; NULL for any). */
NW_EXPORT void nw_minkar_endpoint_set_interface_name(nw_endpoint_t endpoint, const char * _Nullable name);
NW_EXPORT const char * _Nullable nw_minkar_endpoint_get_interface_name(nw_endpoint_t endpoint);

/* ----------------------------------------------- interfaces and paths */

NW_EXPORT NW_RETURNS_RETAINED nw_interface_t _Nullable nw_minkar_interface_create_with_name(const char *name);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t _Nullable nw_path_copy_effective_local_endpoint(nw_path_t path);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t _Nullable nw_path_copy_effective_remote_endpoint(nw_path_t path);

/* Why a path is unsatisfied. */
typedef enum {
	nw_path_unsatisfied_reason_not_available = 0,
	nw_path_unsatisfied_reason_cellular_denied = 1,
	nw_path_unsatisfied_reason_wifi_denied = 2,
	nw_path_unsatisfied_reason_local_network_denied = 3,
	nw_path_unsatisfied_reason_vpn_inactive = 4,
} nw_path_unsatisfied_reason_t;
NW_EXPORT nw_path_unsatisfied_reason_t nw_path_get_unsatisfied_reason(nw_path_t path);
/* Minkar's own: the path a monitor would report now, without waiting for it. */
NW_EXPORT NW_RETURNS_RETAINED nw_path_t nw_minkar_path_monitor_copy_current_path(nw_path_monitor_t monitor);

/* ---------------------------------------------------------- protocols */

NW_OBJECT_DECL(nw_protocol_definition);
NW_OBJECT_DECL(nw_protocol_options);
NW_OBJECT_DECL(nw_protocol_metadata);

NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_copy_tcp_definition(void);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_copy_udp_definition(void);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_copy_ip_definition(void);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_copy_tls_definition(void);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_copy_ws_definition(void);
NW_EXPORT bool nw_protocol_definition_is_equal(nw_protocol_definition_t a, nw_protocol_definition_t b);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_options_copy_definition(nw_protocol_options_t options);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_protocol_metadata_copy_definition(nw_protocol_metadata_t metadata);

NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_tcp_create_options(void);
NW_EXPORT void nw_tcp_options_set_no_delay(nw_protocol_options_t options, bool no_delay);
NW_EXPORT void nw_tcp_options_set_enable_keepalive(nw_protocol_options_t options, bool enable_keepalive);
NW_EXPORT void nw_tcp_options_set_connection_timeout(nw_protocol_options_t options, uint32_t timeout);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_udp_create_options(void);

NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_tls_create_options(void);
/*
 * The options' and the metadata's Security objects: one each, Network's,
 * on which Security's sec_protocol_options and sec_protocol_metadata
 * functions work (Security/minkar/SecProtocol.m); the TLS layer applies
 * what was set to each connection.
 */
NW_EXPORT NW_RETURNS_RETAINED sec_protocol_options_t nw_tls_copy_sec_protocol_options(nw_protocol_options_t options);
NW_EXPORT NW_RETURNS_RETAINED sec_protocol_metadata_t nw_tls_copy_sec_protocol_metadata(nw_protocol_metadata_t metadata);
/* Minkar's own: the server name a client checks (default: the endpoint's host). */
NW_EXPORT void nw_minkar_tls_options_set_server_name(nw_protocol_options_t options, const char * _Nullable name);
NW_EXPORT bool nw_protocol_metadata_is_tls(nw_protocol_metadata_t metadata);

/* WebSocket (RFC 6455). */
typedef enum {
	nw_ws_version_invalid = 0,
	nw_ws_version_13 = 1,
} nw_ws_version_t;
typedef enum {
	nw_ws_opcode_invalid = -1,
	nw_ws_opcode_cont = 0x0,
	nw_ws_opcode_text = 0x1,
	nw_ws_opcode_binary = 0x2,
	nw_ws_opcode_close = 0x8,
	nw_ws_opcode_ping = 0x9,
	nw_ws_opcode_pong = 0xA,
} nw_ws_opcode_t;
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_ws_create_options(nw_ws_version_t version);
NW_EXPORT void nw_ws_options_set_auto_reply_ping(nw_protocol_options_t options, bool auto_reply_ping);
NW_EXPORT void nw_ws_options_set_maximum_message_size(nw_protocol_options_t options, size_t maximum_message_size);
NW_EXPORT void nw_ws_options_add_subprotocol(nw_protocol_options_t options, const char *subprotocol);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_metadata_t nw_ws_create_metadata(nw_ws_opcode_t opcode);
NW_EXPORT nw_ws_opcode_t nw_ws_metadata_get_opcode(nw_protocol_metadata_t metadata);
NW_EXPORT void nw_ws_metadata_set_close_code(nw_protocol_metadata_t metadata, uint16_t close_code);
NW_EXPORT uint16_t nw_ws_metadata_get_close_code(nw_protocol_metadata_t metadata);
NW_EXPORT bool nw_protocol_metadata_is_ws(nw_protocol_metadata_t metadata);

/* ------------------------------------------------------------ framers */

NW_OBJECT_DECL(nw_framer);
/* A framer's message is protocol metadata. */
typedef nw_protocol_metadata_t nw_framer_message_t;

typedef enum {
	nw_framer_start_result_ready = 1,
	nw_framer_start_result_will_mark_ready = 2,
} nw_framer_start_result_t;

typedef nw_framer_start_result_t (^nw_framer_start_handler_t)(nw_framer_t framer);
typedef size_t (^nw_framer_input_handler_t)(nw_framer_t framer);
typedef void (^nw_framer_output_handler_t)(nw_framer_t framer, nw_framer_message_t message,
    size_t message_length, bool is_complete);
typedef void (^nw_framer_wakeup_handler_t)(nw_framer_t framer);
typedef bool (^nw_framer_stop_handler_t)(nw_framer_t framer);
typedef void (^nw_framer_cleanup_handler_t)(nw_framer_t framer);
typedef size_t (^nw_framer_parse_completion_t)(uint8_t * _Nullable buffer, size_t buffer_length, bool is_complete);
typedef void (^nw_framer_block_t)(void);

NW_EXPORT NW_RETURNS_RETAINED nw_protocol_definition_t nw_framer_create_definition(const char *identifier,
    uint32_t flags, nw_framer_start_handler_t start_handler);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_framer_create_options(nw_protocol_definition_t framer_definition);
NW_EXPORT NW_RETURNS_RETAINED nw_framer_message_t nw_framer_message_create(nw_framer_t framer);
NW_EXPORT NW_RETURNS_RETAINED nw_framer_message_t nw_framer_protocol_create_message(nw_protocol_definition_t definition);
NW_EXPORT bool nw_protocol_metadata_is_framer_message(nw_protocol_metadata_t metadata);
/* The message's values, by key: objects the message retains. */
NW_EXPORT void nw_minkar_framer_message_set_object(nw_framer_message_t message, const char *key, void * _Nullable object);
NW_EXPORT void * _Nullable nw_minkar_framer_message_get_object(nw_framer_message_t message, const char *key);

NW_EXPORT void nw_framer_set_input_handler(nw_framer_t framer, nw_framer_input_handler_t input_handler);
NW_EXPORT void nw_framer_set_output_handler(nw_framer_t framer, nw_framer_output_handler_t output_handler);
NW_EXPORT void nw_framer_set_wakeup_handler(nw_framer_t framer, nw_framer_wakeup_handler_t wakeup_handler);
NW_EXPORT void nw_framer_set_stop_handler(nw_framer_t framer, nw_framer_stop_handler_t stop_handler);
NW_EXPORT void nw_framer_set_cleanup_handler(nw_framer_t framer, nw_framer_cleanup_handler_t cleanup_handler);
NW_EXPORT void nw_framer_mark_ready(nw_framer_t framer);
NW_EXPORT bool nw_framer_prepend_application_protocol(nw_framer_t framer, nw_protocol_options_t protocol_options);
NW_EXPORT void nw_framer_mark_failed_with_error(nw_framer_t framer, int error_code);
NW_EXPORT bool nw_framer_parse_input(nw_framer_t framer, size_t minimum_incomplete_length,
    size_t maximum_length, uint8_t * _Nullable temp_buffer, NW_NOESCAPE nw_framer_parse_completion_t parse);
NW_EXPORT void nw_framer_deliver_input(nw_framer_t framer, const uint8_t *input_buffer, size_t input_length,
    nw_framer_message_t message, bool is_complete);
NW_EXPORT bool nw_framer_deliver_input_no_copy(nw_framer_t framer, size_t input_length,
    nw_framer_message_t message, bool is_complete);
NW_EXPORT bool nw_framer_parse_output(nw_framer_t framer, size_t minimum_incomplete_length,
    size_t maximum_length, uint8_t * _Nullable temp_buffer, NW_NOESCAPE nw_framer_parse_completion_t parse);
NW_EXPORT void nw_framer_write_output(nw_framer_t framer, const uint8_t *output_buffer, size_t output_length);
NW_EXPORT void nw_framer_write_output_data(nw_framer_t framer, dispatch_data_t output_data);
NW_EXPORT bool nw_framer_write_output_no_copy(nw_framer_t framer, size_t output_length);
NW_EXPORT void nw_framer_schedule_wakeup(nw_framer_t framer, uint64_t milliseconds);
NW_EXPORT void nw_framer_async(nw_framer_t framer, nw_framer_block_t async_block);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t nw_framer_copy_remote_endpoint(nw_framer_t framer);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t _Nullable nw_framer_copy_local_endpoint(nw_framer_t framer);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_framer_copy_options(nw_framer_t framer);
/* Minkar's own: whether the framer is on the side that accepted the connection. */
NW_EXPORT bool nw_minkar_framer_is_server(nw_framer_t framer);
/* Minkar's own: an object the framer keeps (retained) while it lives, for its overlay. */
NW_EXPORT void nw_minkar_framer_set_context(nw_framer_t framer, void * _Nullable object);
NW_EXPORT void * _Nullable nw_minkar_framer_get_context(nw_framer_t framer);

/* -------------------------------------------------------- parameters */

NW_OBJECT_DECL(nw_parameters);
NW_OBJECT_DECL(nw_protocol_stack);

/* NULL: the transport's options keep their defaults. */
NW_EXPORT NW_RETURNS_RETAINED nw_parameters_t nw_minkar_parameters_create(void);
NW_EXPORT NW_RETURNS_RETAINED nw_parameters_t nw_minkar_parameters_create_tcp(nw_protocol_options_t _Nullable tls,
    nw_protocol_options_t _Nullable tcp);
NW_EXPORT NW_RETURNS_RETAINED nw_parameters_t nw_minkar_parameters_create_udp(nw_protocol_options_t _Nullable dtls,
    nw_protocol_options_t _Nullable udp);
NW_EXPORT NW_RETURNS_RETAINED nw_parameters_t nw_parameters_copy(nw_parameters_t parameters);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_stack_t nw_parameters_copy_default_protocol_stack(nw_parameters_t parameters);
NW_EXPORT void nw_parameters_set_include_peer_to_peer(nw_parameters_t parameters, bool include_peer_to_peer);
NW_EXPORT bool nw_parameters_get_include_peer_to_peer(nw_parameters_t parameters);
NW_EXPORT void nw_parameters_set_reuse_local_address(nw_parameters_t parameters, bool reuse_local_address);
NW_EXPORT bool nw_parameters_get_reuse_local_address(nw_parameters_t parameters);
NW_EXPORT void nw_parameters_set_local_endpoint(nw_parameters_t parameters, nw_endpoint_t _Nullable local_endpoint);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t _Nullable nw_parameters_copy_local_endpoint(nw_parameters_t parameters);
NW_EXPORT void nw_parameters_set_required_interface_type(nw_parameters_t parameters, nw_interface_type_t type);
NW_EXPORT nw_interface_type_t nw_parameters_get_required_interface_type(nw_parameters_t parameters);
NW_EXPORT void nw_parameters_require_interface(nw_parameters_t parameters, nw_interface_t _Nullable interface);

/* The application protocols, from the one closest to the application. */
NW_EXPORT size_t nw_minkar_protocol_stack_application_count(nw_protocol_stack_t stack);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t nw_minkar_protocol_stack_copy_application(nw_protocol_stack_t stack,
    size_t index);
NW_EXPORT void nw_minkar_protocol_stack_set_applications(nw_protocol_stack_t stack,
    const nw_protocol_options_t _Nonnull * _Nullable protocols, size_t count);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_options_t _Nullable nw_protocol_stack_copy_transport_protocol(nw_protocol_stack_t stack);
NW_EXPORT void nw_protocol_stack_set_transport_protocol(nw_protocol_stack_t stack, nw_protocol_options_t protocol);

/* --------------------------------------------------- content contexts */

NW_OBJECT_DECL(nw_content_context);

NW_EXPORT NW_RETURNS_RETAINED nw_content_context_t nw_content_context_create(const char *context_identifier);
NW_EXPORT NW_RETURNS_RETAINED nw_content_context_t nw_minkar_content_context_default_message(void);
NW_EXPORT NW_RETURNS_RETAINED nw_content_context_t nw_minkar_content_context_final_message(void);
NW_EXPORT NW_RETURNS_RETAINED nw_content_context_t nw_minkar_content_context_default_stream(void);
NW_EXPORT const char *nw_content_context_get_identifier(nw_content_context_t context);
NW_EXPORT bool nw_content_context_get_is_final(nw_content_context_t context);
NW_EXPORT void nw_content_context_set_is_final(nw_content_context_t context, bool is_final);
NW_EXPORT uint64_t nw_content_context_get_expiration_milliseconds(nw_content_context_t context);
NW_EXPORT void nw_content_context_set_expiration_milliseconds(nw_content_context_t context, uint64_t expiration);
NW_EXPORT double nw_content_context_get_relative_priority(nw_content_context_t context);
NW_EXPORT void nw_content_context_set_relative_priority(nw_content_context_t context, double priority);
NW_EXPORT void nw_content_context_set_antecedent(nw_content_context_t context, nw_content_context_t _Nullable antecedent);
NW_EXPORT NW_RETURNS_RETAINED nw_content_context_t _Nullable nw_content_context_copy_antecedent(nw_content_context_t context);
NW_EXPORT void nw_content_context_set_metadata_for_protocol(nw_content_context_t context, nw_protocol_metadata_t metadata);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_metadata_t _Nullable nw_content_context_copy_protocol_metadata(nw_content_context_t context,
    nw_protocol_definition_t protocol);
typedef void (^nw_content_context_foreach_metadata_block_t)(nw_protocol_metadata_t metadata);
NW_EXPORT void nw_content_context_foreach_protocol_metadata(nw_content_context_t context,
    NW_NOESCAPE nw_content_context_foreach_metadata_block_t foreach_block);

/* -------------------------------------------------------- connections */

NW_OBJECT_DECL(nw_connection);

typedef enum {
	nw_connection_state_invalid = 0,
	nw_connection_state_waiting = 1,
	nw_connection_state_preparing = 2,
	nw_connection_state_ready = 3,
	nw_connection_state_failed = 4,
	nw_connection_state_cancelled = 5,
} nw_connection_state_t;

typedef void (^nw_connection_state_changed_handler_t)(nw_connection_state_t state, nw_error_t _Nullable error);
typedef void (^nw_connection_receive_completion_t)(dispatch_data_t _Nullable content,
    nw_content_context_t _Nullable context, bool is_complete, nw_error_t _Nullable error);
typedef void (^nw_connection_send_completion_t)(nw_error_t _Nullable error);

NW_EXPORT NW_RETURNS_RETAINED nw_connection_t nw_connection_create(nw_endpoint_t endpoint, nw_parameters_t parameters);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t nw_connection_copy_endpoint(nw_connection_t connection);
NW_EXPORT NW_RETURNS_RETAINED nw_parameters_t nw_connection_copy_parameters(nw_connection_t connection);
NW_EXPORT NW_RETURNS_RETAINED nw_path_t _Nullable nw_connection_copy_current_path(nw_connection_t connection);
NW_EXPORT void nw_connection_set_queue(nw_connection_t connection, dispatch_queue_t queue);
NW_EXPORT void nw_connection_set_state_changed_handler(nw_connection_t connection,
    nw_connection_state_changed_handler_t _Nullable handler);
NW_EXPORT void nw_connection_start(nw_connection_t connection);
NW_EXPORT void nw_connection_restart(nw_connection_t connection);
NW_EXPORT void nw_connection_cancel(nw_connection_t connection);
NW_EXPORT void nw_connection_force_cancel(nw_connection_t connection);
NW_EXPORT void nw_connection_receive(nw_connection_t connection, uint32_t minimum_incomplete_length,
    uint32_t maximum_length, nw_connection_receive_completion_t completion);
NW_EXPORT void nw_connection_receive_message(nw_connection_t connection, nw_connection_receive_completion_t completion);
/* completion NULL: idempotent content. */
NW_EXPORT void nw_connection_send(nw_connection_t connection, dispatch_data_t _Nullable content,
    nw_content_context_t context, bool is_complete, nw_connection_send_completion_t _Nullable completion);
NW_EXPORT NW_RETURNS_RETAINED nw_protocol_metadata_t _Nullable nw_connection_copy_protocol_metadata(nw_connection_t connection,
    nw_protocol_definition_t definition);
/* malloc'ed; the caller frees it. */
NW_EXPORT char *nw_connection_copy_description(nw_connection_t connection);

/* --------------------------------------------------------- TXT records */

NW_OBJECT_DECL(nw_txt_record);

NW_EXPORT NW_RETURNS_RETAINED nw_txt_record_t nw_txt_record_create_dictionary(void);
NW_EXPORT NW_RETURNS_RETAINED nw_txt_record_t _Nullable nw_txt_record_create_with_bytes(const uint8_t *txt_bytes, size_t txt_len);
NW_EXPORT bool nw_txt_record_set_key(nw_txt_record_t txt_record, const char *key,
    const uint8_t * _Nullable value, size_t value_len);
typedef bool (^nw_txt_record_applier_t)(const char *key, const uint8_t * _Nullable value, size_t value_len);
NW_EXPORT bool nw_txt_record_apply(nw_txt_record_t txt_record, NW_NOESCAPE nw_txt_record_applier_t applier);
typedef bool (^nw_txt_record_access_bytes_t)(const uint8_t *raw_txt_record, size_t len);
NW_EXPORT bool nw_txt_record_access_bytes(nw_txt_record_t txt_record, NW_NOESCAPE nw_txt_record_access_bytes_t access_bytes);

/* ---------------------------------------------------------- listeners */

NW_OBJECT_DECL(nw_listener);
NW_OBJECT_DECL(nw_advertise_descriptor);

typedef enum {
	nw_listener_state_invalid = 0,
	nw_listener_state_waiting = 1,
	nw_listener_state_ready = 2,
	nw_listener_state_failed = 3,
	nw_listener_state_cancelled = 4,
} nw_listener_state_t;

typedef void (^nw_listener_state_changed_handler_t)(nw_listener_state_t state, nw_error_t _Nullable error);
typedef void (^nw_listener_new_connection_handler_t)(nw_connection_t connection);

NW_EXPORT NW_RETURNS_RETAINED nw_listener_t _Nullable nw_listener_create_with_port(const char *port, nw_parameters_t parameters);
NW_EXPORT NW_RETURNS_RETAINED nw_listener_t _Nullable nw_listener_create(nw_parameters_t parameters);
NW_EXPORT void nw_listener_set_queue(nw_listener_t listener, dispatch_queue_t queue);
NW_EXPORT void nw_listener_set_state_changed_handler(nw_listener_t listener,
    nw_listener_state_changed_handler_t _Nullable handler);
NW_EXPORT void nw_listener_set_new_connection_handler(nw_listener_t listener,
    nw_listener_new_connection_handler_t _Nullable handler);
NW_EXPORT void nw_listener_set_advertise_descriptor(nw_listener_t listener,
    nw_advertise_descriptor_t _Nullable advertise_descriptor);
NW_EXPORT uint16_t nw_listener_get_port(nw_listener_t listener);
NW_EXPORT void nw_listener_start(nw_listener_t listener);
NW_EXPORT void nw_listener_cancel(nw_listener_t listener);

NW_EXPORT NW_RETURNS_RETAINED nw_advertise_descriptor_t nw_advertise_descriptor_create_bonjour_service(
    const char * _Nullable name, const char *type, const char * _Nullable domain);
NW_EXPORT void nw_advertise_descriptor_set_txt_record_object(nw_advertise_descriptor_t descriptor,
    nw_txt_record_t _Nullable txt_record);

/* ----------------------------------------------------------- browsers */

NW_OBJECT_DECL(nw_browse_descriptor);
NW_OBJECT_DECL(nw_browser);
NW_OBJECT_DECL(nw_browse_result);

typedef enum {
	nw_browser_state_invalid = 0,
	nw_browser_state_ready = 1,
	nw_browser_state_failed = 2,
	nw_browser_state_cancelled = 3,
	nw_browser_state_waiting = 4,
} nw_browser_state_t;

typedef uint64_t nw_browse_result_change_t;
#define nw_browse_result_change_invalid 0x00
#define nw_browse_result_change_identical 0x01
#define nw_browse_result_change_result_added 0x02
#define nw_browse_result_change_result_removed 0x04
#define nw_browse_result_change_interface_added 0x08
#define nw_browse_result_change_interface_removed 0x10
#define nw_browse_result_change_txt_record_changed 0x20

typedef void (^nw_browser_state_changed_handler_t)(nw_browser_state_t state, nw_error_t _Nullable error);
typedef void (^nw_browser_browse_results_changed_handler_t)(nw_browse_result_t _Nullable old_result,
    nw_browse_result_t _Nullable new_result, bool batch_complete);

NW_EXPORT NW_RETURNS_RETAINED nw_browse_descriptor_t nw_browse_descriptor_create_bonjour_service(const char *type,
    const char * _Nullable domain);
NW_EXPORT void nw_browse_descriptor_set_include_txt_record(nw_browse_descriptor_t descriptor, bool include_txt_record);
NW_EXPORT NW_RETURNS_RETAINED nw_browser_t nw_browser_create(nw_browse_descriptor_t descriptor,
    nw_parameters_t _Nullable parameters);
NW_EXPORT void nw_browser_set_queue(nw_browser_t browser, dispatch_queue_t queue);
NW_EXPORT void nw_browser_set_state_changed_handler(nw_browser_t browser,
    nw_browser_state_changed_handler_t _Nullable handler);
NW_EXPORT void nw_browser_set_browse_results_changed_handler(nw_browser_t browser,
    nw_browser_browse_results_changed_handler_t _Nullable handler);
NW_EXPORT void nw_browser_start(nw_browser_t browser);
NW_EXPORT void nw_browser_cancel(nw_browser_t browser);

/* A result: its endpoint, its TXT record (or NULL), its interfaces (names). */
NW_EXPORT nw_browse_result_change_t nw_browse_result_get_changes(nw_browse_result_t _Nullable old_result,
    nw_browse_result_t _Nullable new_result);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t nw_browse_result_copy_endpoint(nw_browse_result_t result);
NW_EXPORT NW_RETURNS_RETAINED nw_txt_record_t _Nullable nw_browse_result_copy_txt_record_object(nw_browse_result_t result);
NW_EXPORT size_t nw_browse_result_get_interfaces_count(nw_browse_result_t result);
typedef bool (^nw_browse_result_enumerate_interface_t)(nw_interface_t interface);
NW_EXPORT void nw_browse_result_enumerate_interfaces(nw_browse_result_t result,
    NW_NOESCAPE nw_browse_result_enumerate_interface_t enumerator);

/* ------------------------------------------------ proxy configurations */

NW_OBJECT_DECL(nw_proxy_config);

NW_EXPORT NW_RETURNS_RETAINED nw_proxy_config_t nw_proxy_config_create_http_connect(nw_endpoint_t proxy_endpoint,
    nw_protocol_options_t _Nullable proxy_tls_options);
NW_EXPORT NW_RETURNS_RETAINED nw_endpoint_t nw_minkar_proxy_config_copy_endpoint(nw_proxy_config_t config);
NW_EXPORT bool nw_minkar_proxy_config_uses_tls(nw_proxy_config_t config);

__END_DECLS
NW_ASSUME_NONNULL_END

#endif /* __NETWORK_PRIVATE_H__ */
