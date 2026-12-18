/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The WebSocket layer, from RFC 6455: the opening handshake (section 4;
 * the GUID and the Sec-WebSocket-Accept computation of section 1.3) and
 * the framing (section 5). Each message goes up with a content context
 * whose WebSocket metadata gives its opcode; control frames (ping, pong,
 * close) are messages of their own. With auto reply ping set, a ping is
 * answered with a pong of the same data (section 5.5.2). A client masks
 * what it sends (section 5.3). A close frame is answered with one, and
 * ends the input.
 */

#include "internal.h"
#include <CommonCrypto/CommonDigest.h>
#include <ctype.h>

#define WS_GUID "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

struct nw_ws_state {
	bool server;
	bool open;		/* the handshake is done */
	bool close_sent, close_received;
	uint8_t *in;
	size_t in_length, in_capacity;
	char key[32];		/* the client's Sec-WebSocket-Key */
	/* The message coming in, across its frames. */
	nw_content_context_t in_context;
	nw_ws_opcode_t in_opcode;
	size_t in_message_size;
	/* The message going out, if it is sent in parts. */
	bool out_continuing;
};

static void
nw_ws_append(struct nw_ws_state *s, const void *bytes, size_t length)
{
	if (s->in_length + length > s->in_capacity) {
		s->in_capacity = (s->in_length + length) * 2 + 256;
		s->in = realloc(s->in, s->in_capacity);
	}
	memcpy(s->in + s->in_length, bytes, length);
	s->in_length += length;
}

static void
nw_ws_consume(struct nw_ws_state *s, size_t n)
{
	memmove(s->in, s->in + n, s->in_length - n);
	s->in_length -= n;
}

static void
nw_ws_base64(const uint8_t *in, size_t len, char *out)
{
	static const char table[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
	size_t o = 0;
	for (size_t i = 0; i < len; i += 3) {
		uint32_t v = (uint32_t)in[i] << 16;
		if (i + 1 < len) v |= (uint32_t)in[i + 1] << 8;
		if (i + 2 < len) v |= in[i + 2];
		out[o++] = table[(v >> 18) & 63];
		out[o++] = table[(v >> 12) & 63];
		out[o++] = i + 1 < len ? table[(v >> 6) & 63] : '=';
		out[o++] = i + 2 < len ? table[v & 63] : '=';
	}
	out[o] = '\0';
}

/* Sec-WebSocket-Accept for a key (RFC 6455, section 1.3). */
static void
nw_ws_accept(const char *key, char out[32])
{
	char buf[128];
	snprintf(buf, sizeof(buf), "%s%s", key, WS_GUID);
	uint8_t digest[CC_SHA1_DIGEST_LENGTH];
	CC_SHA1(buf, (CC_LONG)strlen(buf), digest);
	nw_ws_base64(digest, sizeof(digest), out);
}

static void
nw_ws_send_text(struct nw_layer *layer, const char *text)
{
	dispatch_data_t d = nw_data_create(text, strlen(text));
	nw_layer_output_down(layer, d, false);
	nw_release(d);
}

static void
nw_ws_fail(struct nw_layer *layer, int error)
{
	nw_error_t e = nw_error_create_posix(error);
	nw_layer_fail(layer, e);
	nw_release(e);
}

/* A header's value in an HTTP head (case-insensitive name), or false. */
static bool
nw_ws_header(const char *head, const char *name, char *value, size_t size)
{
	size_t nlen = strlen(name);
	for (const char *line = strstr(head, "\r\n"); line; line = strstr(line, "\r\n")) {
		line += 2;
		if (strncasecmp(line, name, nlen) == 0 && line[nlen] == ':') {
			const char *v = line + nlen + 1;
			while (*v == ' ' || *v == '\t')
				v++;
			const char *end = strstr(v, "\r\n");
			size_t len = end ? (size_t)(end - v) : strlen(v);
			while (len > 0 && (v[len - 1] == ' ' || v[len - 1] == '\t'))
				len--;
			if (len >= size)
				len = size - 1;
			memcpy(value, v, len);
			value[len] = '\0';
			return true;
		}
	}
	return false;
}

static bool
nw_ws_token(const char *list, const char *token)
{
	size_t tlen = strlen(token);
	for (const char *p = list; *p;) {
		while (*p == ' ' || *p == ',')
			p++;
		const char *end = p + strcspn(p, ",");
		const char *e = end;
		while (e > p && e[-1] == ' ')
			e--;
		if ((size_t)(e - p) == tlen && strncasecmp(p, token, tlen) == 0)
			return true;
		p = end;
	}
	return false;
}

static void
nw_ws_start(struct nw_layer *layer)
{
	struct nw_ws_state *s = calloc(1, sizeof(*s));
	layer->state = s;
	s->server = NW_FIELDS(nw_connection, layer->connection)->inbound;
	if (NW_FIELDS(nw_protocol_options, layer->options)->ws_version != nw_ws_version_13) {
		nw_ws_fail(layer, EPROTONOSUPPORT);
		return;
	}
	if (s->server)
		return;	/* the client speaks first */
	uint8_t nonce[16];
	arc4random_buf(nonce, sizeof(nonce));
	nw_ws_base64(nonce, sizeof(nonce), s->key);
	nw_endpoint_t e = NW_FIELDS(nw_connection, layer->connection)->endpoint;
	const char *path = "/";
	const char *url = nw_endpoint_get_url(e);
	if (url) {
		const char *p = strstr(url, "://");
		p = p ? strpbrk(p + 3, "/?") : NULL;
		if (p)
			path = p;
	}
	char host[300];
	if (nw_endpoint_get_hostname(e))
		snprintf(host, sizeof(host), "%s:%u", nw_endpoint_get_hostname(e), nw_endpoint_get_port(e));
	else {
		char *a = nw_endpoint_get_address(e) ? nw_sockaddr_copy_string(nw_endpoint_get_address(e), true) : NULL;
		strlcpy(host, a ? a : "localhost", sizeof(host));
		free(a);
	}
	char protocols[512] = "";
	CFArrayRef sub = NW_FIELDS(nw_protocol_options, layer->options)->subprotocols;
	if (sub && CFArrayGetCount(sub) > 0) {
		strlcpy(protocols, "Sec-WebSocket-Protocol: ", sizeof(protocols));
		for (CFIndex i = 0; i < CFArrayGetCount(sub); i++) {
			char p[128];
			CFStringGetCString(CFArrayGetValueAtIndex(sub, i), p, sizeof(p), kCFStringEncodingUTF8);
			if (i)
				strlcat(protocols, ", ", sizeof(protocols));
			strlcat(protocols, p, sizeof(protocols));
		}
		strlcat(protocols, "\r\n", sizeof(protocols));
	}
	char *request = NULL;
	asprintf(&request,
	    "GET %s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
	    "Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n%s\r\n",
	    path, host, s->key, protocols);
	nw_ws_send_text(layer, request);
	free(request);
}

/* One frame down (section 5.2); a client masks it. */
static void
nw_ws_send_frame(struct nw_layer *layer, bool fin, int opcode, dispatch_data_t payload)
{
	struct nw_ws_state *s = layer->state;
	size_t len = payload ? dispatch_data_get_size(payload) : 0;
	uint8_t head[14];
	size_t h = 0;
	head[h++] = (uint8_t)((fin ? 0x80 : 0) | (opcode & 0x0F));
	uint8_t mask_bit = s->server ? 0 : 0x80;
	if (len < 126) {
		head[h++] = mask_bit | (uint8_t)len;
	} else if (len <= 0xFFFF) {
		head[h++] = mask_bit | 126;
		head[h++] = (uint8_t)(len >> 8);
		head[h++] = (uint8_t)len;
	} else {
		head[h++] = mask_bit | 127;
		for (int i = 7; i >= 0; i--)
			head[h++] = (uint8_t)((uint64_t)len >> (8 * i));
	}
	uint8_t *frame = malloc(h + 4 + len + 1);
	memcpy(frame, head, h);
	uint8_t mask[4];
	if (!s->server) {
		arc4random_buf(mask, 4);
		memcpy(frame + h, mask, 4);
		h += 4;
	}
	__block size_t at = 0;
	if (payload)
		dispatch_data_apply(payload, ^bool(dispatch_data_t r, size_t o, const void *b, size_t l) {
			(void)r; (void)o;
			memcpy(frame + h + at, b, l);
			at += l;
			return true;
		});
	if (!s->server)
		for (size_t i = 0; i < len; i++)
			frame[h + i] ^= mask[i % 4];
	dispatch_data_t d = dispatch_data_create(frame, h + len, NULL, DISPATCH_DATA_DESTRUCTOR_FREE);
	nw_layer_output_down(layer, d, false);
	nw_release(d);
}

static void
nw_ws_send_close(struct nw_layer *layer, uint16_t code)
{
	struct nw_ws_state *s = layer->state;
	if (s->close_sent)
		return;
	s->close_sent = true;
	uint8_t b[2] = { (uint8_t)(code >> 8), (uint8_t)code };
	dispatch_data_t d = nw_data_create(b, code ? 2 : 0);
	nw_ws_send_frame(layer, true, nw_ws_opcode_close, d);
	nw_release(d);
}

static void
nw_ws_deliver(struct nw_layer *layer, nw_ws_opcode_t opcode, const uint8_t *bytes, size_t length,
    bool complete, uint16_t close_code)
{
	struct nw_ws_state *s = layer->state;
	nw_content_context_t context;
	bool control = opcode >= nw_ws_opcode_close;
	if (control || s->in_context == NULL) {
		context = nw_content_context_create("websocket");
		nw_protocol_metadata_t m = nw_ws_create_metadata(opcode);
		if (opcode == nw_ws_opcode_close)
			nw_ws_metadata_set_close_code(m, close_code);
		nw_content_context_set_metadata_for_protocol(context, m);
		nw_release(m);
		if (!control && !complete)
			s->in_context = nw_retain(context);
	} else {
		context = nw_retain(s->in_context);
	}
	if (!control && complete && s->in_context) {
		nw_release(s->in_context);
		s->in_context = NULL;
	}
	dispatch_data_t d = nw_data_create(bytes, length);
	nw_layer_input_up(layer, d, context, complete, false);
	nw_release(d);
	nw_release(context);
}

/* Parses the frames that are whole. */
static void
nw_ws_parse_frames(struct nw_layer *layer)
{
	struct nw_ws_state *s = layer->state;
	size_t max = NW_FIELDS(nw_protocol_options, layer->options)->maximum_message_size;
	while (s->in_length >= 2 && !s->close_received) {
		uint8_t *p = s->in;
		bool fin = (p[0] & 0x80) != 0;
		int opcode = p[0] & 0x0F;
		bool masked = (p[1] & 0x80) != 0;
		uint64_t len = p[1] & 0x7F;
		size_t h = 2;
		if (len == 126) {
			if (s->in_length < 4)
				return;
			len = ((uint64_t)p[2] << 8) | p[3];
			h = 4;
		} else if (len == 127) {
			if (s->in_length < 10)
				return;
			len = 0;
			for (int i = 0; i < 8; i++)
				len = (len << 8) | p[2 + i];
			h = 10;
		}
		if ((p[0] & 0x70) || (s->server && !masked) || (opcode >= 8 && (!fin || len > 125)) ||
		    (opcode != 0 && opcode != 1 && opcode != 2 && opcode < 8) || opcode > 10 ||
		    (opcode == 0 && s->in_context == NULL) || ((opcode == 1 || opcode == 2) && s->in_context)) {
			nw_ws_send_close(layer, 1002);	/* protocol error (section 7.4.1) */
			nw_ws_fail(layer, EPROTO);
			return;
		}
		if (max && opcode < 8 && s->in_message_size + len > max) {
			nw_ws_send_close(layer, 1009);	/* message too big */
			nw_ws_fail(layer, EMSGSIZE);
			return;
		}
		size_t mh = masked ? 4 : 0;
		if (s->in_length < h + mh + len)
			return;
		uint8_t *payload = p + h + mh;
		if (masked)
			for (uint64_t i = 0; i < len; i++)
				payload[i] ^= p[h + (i % 4)];
		size_t total = h + mh + (size_t)len;
		if (opcode < 8) {
			nw_ws_opcode_t op = opcode == 0 ? s->in_opcode : (nw_ws_opcode_t)opcode;
			if (opcode != 0) {
				s->in_opcode = op;
				s->in_message_size = 0;
			}
			s->in_message_size += (size_t)len;
			nw_ws_deliver(layer, op, payload, (size_t)len, fin, 0);
		} else if (opcode == nw_ws_opcode_ping) {
			if (NW_FIELDS(nw_protocol_options, layer->options)->auto_reply_ping && !s->close_sent) {
				dispatch_data_t d = nw_data_create(payload, (size_t)len);
				nw_ws_send_frame(layer, true, nw_ws_opcode_pong, d);
				nw_release(d);
			}
			nw_ws_deliver(layer, nw_ws_opcode_ping, payload, (size_t)len, true, 0);
		} else if (opcode == nw_ws_opcode_pong) {
			nw_ws_deliver(layer, nw_ws_opcode_pong, payload, (size_t)len, true, 0);
		} else {	/* close */
			uint16_t code = len >= 2 ? (uint16_t)((payload[0] << 8) | payload[1]) : 1005;
			s->close_received = true;
			nw_ws_deliver(layer, nw_ws_opcode_close, len >= 2 ? payload + 2 : payload,
			    len >= 2 ? (size_t)len - 2 : 0, true, code);
			nw_ws_send_close(layer, code == 1005 ? 1000 : code);
			nw_content_context_t final = nw_minkar_content_context_final_message();
			nw_layer_input_up(layer, NULL, final, true, true);
			nw_release(final);
		}
		if (NW_FIELDS(nw_connection, layer->connection)->fd < 0)
			return;
		nw_ws_consume(s, total);
	}
}

static void
nw_ws_handshake(struct nw_layer *layer)
{
	struct nw_ws_state *s = layer->state;
	uint8_t *end = NULL;
	for (size_t i = 3; i < s->in_length; i++)
		if (memcmp(s->in + i - 3, "\r\n\r\n", 4) == 0) {
			end = s->in + i + 1;
			break;
		}
	if (end == NULL) {
		if (s->in_length > 16384)
			nw_ws_fail(layer, EPROTO);
		return;
	}
	size_t hlen = (size_t)(end - s->in);
	char *head = malloc(hlen + 1);
	memcpy(head, s->in, hlen);
	head[hlen] = '\0';
	nw_ws_consume(s, hlen);
	char value[256], accept[32];
	if (s->server) {
		char upgrade[64] = "", version[16] = "";
		if (strncmp(head, "GET ", 4) != 0 || !nw_ws_header(head, "Sec-WebSocket-Key", s->key, sizeof(s->key)) ||
		    !nw_ws_header(head, "Upgrade", upgrade, sizeof(upgrade)) || !nw_ws_token(upgrade, "websocket") ||
		    !nw_ws_header(head, "Sec-WebSocket-Version", version, sizeof(version)) || strcmp(version, "13") != 0) {
			nw_ws_send_text(layer, "HTTP/1.1 400 Bad Request\r\nSec-WebSocket-Version: 13\r\n"
			    "Content-Length: 0\r\n\r\n");
			free(head);
			nw_ws_fail(layer, EPROTO);
			return;
		}
		/* The first of the client's subprotocols that the options accept. */
		char chosen[160] = "";
		CFArrayRef sub = NW_FIELDS(nw_protocol_options, layer->options)->subprotocols;
		if (sub && nw_ws_header(head, "Sec-WebSocket-Protocol", value, sizeof(value)))
			for (CFIndex i = 0; i < CFArrayGetCount(sub) && !chosen[0]; i++) {
				char p[128];
				CFStringGetCString(CFArrayGetValueAtIndex(sub, i), p, sizeof(p), kCFStringEncodingUTF8);
				if (nw_ws_token(value, p))
					snprintf(chosen, sizeof(chosen), "Sec-WebSocket-Protocol: %s\r\n", p);
			}
		nw_ws_accept(s->key, accept);
		char *response = NULL;
		asprintf(&response, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
		    "Connection: Upgrade\r\nSec-WebSocket-Accept: %s\r\n%s\r\n", accept, chosen);
		nw_ws_send_text(layer, response);
		free(response);
	} else {
		nw_ws_accept(s->key, accept);
		int status = 0;
		sscanf(head, "HTTP/1.%*d %d", &status);
		if (status != 101 || !nw_ws_header(head, "Sec-WebSocket-Accept", value, sizeof(value)) ||
		    strcmp(value, accept) != 0) {
			free(head);
			nw_ws_fail(layer, status == 101 ? EPROTO : ECONNREFUSED);
			return;
		}
	}
	free(head);
	s->open = true;
	nw_layer_ready(layer);
}

static void
nw_ws_input(struct nw_layer *layer, dispatch_data_t data, bool eof)
{
	struct nw_ws_state *s = layer->state;
	if (s == NULL)
		return;
	dispatch_data_apply(data, ^bool(dispatch_data_t r, size_t o, const void *b, size_t l) {
		(void)r; (void)o;
		nw_ws_append(s, b, l);
		return true;
	});
	if (!s->open)
		nw_ws_handshake(layer);
	if (s->open)
		nw_ws_parse_frames(layer);
	if (eof && !s->close_received) {
		s->close_received = true;
		nw_content_context_t final = nw_minkar_content_context_final_message();
		nw_layer_input_up(layer, NULL, final, true, true);
		nw_release(final);
	}
}

static void
nw_ws_output(struct nw_layer *layer, dispatch_data_t data, nw_content_context_t context, bool is_complete)
{
	struct nw_ws_state *s = layer->state;
	if (s == NULL || !s->open || s->close_sent)
		return;
	nw_ws_opcode_t opcode = nw_ws_opcode_binary;
	uint16_t close_code = 1000;
	if (context) {
		nw_protocol_metadata_t m = nw_content_context_copy_protocol_metadata(context,
		    nw_definition_shared(NW_PROTO_WS));
		if (m) {
			if (nw_ws_metadata_get_opcode(m) != nw_ws_opcode_invalid)
				opcode = nw_ws_metadata_get_opcode(m);
			if (nw_ws_metadata_get_close_code(m))
				close_code = nw_ws_metadata_get_close_code(m);
			nw_release(m);
		}
	}
	if (opcode == nw_ws_opcode_close) {
		s->close_sent = true;
		size_t len = dispatch_data_get_size(data);
		uint8_t b[2] = { (uint8_t)(close_code >> 8), (uint8_t)close_code };
		dispatch_data_t code = nw_data_create(b, 2);
		dispatch_data_t payload = nw_data_concat(code, len ? data : NULL);
		nw_ws_send_frame(layer, true, nw_ws_opcode_close, payload);
		nw_release(payload);
		nw_release(code);
		return;
	}
	if (opcode >= nw_ws_opcode_close) {
		nw_ws_send_frame(layer, true, opcode, data);
	} else {
		nw_ws_send_frame(layer, is_complete, s->out_continuing ? nw_ws_opcode_cont : opcode, data);
		s->out_continuing = !is_complete;
	}
	if (is_complete && (context == NULL || nw_content_context_get_is_final(context))) {
		nw_ws_send_close(layer, 1000);
		nw_layer_output_down(layer, NULL, true);
	}
}

static void
nw_ws_stop(struct nw_layer *layer)
{
	struct nw_ws_state *s = layer->state;
	if (s && s->open && !s->close_sent &&
	    NW_FIELDS(nw_connection, layer->connection)->state == nw_connection_state_cancelled)
		nw_ws_send_close(layer, 1001);	/* going away */
}

static void
nw_ws_finalize(struct nw_layer *layer)
{
	struct nw_ws_state *s = layer->state;
	if (s == NULL)
		return;
	nw_release_opt(s->in_context);
	free(s->in);
	free(s);
}

const struct nw_layer_ops nw_ws_layer_ops = {
	.start = nw_ws_start,
	.input = nw_ws_input,
	.output = nw_ws_output,
	.stop = nw_ws_stop,
	.finalize = nw_ws_finalize,
};
