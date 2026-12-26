/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The TLS layer, on Security's Secure Transport (SSLCreateContext,
 * SSLSetIOFuncs, SSLHandshake, SSLRead, SSLWrite, SSLClose), whose I/O
 * functions read what came from below and write down the stack. A client
 * checks the server's certificate against the system's anchors for the
 * endpoint's host name (or the server name its options give), as Secure
 * Transport does by default.
 *
 * What a program set through the options' sec_protocol_options (versions,
 * ciphersuites, pre-shared keys, the local identity, whether the peer
 * must authenticate, the verify and challenge blocks) is applied to each
 * connection's context by Security (_sec_protocol_options_configure). A
 * server needs its identity (sec_protocol_options_set_local_identity) or
 * pre-shared keys; without them its connections fail. When the handshake
 * stops for the verify block (the peer's certificates) or the challenge
 * block (the server asked for the client's), the block runs on its queue
 * and the handshake goes on, on the connection's queue, once it answers;
 * a verify block that answers false fails the connection. The metadata
 * gives the peer's certificates (sec_protocol_metadata_access_peer_
 * certificate_chain).
 */

#include "internal.h"
#include <Security/SecureTransport.h>

struct nw_tls_state {
	SSLContextRef context;
	uint8_t *in;		/* ciphertext from below, not read yet */
	size_t in_length, in_capacity;
	bool handshaken, eof, closed;
	bool verify, challenge;	/* the handshake stops for the program's blocks */
	bool waiting;		/* for a block's answer */
};

static void nw_tls_pump(struct nw_layer *layer);

static OSStatus
nw_tls_read(SSLConnectionRef connection, void *data, size_t *length)
{
	struct nw_layer *layer = (struct nw_layer *)(uintptr_t)connection;
	struct nw_tls_state *s = layer->state;
	size_t want = *length;
	size_t n = want < s->in_length ? want : s->in_length;
	memcpy(data, s->in, n);
	memmove(s->in, s->in + n, s->in_length - n);
	s->in_length -= n;
	*length = n;
	if (n < want)
		return s->eof ? errSSLClosedGraceful : errSSLWouldBlock;
	return noErr;
}

static OSStatus
nw_tls_write(SSLConnectionRef connection, const void *data, size_t *length)
{
	struct nw_layer *layer = (struct nw_layer *)(uintptr_t)connection;
	dispatch_data_t d = nw_data_create(data, *length);
	nw_layer_output_down(layer, d, false);
	nw_release(d);
	return noErr;
}

static bool
nw_tls_is_server(struct nw_layer *layer)
{
	return NW_FIELDS(nw_connection, layer->connection)->inbound;
}

static void
nw_tls_fail(struct nw_layer *layer, OSStatus status)
{
	nw_error_t error = nw_minkar_error_create(nw_error_domain_tls, (int)status);
	nw_layer_fail(layer, error);
	nw_release(error);
}

static bool
nw_tls_is_over(struct nw_layer *layer)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, layer->connection);
	return f->state == nw_connection_state_cancelled || f->state == nw_connection_state_failed || f->fd < 0;
}

static sec_protocol_metadata_t
nw_tls_copy_sec_metadata(struct nw_layer *layer, nw_protocol_metadata_t *metadata)
{
	*metadata = nw_tls_layer_copy_metadata(layer);
	return nw_tls_copy_sec_protocol_metadata(*metadata);
}

/* The handshake stopped for the verify block: it is given the peer's trust,
   and the connection goes on only if it answers true. */
static void
nw_tls_ask_verify(struct nw_layer *layer)
{
	struct nw_tls_state *s = layer->state;
	nw_connection_t connection = nw_retain(layer->connection);
	nw_protocol_metadata_t metadata = NULL;
	sec_protocol_metadata_t sec_metadata = nw_tls_copy_sec_metadata(layer, &metadata);
	sec_protocol_options_t options = nw_tls_copy_sec_protocol_options(layer->options);
	SecTrustRef trust = NULL;
	(void)SSLCopyPeerTrust(s->context, &trust);
	s->waiting = true;
	_sec_protocol_options_verify(options, sec_metadata, trust, ^(bool result) {
		dispatch_async(NW_FIELDS(nw_connection, connection)->queue, ^{
			s->waiting = false;
			if (!nw_tls_is_over(layer)) {
				if (result)
					nw_tls_pump(layer);
				else
					nw_tls_fail(layer, errSSLBadCert);
			}
			nw_release(connection);
		});
	});
	if (trust)
		CFRelease(trust);
	nw_release(options);
	nw_release(sec_metadata);
	nw_release(metadata);
}

/* The server asked for the client's certificate: the challenge block
   chooses the identity, or none. */
static void
nw_tls_ask_challenge(struct nw_layer *layer)
{
	struct nw_tls_state *s = layer->state;
	nw_connection_t connection = nw_retain(layer->connection);
	nw_protocol_metadata_t metadata = NULL;
	sec_protocol_metadata_t sec_metadata = nw_tls_copy_sec_metadata(layer, &metadata);
	sec_protocol_options_t options = nw_tls_copy_sec_protocol_options(layer->options);
	s->waiting = true;
	_sec_protocol_options_challenge(options, sec_metadata, ^(SecIdentityRef identity) {
		if (identity)
			CFRetain(identity);
		dispatch_async(NW_FIELDS(nw_connection, connection)->queue, ^{
			s->waiting = false;
			if (!nw_tls_is_over(layer)) {
				OSStatus status = noErr;
				if (identity) {
					CFArrayRef array = CFArrayCreate(NULL, (const void **)&identity, 1, &kCFTypeArrayCallBacks);
					status = SSLSetCertificate(s->context, array);
					CFRelease(array);
				}
				if (status == noErr)
					nw_tls_pump(layer);
				else
					nw_tls_fail(layer, status);
			}
			if (identity)
				CFRelease(identity);
			nw_release(connection);
		});
	});
	nw_release(options);
	nw_release(sec_metadata);
	nw_release(metadata);
}

/* Decrypts what can be, and passes it up. */
static void
nw_tls_pump(struct nw_layer *layer)
{
	struct nw_tls_state *s = layer->state;
	if (s->waiting)
		return;
	if (!s->handshaken) {
		OSStatus status = SSLHandshake(s->context);
		if (status == errSSLWouldBlock)
			return;
		if (status == errSSLPeerAuthCompleted && s->verify) {
			nw_tls_ask_verify(layer);
			return;
		}
		if (status == errSSLClientCertRequested && s->challenge) {
			nw_tls_ask_challenge(layer);
			return;
		}
		if (status != noErr) {
			nw_tls_fail(layer, status);
			return;
		}
		s->handshaken = true;
		nw_layer_ready(layer);
		if (!layer->ready)
			return;
	}
	for (;;) {
		uint8_t buf[16384];
		size_t got = 0;
		OSStatus status = SSLRead(s->context, buf, sizeof(buf), &got);
		if (got > 0) {
			dispatch_data_t d = nw_data_create(buf, got);
			nw_content_context_t context = nw_minkar_content_context_default_stream();
			nw_layer_input_up(layer, d, context, false, false);
			nw_release(context);
			nw_release(d);
			if (NW_FIELDS(nw_connection, layer->connection)->fd < 0)
				return;
			continue;
		}
		if (status == errSSLWouldBlock && !s->eof)
			return;
		if (status == errSSLClosedGraceful || status == errSSLClosedNoNotify ||
		    (status == errSSLWouldBlock && s->eof)) {
			if (!s->closed) {
				s->closed = true;
				nw_content_context_t final = nw_minkar_content_context_final_message();
				nw_layer_input_up(layer, dispatch_data_empty, final, true, true);
				nw_release(final);
			}
			return;
		}
		if (status != noErr) {
			nw_tls_fail(layer, status);
			return;
		}
		return;
	}
}

static void
nw_tls_start(struct nw_layer *layer)
{
	struct nw_tls_state *s = calloc(1, sizeof(*s));
	layer->state = s;
	bool server = nw_tls_is_server(layer);
	s->context = SSLCreateContext(NULL, server ? kSSLServerSide : kSSLClientSide, kSSLStreamType);
	if (s->context == NULL) {
		nw_tls_fail(layer, errSecAllocate);
		return;
	}
	SSLSetIOFuncs(s->context, nw_tls_read, nw_tls_write);
	SSLSetConnection(s->context, (SSLConnectionRef)layer);
	if (!server) {
		const char *name = NW_FIELDS(nw_protocol_options, layer->options)->server_name;
		nw_endpoint_t e = NW_FIELDS(nw_connection, layer->connection)->endpoint;
		if (name == NULL && (nw_endpoint_get_type(e) == nw_endpoint_type_host ||
		    nw_endpoint_get_type(e) == nw_endpoint_type_url))
			name = nw_endpoint_get_hostname(e);
		if (name)
			SSLSetPeerDomainName(s->context, name, strlen(name));
	}
	sec_protocol_options_t options = nw_tls_copy_sec_protocol_options(layer->options);
	OSStatus status = _sec_protocol_options_configure(options, s->context, server, &s->verify, &s->challenge);
	nw_release(options);
	if (status != noErr) {
		nw_tls_fail(layer, status);
		return;
	}
	nw_tls_pump(layer);
}

static void
nw_tls_input(struct nw_layer *layer, dispatch_data_t data, bool eof)
{
	struct nw_tls_state *s = layer->state;
	if (s == NULL || s->context == NULL)
		return;
	size_t size = dispatch_data_get_size(data);
	if (s->in_length + size > s->in_capacity) {
		size_t capacity = (s->in_length + size) * 2;
		uint8_t *in = realloc(s->in, capacity);
		if (in == NULL) {
			nw_tls_fail(layer, errSecAllocate);
			return;
		}
		s->in = in;
		s->in_capacity = capacity;
	}
	dispatch_data_apply(data, ^bool(dispatch_data_t region, size_t offset, const void *buffer, size_t length) {
		(void)region; (void)offset;
		memcpy(s->in + s->in_length, buffer, length);
		s->in_length += length;
		return true;
	});
	if (eof)
		s->eof = true;
	nw_tls_pump(layer);
}

static void
nw_tls_output(struct nw_layer *layer, dispatch_data_t data, nw_content_context_t context, bool is_complete)
{
	struct nw_tls_state *s = layer->state;
	if (s == NULL || !s->handshaken)
		return;
	__block OSStatus status = noErr;
	dispatch_data_apply(data, ^bool(dispatch_data_t region, size_t offset, const void *buffer, size_t length) {
		(void)region; (void)offset;
		size_t done = 0;
		while (done < length) {
			size_t n = 0;
			status = SSLWrite(s->context, (const uint8_t *)buffer + done, length - done, &n);
			if (status != noErr && status != errSSLWouldBlock)
				return false;
			done += n;
			if (n == 0)
				break;
		}
		return true;
	});
	if (status != noErr && status != errSSLWouldBlock) {
		nw_tls_fail(layer, status);
		return;
	}
	if (is_complete && (context == NULL || nw_content_context_get_is_final(context))) {
		SSLClose(s->context);
		nw_layer_output_down(layer, NULL, true);
	}
}

static void
nw_tls_stop(struct nw_layer *layer)
{
	struct nw_tls_state *s = layer->state;
	if (s && s->context && s->handshaken && !s->closed &&
	    NW_FIELDS(nw_connection, layer->connection)->state == nw_connection_state_cancelled) {
		s->closed = true;
		SSLClose(s->context);	/* close_notify, written before the socket closes */
	}
}

static void
nw_tls_finalize(struct nw_layer *layer)
{
	struct nw_tls_state *s = layer->state;
	if (s == NULL)
		return;
	if (s->context)
		CFRelease(s->context);
	free(s->in);
	free(s);
}

nw_protocol_metadata_t
nw_tls_layer_copy_metadata(struct nw_layer *layer)
{
	nw_protocol_metadata_t metadata = nw_metadata_create(nw_definition_shared(NW_PROTO_TLS));
	struct nw_tls_state *s = layer->state;
	if (s && s->context && s->handshaken) {
		SSLProtocol version = kSSLProtocolUnknown;
		SSLCipherSuite cipher = 0;
		SSLGetNegotiatedProtocolVersion(s->context, &version);
		SSLGetNegotiatedCipher(s->context, &cipher);
		NW_FIELDS(nw_protocol_metadata, metadata)->tls_version = (int)version;
		NW_FIELDS(nw_protocol_metadata, metadata)->tls_cipher = (uint16_t)cipher;
	}
	CFArrayRef certificates = NULL;
	if (s && s->context && SSLCopyPeerCertificates(s->context, &certificates) == noErr && certificates) {
		sec_protocol_metadata_t sec_metadata = nw_tls_copy_sec_protocol_metadata(metadata);
		_sec_protocol_metadata_set_peer_certificates(sec_metadata, certificates);
		nw_release(sec_metadata);
		CFRelease(certificates);
	}
	return metadata;
}

const struct nw_layer_ops nw_tls_layer_ops = {
	.start = nw_tls_start,
	.input = nw_tls_input,
	.output = nw_tls_output,
	.stop = nw_tls_stop,
	.finalize = nw_tls_finalize,
};
