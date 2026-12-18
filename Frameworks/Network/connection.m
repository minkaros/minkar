/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Connections: a socket (TCP or UDP) and, above it, the application
 * protocols of the parameters' stack (TLS, WebSocket, framers), each a
 * layer (internal.h). Everything runs on the connection's own serial
 * queue, which targets the queue the client gave, so the handlers are
 * called there, as the documentation of nw_connection_set_queue says.
 *
 * States, as the documentation describes them: a connection is preparing
 * while it resolves its endpoint and connects; waiting, with the error,
 * when it could not (it is tried again by nw_connection_restart); ready
 * when its protocols are; failed when one of them fails; cancelled after
 * nw_connection_cancel. A started connection keeps itself alive until it
 * is cancelled or fails.
 */

#include "internal.h"
#include <dns_sd.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/un.h>
#include <unistd.h>

NW_CLASS(nw_connection)

static void nw_connection_teardown(nw_connection_t connection);
static void nw_connection_connect_next(nw_connection_t connection);
static void nw_connection_process_receives(nw_connection_t connection);
static void nw_connection_socket_flush(nw_connection_t connection);

struct nw_pending_send {
	struct nw_pending_send *next;
	dispatch_data_t data;
	nw_content_context_t context;
	bool is_complete;
	nw_connection_send_completion_t completion;
	bool idempotent;
};

/* Sends made before the connection is ready, in order. */
struct nw_connection_extra {
	struct nw_pending_send *head, *tail;
	DNSServiceRef resolve;
	uint64_t generation;	/* of the connection attempt */
	dispatch_data_t udp_partial;	/* a datagram being sent in parts */
	bool candidates_own;	/* one address of ours, not getaddrinfo's list */
};

static struct nw_connection_extra *
X(nw_connection_t connection)
{
	return (struct nw_connection_extra *)(NW_FIELDS(nw_connection, connection) + 1);
}

static void
nw_connection_free_candidates(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->candidates) {
		if (X(connection)->candidates_own)
			free(f->candidates);
		else
			freeaddrinfo(f->candidates);
	}
	f->candidates = f->candidate = NULL;
	X(connection)->candidates_own = false;
}

static void
nw_connection_finalize(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	nw_release_opt(f->endpoint);
	nw_release_opt(f->parameters);
	nw_release_opt(f->error);
	nw_release_opt(f->last_attempt_error);
	nw_release_opt(f->udp_listener);
	nw_set_block((void **)&f->state_handler, NULL);
	if (f->queue)
		dispatch_release(f->queue);
	if (f->user_queue)
		dispatch_release(f->user_queue);
	nw_connection_free_candidates(connection);
	nw_release_opt(X(connection)->udp_partial);
	if (f->fd >= 0 && f->udp_listener == NULL)
		close(f->fd);
	for (struct nw_layer *l = f->top; l;) {
		struct nw_layer *below = l->below;
		if (l->ops->finalize)
			l->ops->finalize(l);
		nw_release_opt(l->options);
		free(l);
		l = below;
	}
}

static nw_connection_t
nw_connection_alloc(nw_endpoint_t endpoint, nw_parameters_t parameters)
{
	nw_connection_t connection = (nw_connection_t)_os_object_alloc(
	    (const void *)[OS_OBJECT_CLASS(nw_connection) class],
	    sizeof(struct nw_connection_s) + sizeof(struct nw_connection_extra));
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	f->endpoint = nw_retain(endpoint);
	f->parameters = nw_parameters_copy(parameters);
	f->fd = -1;
	nw_protocol_options_t transport = NW_FIELDS(nw_protocol_stack,
	    NW_FIELDS(nw_parameters, f->parameters)->stack)->transport;
	f->udp = transport && nw_options_kind(transport) == NW_PROTO_UDP;
	return connection;
}

nw_connection_t
nw_connection_create(nw_endpoint_t endpoint, nw_parameters_t parameters)
{
	return nw_connection_alloc(endpoint, parameters);
}

nw_connection_t
nw_connection_create_inbound(int fd, nw_parameters_t parameters, const struct sockaddr *peer,
    const struct sockaddr *local)
{
	nw_endpoint_t endpoint = nw_endpoint_create_address(peer);
	nw_connection_t connection = nw_connection_alloc(endpoint, parameters);
	nw_release(endpoint);
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	f->inbound = true;
	f->fd = fd;
	memcpy(&f->peer, peer, peer->sa_len);
	if (local)
		memcpy(&f->local, local, local->sa_len);
	return connection;
}

nw_connection_t
nw_connection_create_inbound_udp(nw_listener_t listener, nw_parameters_t parameters, const struct sockaddr *peer)
{
	nw_connection_t connection = nw_connection_create_inbound(nw_listener_udp_fd(listener), parameters, peer, NULL);
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	f->udp = true;
	f->udp_listener = nw_retain(listener);
	socklen_t len = sizeof(f->local);
	getsockname(f->fd, (struct sockaddr *)&f->local, &len);
	return connection;
}

nw_endpoint_t
nw_connection_copy_endpoint(nw_connection_t connection)
{
	return nw_retain(NW_FIELDS(nw_connection, connection)->endpoint);
}

nw_parameters_t
nw_connection_copy_parameters(nw_connection_t connection)
{
	return nw_retain(NW_FIELDS(nw_connection, connection)->parameters);
}

dispatch_queue_t
nw_connection_queue(nw_connection_t connection)
{
	return NW_FIELDS(nw_connection, connection)->queue;
}

nw_endpoint_t
nw_connection_remote_endpoint(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->peer.ss_family)
		return nw_endpoint_create_address((struct sockaddr *)&f->peer);
	return nw_retain(f->endpoint);
}

nw_endpoint_t
nw_connection_local_endpoint(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	return f->local.ss_family ? nw_endpoint_create_address((struct sockaddr *)&f->local) : NULL;
}

nw_path_t
nw_connection_copy_current_path(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->state != nw_connection_state_ready || f->peer.ss_family == 0)
		return NULL;
	nw_endpoint_t local = nw_connection_local_endpoint(connection);
	nw_endpoint_t remote = nw_connection_remote_endpoint(connection);
	nw_path_t path = nw_path_create_for_connection(f->local.ss_family ? (struct sockaddr *)&f->local : NULL,
	    (struct sockaddr *)&f->peer, local, remote);
	nw_release_opt(local);
	nw_release_opt(remote);
	return path;
}

void
nw_connection_set_queue(nw_connection_t connection, dispatch_queue_t queue)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->started)
		return;
	dispatch_retain(queue);
	if (f->user_queue)
		dispatch_release(f->user_queue);
	f->user_queue = queue;
}

void
nw_connection_set_state_changed_handler(nw_connection_t connection, nw_connection_state_changed_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_connection, connection)->state_handler, handler);
}

/* On the queue. */
static void
nw_connection_set_state(nw_connection_t connection, nw_connection_state_t state, nw_error_t error)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->state == nw_connection_state_cancelled || f->state == nw_connection_state_failed)
		return;
	f->state = state;
	nw_set((void **)&f->error, error);
	if (f->state_handler)
		f->state_handler(state, error);
	if (state == nw_connection_state_ready) {
		/* What was sent before: now. */
		struct nw_connection_extra *x = X(connection);
		struct nw_pending_send *p = x->head;
		x->head = x->tail = NULL;
		while (p) {
			struct nw_pending_send *next = p->next;
			if (f->state == nw_connection_state_ready)
				nw_connection_send(connection, p->data, p->context, p->is_complete, p->completion);
			else if (p->completion) {
				nw_error_t e = nw_error_create_posix(ECANCELED);
				p->completion(e);
				nw_release(e);
			}
			nw_release_opt(p->data);
			nw_release(p->context);
			nw_set_block((void **)&p->completion, NULL);
			free(p);
			p = next;
		}
		nw_connection_process_receives(connection);
	}
	if (state == nw_connection_state_failed || state == nw_connection_state_cancelled)
		nw_connection_teardown(connection);
}

static void
nw_connection_fail(nw_connection_t connection, nw_error_t error)
{
	nw_connection_set_state(connection, nw_connection_state_failed, error);
}

/* ------------------------------------------------------------ layers */

void
nw_layer_ready(struct nw_layer *layer)
{
	if (layer->ready)
		return;
	layer->ready = true;
	if (layer->above)
		layer->above->ops->start(layer->above);
	else
		nw_connection_set_state(layer->connection, nw_connection_state_ready, NULL);
}

void
nw_layer_fail(struct nw_layer *layer, nw_error_t error)
{
	nw_connection_fail(layer->connection, error);
}

static void
nw_connection_deliver(nw_connection_t connection, dispatch_data_t data, nw_content_context_t context,
    bool is_complete, bool eof)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (data && dispatch_data_get_size(data) > 0) {
		/* Part of the message before it: joined. */
		if (f->in_tail && f->in_tail->context == context && !f->in_tail->is_complete) {
			dispatch_data_t joined = nw_data_concat(f->in_tail->data, data);
			nw_release(f->in_tail->data);
			f->in_tail->data = joined;
			f->in_tail->is_complete = is_complete;
		} else {
			struct nw_inbound *in = calloc(1, sizeof(*in));
			in->data = nw_retain(data);
			in->context = nw_retain(context);
			in->is_complete = is_complete;
			if (f->in_tail)
				f->in_tail->next = in;
			else
				f->in_head = in;
			f->in_tail = in;
		}
	} else if (is_complete && f->in_tail && f->in_tail->context == context && !f->in_tail->is_complete) {
		f->in_tail->is_complete = true;
	} else if (is_complete && !eof && context) {
		/* An empty complete message (a framer's, a WebSocket control frame). */
		struct nw_inbound *in = calloc(1, sizeof(*in));
		in->data = nw_retain(dispatch_data_empty);
		in->context = nw_retain(context);
		in->is_complete = true;
		if (f->in_tail)
			f->in_tail->next = in;
		else
			f->in_head = in;
		f->in_tail = in;
	}
	if (eof)
		f->in_eof = true;
	nw_connection_process_receives(connection);
}

void
nw_layer_input_up(struct nw_layer *from, dispatch_data_t data, nw_content_context_t context,
    bool is_complete, bool eof)
{
	if (from->above) {
		from->above->ops->input(from->above, data ? data : dispatch_data_empty, eof);
		return;
	}
	nw_connection_deliver(from->connection, data, context, is_complete, eof);
}

/* --------------------------------------------------------- the socket */

static void
nw_connection_socket_enqueue(nw_connection_t connection, dispatch_data_t data, bool fin,
    nw_connection_send_completion_t completion)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	struct nw_outbound *o = calloc(1, sizeof(*o));
	o->data = data ? nw_retain(data) : NULL;
	o->shutdown_after = fin;
	nw_set_block((void **)&o->completion, completion);
	if (f->out_tail)
		f->out_tail->next = o;
	else
		f->out_head = o;
	f->out_tail = o;
	nw_connection_socket_flush(connection);
}

void
nw_layer_output_down(struct nw_layer *from, dispatch_data_t data, bool is_complete)
{
	if (from->below) {
		/* Between layers, bytes: complete means the end of the stream. */
		from->below->ops->output(from->below, data ? data : dispatch_data_empty, NULL, is_complete);
		return;
	}
	nw_connection_socket_enqueue(from->connection, data, is_complete, NULL);
}

static void
nw_outbound_free(struct nw_outbound *o, nw_error_t error)
{
	if (o->completion) {
		o->completion(error);
		nw_set_block((void **)&o->completion, NULL);
	}
	nw_release_opt(o->data);
	free(o);
}

static void
nw_connection_socket_flush(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->fd < 0)
		return;
	while (f->out_head) {
		struct nw_outbound *o = f->out_head;
		size_t size = o->data ? dispatch_data_get_size(o->data) : 0;
		if (f->udp) {
			if (size > 0 || o->data) {
				const void *bytes;
				size_t len;
				dispatch_data_t map = dispatch_data_create_map(o->data ? o->data : dispatch_data_empty,
				    &bytes, &len);
				ssize_t n;
				if (f->udp_listener)
					n = sendto(f->fd, bytes, len, 0, (struct sockaddr *)&f->peer, f->peer.ss_len);
				else
					n = send(f->fd, bytes, len, 0);
				dispatch_release(map);
				if (n < 0 && (errno == EAGAIN || errno == ENOBUFS))
					break;
				if (n < 0) {
					nw_error_t e = nw_error_create_posix(errno);
					f->out_head = o->next;
					if (f->out_head == NULL)
						f->out_tail = NULL;
					nw_outbound_free(o, e);
					nw_release(e);
					continue;
				}
			}
		} else {
			while (o->offset < size) {
				dispatch_data_t rest = dispatch_data_create_subrange(o->data, o->offset, size - o->offset);
				const void *bytes;
				size_t len;
				dispatch_data_t map = dispatch_data_create_map(rest, &bytes, &len);
				ssize_t n = write(f->fd, bytes, len);
				int err = errno;
				dispatch_release(map);
				dispatch_release(rest);
				if (n < 0) {
					if (err == EAGAIN || err == EINTR)
						goto wait;
					nw_error_t e = nw_error_create_posix(err);
					nw_connection_fail(connection, e);
					nw_release(e);
					return;
				}
				o->offset += (size_t)n;
			}
			if (o->shutdown_after)
				shutdown(f->fd, SHUT_WR);
		}
		f->out_head = o->next;
		if (f->out_head == NULL)
			f->out_tail = NULL;
		nw_outbound_free(o, NULL);
	}
	if (f->write_source && !f->write_suspended) {
		dispatch_suspend(f->write_source);
		f->write_suspended = true;
	}
	return;
wait:
	if (f->write_source && f->write_suspended) {
		dispatch_resume(f->write_source);
		f->write_suspended = false;
	}
}

static void
nw_connection_socket_input(nw_connection_t connection, dispatch_data_t data, bool eof)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->bottom) {
		f->bottom->ops->input(f->bottom, data, eof);
		return;
	}
	if (f->udp) {
		nw_content_context_t context = nw_minkar_content_context_default_message();
		nw_connection_deliver(connection, data, context, true, false);
		nw_release(context);
	} else {
		nw_content_context_t context = eof ? nw_minkar_content_context_final_message()
		    : nw_minkar_content_context_default_stream();
		nw_connection_deliver(connection, data, context, eof, eof);
		nw_release(context);
	}
}

void
nw_connection_udp_deliver(nw_connection_t connection, dispatch_data_t data)
{
	dispatch_async(NW_FIELDS(nw_connection, connection)->queue ? NW_FIELDS(nw_connection, connection)->queue
	    : dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
		struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
		if (f->state == nw_connection_state_ready || f->state == nw_connection_state_preparing)
			nw_connection_socket_input(connection, data, false);
	});
}

static const struct nw_layer_ops *
nw_layer_ops_for(nw_proto_kind_t kind)
{
	switch (kind) {
	case NW_PROTO_TLS: return &nw_tls_layer_ops;
	case NW_PROTO_WS: return &nw_ws_layer_ops;
	case NW_PROTO_FRAMER: return &nw_framer_layer_ops;
	default: return NULL;
	}
}

/* The socket is connected: watch it, build the layers and start them from the bottom. */
static void
nw_connection_socket_ready(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->local.ss_family == 0) {
		socklen_t len = sizeof(f->local);
		getsockname(f->fd, (struct sockaddr *)&f->local, &len);
	}
	if (f->peer.ss_family == 0) {
		socklen_t len = sizeof(f->peer);
		getpeername(f->fd, (struct sockaddr *)&f->peer, &len);
	}
	if (f->udp_listener == NULL) {
		int fd = f->fd;
		bool udp = f->udp;
		f->read_source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)fd, 0, f->queue);
		dispatch_source_set_event_handler(f->read_source, ^{
			struct nw_connection_s *g = NW_FIELDS(nw_connection, connection);
			if (g->fd < 0)
				return;
			for (int i = 0; i < 16 && g->fd >= 0; i++) {
				uint8_t buf[65536];
				ssize_t n = udp ? recv(fd, buf, sizeof(buf), 0) : read(fd, buf, sizeof(buf));
				if (n > 0) {
					dispatch_data_t data = nw_data_create(buf, (size_t)n);
					nw_connection_socket_input(connection, data, false);
					nw_release(data);
					continue;
				}
				if (n == 0 && !udp) {
					dispatch_source_cancel(g->read_source);
					nw_connection_socket_input(connection, dispatch_data_empty, true);
				} else if (n < 0 && errno != EAGAIN && errno != EINTR && !udp) {
					nw_error_t e = nw_error_create_posix(errno);
					nw_connection_fail(connection, e);
					nw_release(e);
				}
				break;
			}
		});
		dispatch_resume(f->read_source);
		f->write_source = dispatch_source_create(DISPATCH_SOURCE_TYPE_WRITE, (uintptr_t)fd, 0, f->queue);
		dispatch_source_set_event_handler(f->write_source, ^{
			nw_connection_socket_flush(connection);
		});
		f->write_suspended = true;	/* created suspended */
	}
	/* The application protocols, from the top. */
	CFArrayRef app = NW_FIELDS(nw_protocol_stack, NW_FIELDS(nw_parameters, f->parameters)->stack)->application;
	struct nw_layer *above = NULL;
	for (CFIndex i = 0; i < CFArrayGetCount(app); i++) {
		nw_protocol_options_t options = (nw_protocol_options_t)CFArrayGetValueAtIndex(app, i);
		const struct nw_layer_ops *ops = nw_layer_ops_for(nw_options_kind(options));
		if (ops == NULL)
			continue;
		struct nw_layer *layer = calloc(1, sizeof(*layer));
		layer->ops = ops;
		layer->connection = connection;
		layer->options = nw_retain(options);
		layer->above = above;
		if (above)
			above->below = layer;
		else
			f->top = layer;
		above = layer;
	}
	f->bottom = above;
	if (f->bottom)
		f->bottom->ops->start(f->bottom);
	else
		nw_connection_set_state(connection, nw_connection_state_ready, NULL);
}

/* ------------------------------------------------------ connecting */

static void
nw_connection_apply_socket_options(nw_connection_t connection, int fd)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	int one = 1;
	fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
	fcntl(fd, F_SETFD, FD_CLOEXEC);
	setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
	nw_protocol_options_t transport = NW_FIELDS(nw_protocol_stack,
	    NW_FIELDS(nw_parameters, f->parameters)->stack)->transport;
	if (transport && !f->udp) {
		struct nw_protocol_options_s *t = NW_FIELDS(nw_protocol_options, transport);
		if (t->no_delay)
			setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
		if (t->keepalive)
			setsockopt(fd, SOL_SOCKET, SO_KEEPALIVE, &one, sizeof(one));
	}
	if (NW_FIELDS(nw_parameters, f->parameters)->reuse_local_address) {
		setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
		setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &one, sizeof(one));
	}
}

static void
nw_connection_attempt_failed(nw_connection_t connection, int error)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->write_source) {
		dispatch_source_cancel(f->write_source);
		if (f->write_suspended)
			dispatch_resume(f->write_source);
		dispatch_release(f->write_source);
		f->write_source = NULL;
	}
	if (f->fd >= 0) {
		close(f->fd);
		f->fd = -1;
	}
	nw_error_t e = nw_error_create_posix(error);
	nw_set((void **)&f->last_attempt_error, e);
	nw_release(e);
	f->candidate = f->candidate ? f->candidate->ai_next : NULL;
	nw_connection_connect_next(connection);
}

static void
nw_connection_connect_next(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->state != nw_connection_state_preparing)
		return;
	for (; f->candidate; f->candidate = f->candidate->ai_next) {
		struct addrinfo *ai = f->candidate;
		int fd = socket(ai->ai_family, f->udp ? SOCK_DGRAM : SOCK_STREAM, 0);
		if (fd < 0)
			continue;
		nw_connection_apply_socket_options(connection, fd);
		nw_endpoint_t local = NW_FIELDS(nw_parameters, f->parameters)->local_endpoint;
		if (local && nw_endpoint_get_address(local) &&
		    nw_endpoint_get_address(local)->sa_family == ai->ai_family)
			bind(fd, nw_endpoint_get_address(local), nw_endpoint_get_address(local)->sa_len);
		const char *ifname = NW_FIELDS(nw_parameters, f->parameters)->required_interface;
		if (ifname) {
			int index = (int)if_nametoindex(ifname);
			if (ai->ai_family == AF_INET)
				setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &index, sizeof(index));
			else if (ai->ai_family == AF_INET6)
				setsockopt(fd, IPPROTO_IPV6, IPV6_BOUND_IF, &index, sizeof(index));
		}
		f->fd = fd;
		memcpy(&f->peer, ai->ai_addr, ai->ai_addrlen);
		if (connect(fd, ai->ai_addr, ai->ai_addrlen) == 0) {
			nw_connection_socket_ready(connection);
			return;
		}
		if (errno != EINPROGRESS) {
			int err = errno;
			close(fd);
			f->fd = -1;
			memset(&f->peer, 0, sizeof(f->peer));
			nw_error_t e = nw_error_create_posix(err);
			nw_set((void **)&f->last_attempt_error, e);
			nw_release(e);
			continue;
		}
		/* Connecting: the socket becomes writable when it is done. */
		f->write_source = dispatch_source_create(DISPATCH_SOURCE_TYPE_WRITE, (uintptr_t)fd, 0, f->queue);
		f->write_suspended = false;
		uint64_t generation = X(connection)->generation;
		dispatch_source_set_event_handler(f->write_source, ^{
			struct nw_connection_s *g = NW_FIELDS(nw_connection, connection);
			if (X(connection)->generation != generation || g->fd != fd)
				return;
			int err = 0;
			socklen_t len = sizeof(err);
			getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len);
			if (err) {
				memset(&g->peer, 0, sizeof(g->peer));
				nw_connection_attempt_failed(connection, err);
				return;
			}
			dispatch_source_cancel(g->write_source);
			dispatch_release(g->write_source);
			g->write_source = NULL;
			nw_connection_socket_ready(connection);
		});
		dispatch_resume(f->write_source);
		return;
	}
	/* No address left. */
	nw_error_t error = f->last_attempt_error ? nw_retain(f->last_attempt_error) : nw_error_create_posix(ENETUNREACH);
	nw_connection_set_state(connection, nw_connection_state_waiting, error);
	nw_release(error);
}

static void
nw_connection_resolve_host(nw_connection_t connection, const char *host, const char *port, const char *ifname)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	char *h = strdup(host), *p = strdup(port);
	char *ifn = nw_strdup_opt(ifname);
	bool udp = f->udp;
	uint64_t generation = X(connection)->generation;
	nw_retain(connection);
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		struct addrinfo hints, *result = NULL;
		memset(&hints, 0, sizeof(hints));
		hints.ai_family = AF_UNSPEC;
		hints.ai_socktype = udp ? SOCK_DGRAM : SOCK_STREAM;
		hints.ai_flags = AI_ADDRCONFIG | AI_DEFAULT;
		int rc = getaddrinfo(h, p, &hints, &result);
		if (result && ifn) {
			/* A link-local IPv6 address needs its interface. */
			for (struct addrinfo *ai = result; ai; ai = ai->ai_next)
				if (ai->ai_family == AF_INET6 &&
				    ((struct sockaddr_in6 *)(void *)ai->ai_addr)->sin6_scope_id == 0)
					((struct sockaddr_in6 *)(void *)ai->ai_addr)->sin6_scope_id = if_nametoindex(ifn);
		}
		free(h);
		free(p);
		free(ifn);
		dispatch_async(f->queue, ^{
			if (X(connection)->generation == generation && f->state == nw_connection_state_preparing) {
				if (rc != 0 || result == NULL) {
					/* As a DNS error (dns_sd.h's codes), as the documentation's NWError.dns. */
					nw_error_t error = nw_minkar_error_create(nw_error_domain_dns,
					    rc == EAI_NONAME ? kDNSServiceErr_NoSuchRecord : kDNSServiceErr_Unknown);
					if (result)
						freeaddrinfo(result);
					nw_connection_set_state(connection, nw_connection_state_waiting, error);
					nw_release(error);
				} else {
					nw_connection_free_candidates(connection);
					f->candidates = f->candidate = result;
					nw_connection_connect_next(connection);
				}
			} else if (result) {
				freeaddrinfo(result);
			}
			nw_release(connection);
		});
	});
}

static void DNSSD_API
nw_connection_resolve_reply(DNSServiceRef ref, DNSServiceFlags flags, uint32_t ifindex, DNSServiceErrorType err,
    const char *fullname, const char *target, uint16_t port, uint16_t txtlen, const unsigned char *txt, void *ctx)
{
	(void)flags; (void)fullname; (void)txtlen; (void)txt;
	nw_connection_t connection = ctx;
	struct nw_connection_extra *x = X(connection);
	if (x->resolve == ref) {
		DNSServiceRefDeallocate(ref);
		x->resolve = NULL;
	}
	if (err != kDNSServiceErr_NoError) {
		nw_error_t error = nw_minkar_error_create(nw_error_domain_dns, err);
		nw_connection_set_state(connection, nw_connection_state_waiting, error);
		nw_release(error);
		nw_release(connection);
		return;
	}
	char portstr[8], ifname[IF_NAMESIZE];
	snprintf(portstr, sizeof(portstr), "%u", ntohs(port));
	nw_connection_resolve_host(connection, target, portstr,
	    ifindex ? if_indextoname(ifindex, ifname) : NULL);
	nw_release(connection);
}

static void
nw_connection_begin(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	X(connection)->generation++;
	nw_set((void **)&f->last_attempt_error, NULL);
	nw_connection_set_state(connection, nw_connection_state_preparing, NULL);
	if (f->inbound) {
		if (f->udp_listener == NULL)
			nw_connection_apply_socket_options(connection, f->fd);
		nw_connection_socket_ready(connection);
		return;
	}
	nw_endpoint_t e = f->endpoint;
	switch (nw_endpoint_get_type(e)) {
	case nw_endpoint_type_address: {
		const struct sockaddr *sa = nw_endpoint_get_address(e);
		struct addrinfo *ai = calloc(1, sizeof(*ai) + sizeof(struct sockaddr_storage));
		ai->ai_family = sa->sa_family;
		ai->ai_addr = (struct sockaddr *)(ai + 1);
		ai->ai_addrlen = sa->sa_len;
		memcpy(ai->ai_addr, sa, sa->sa_len);
		/* One block of ours (freed with free), kept while it is tried. */
		nw_connection_free_candidates(connection);
		f->candidates = f->candidate = ai;
		X(connection)->candidates_own = true;
		nw_connection_connect_next(connection);
		return;
	}
	case nw_endpoint_type_host:
	case nw_endpoint_type_url:
		nw_connection_resolve_host(connection, nw_endpoint_get_hostname(e), NW_FIELDS(nw_endpoint, e)->port,
		    nw_minkar_endpoint_get_interface_name(e));
		return;
	case nw_endpoint_type_bonjour_service: {
		DNSServiceRef ref = NULL;
		const char *ifname = nw_minkar_endpoint_get_interface_name(e);
		nw_retain(connection);
		DNSServiceErrorType err = DNSServiceResolve(&ref, 0, ifname ? if_nametoindex(ifname) : 0,
		    nw_endpoint_get_bonjour_service_name(e), nw_endpoint_get_bonjour_service_type(e),
		    nw_endpoint_get_bonjour_service_domain(e), nw_connection_resolve_reply, connection);
		if (err == kDNSServiceErr_NoError)
			err = DNSServiceSetDispatchQueue(ref, f->queue);
		if (err != kDNSServiceErr_NoError) {
			if (ref)
				DNSServiceRefDeallocate(ref);
			nw_release(connection);
			nw_error_t error = nw_minkar_error_create(nw_error_domain_dns, err);
			nw_connection_set_state(connection, nw_connection_state_waiting, error);
			nw_release(error);
			return;
		}
		X(connection)->resolve = ref;
		return;
	}
	default: {
		nw_error_t error = nw_error_create_posix(EINVAL);
		nw_connection_fail(connection, error);
		nw_release(error);
		return;
	}
	}
}

void
nw_connection_start(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->started || f->user_queue == NULL)
		return;
	f->started = true;
	f->queue = dispatch_queue_create_with_target("org.minkar.network.connection", DISPATCH_QUEUE_SERIAL,
	    f->user_queue);
	nw_retain(connection);	/* until it fails or is cancelled */
	dispatch_async(f->queue, ^{
		nw_connection_begin(connection);
	});
}

void
nw_connection_restart(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (!f->started)
		return;
	dispatch_async(f->queue, ^{
		if (f->state == nw_connection_state_waiting && !f->inbound) {
			nw_connection_free_candidates(connection);
			nw_connection_begin(connection);
		}
	});
}

/* After failed or cancelled: everything stops, and what waits gets its error. */
static void
nw_connection_teardown(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	struct nw_connection_extra *x = X(connection);
	x->generation++;
	if (x->resolve) {
		DNSServiceRefDeallocate(x->resolve);
		x->resolve = NULL;
		nw_release(connection);
	}
	for (struct nw_layer *l = f->top; l; l = l->below)
		if (l->ops->stop)
			l->ops->stop(l);
	if (f->read_source) {
		dispatch_source_cancel(f->read_source);
		dispatch_release(f->read_source);
		f->read_source = NULL;
	}
	if (f->write_source) {
		dispatch_source_cancel(f->write_source);
		if (f->write_suspended)
			dispatch_resume(f->write_source);
		dispatch_release(f->write_source);
		f->write_source = NULL;
	}
	if (f->fd >= 0 && f->udp_listener == NULL) {
		/* Writes queued before a cancel go out first, as far as the socket takes them. */
		if (f->state == nw_connection_state_cancelled)
			nw_connection_socket_flush(connection);
		int fd = f->fd;
		f->fd = -1;
		close(fd);
	}
	f->fd = -1;
	nw_error_t error = f->error ? nw_retain(f->error) : nw_error_create_posix(ECANCELED);
	while (f->out_head) {
		struct nw_outbound *o = f->out_head;
		f->out_head = o->next;
		nw_outbound_free(o, error);
	}
	f->out_tail = NULL;
	struct nw_pending_send *p = x->head;
	x->head = x->tail = NULL;
	while (p) {
		struct nw_pending_send *next = p->next;
		if (p->completion)
			p->completion(error);
		nw_release_opt(p->data);
		nw_release(p->context);
		nw_set_block((void **)&p->completion, NULL);
		free(p);
		p = next;
	}
	while (f->recv_head) {
		struct nw_pending_receive *r = f->recv_head;
		f->recv_head = r->next;
		r->completion(NULL, NULL, false, error);
		nw_set_block((void **)&r->completion, NULL);
		free(r);
	}
	f->recv_tail = NULL;
	while (f->in_head) {
		struct nw_inbound *in = f->in_head;
		f->in_head = in->next;
		nw_release(in->data);
		nw_release(in->context);
		free(in);
	}
	f->in_tail = NULL;
	nw_release(error);
	nw_set_block((void **)&f->state_handler, NULL);
	nw_release(connection);	/* start's */
}

void
nw_connection_cancel(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (!f->started) {
		f->state = nw_connection_state_cancelled;
		return;
	}
	dispatch_async(f->queue, ^{
		if (f->state == nw_connection_state_cancelled || f->state == nw_connection_state_failed)
			return;
		nw_connection_set_state(connection, nw_connection_state_cancelled, NULL);
	});
}

void
nw_connection_force_cancel(nw_connection_t connection)
{
	nw_connection_cancel(connection);
}

/* ------------------------------------------------------------- sending */

void
nw_connection_send(nw_connection_t connection, dispatch_data_t content, nw_content_context_t context,
    bool is_complete, nw_connection_send_completion_t completion)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->state == nw_connection_state_cancelled || f->state == nw_connection_state_failed || !f->started) {
		if (completion && f->queue) {
			nw_connection_send_completion_t c = Block_copy(completion);
			dispatch_async(f->queue, ^{
				nw_error_t e = nw_error_create_posix(f->state == nw_connection_state_failed ? EPIPE : ECANCELED);
				c(e);
				nw_release(e);
				Block_release(c);
			});
		}
		return;
	}
	nw_retain(connection);
	nw_retain_opt(content);
	nw_retain(context);
	nw_connection_send_completion_t c = completion ? Block_copy(completion) : NULL;
	dispatch_async(f->queue, ^{
		if (f->state != nw_connection_state_ready &&
		    f->state != nw_connection_state_cancelled && f->state != nw_connection_state_failed) {
			struct nw_pending_send *p = calloc(1, sizeof(*p));
			p->data = nw_retain_opt(content);
			p->context = nw_retain(context);
			p->is_complete = is_complete;
			nw_set_block((void **)&p->completion, c);
			struct nw_connection_extra *x = X(connection);
			if (x->tail)
				x->tail->next = p;
			else
				x->head = p;
			x->tail = p;
		} else if (f->state != nw_connection_state_ready || f->fd < 0) {
			if (c) {
				nw_error_t e = nw_error_create_posix(ECANCELED);
				c(e);
				nw_release(e);
			}
		} else {
			bool fin = is_complete && nw_content_context_get_is_final(context) && !f->udp;
			dispatch_data_t data = content ? content : dispatch_data_empty;
			if (f->top) {
				/* Each layer passes the end of a final message down itself. */
				f->top->ops->output(f->top, data, context, is_complete);
				/* After what the layers wrote: the completion. */
				nw_connection_socket_enqueue(connection, NULL, false, c);
			} else if (f->udp) {
				/* A datagram is sent whole: the parts of an incomplete one wait. */
				struct nw_connection_extra *x = X(connection);
				dispatch_data_t joined = nw_data_concat(x->udp_partial, data);
				nw_release_opt(x->udp_partial);
				x->udp_partial = NULL;
				if (is_complete) {
					nw_connection_socket_enqueue(connection, joined, false, c);
					nw_release(joined);
				} else {
					x->udp_partial = joined;
					if (c) {
						c(NULL);
					}
				}
			} else {
				nw_connection_socket_enqueue(connection, data, fin, c);
			}
		}
		if (c)
			Block_release(c);
		nw_release_opt(content);
		nw_release(context);
		nw_release(connection);
	});
}

/* ----------------------------------------------------------- receiving */

static void
nw_connection_enqueue_receive(nw_connection_t connection, uint32_t minimum, uint32_t maximum, bool message,
    nw_connection_receive_completion_t completion)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (!f->started || f->state == nw_connection_state_cancelled || f->state == nw_connection_state_failed) {
		if (f->queue) {
			nw_connection_receive_completion_t c = Block_copy(completion);
			dispatch_async(f->queue, ^{
				nw_error_t e = f->error ? nw_retain(f->error) : nw_error_create_posix(ECANCELED);
				c(NULL, NULL, false, e);
				nw_release(e);
				Block_release(c);
			});
		}
		return;
	}
	struct nw_pending_receive *r = calloc(1, sizeof(*r));
	r->minimum = minimum;
	r->maximum = maximum ? maximum : UINT32_MAX;
	r->message = message;
	nw_set_block((void **)&r->completion, completion);
	nw_retain(connection);
	dispatch_async(f->queue, ^{
		if (f->state == nw_connection_state_cancelled || f->state == nw_connection_state_failed) {
			nw_error_t e = f->error ? nw_retain(f->error) : nw_error_create_posix(ECANCELED);
			r->completion(NULL, NULL, false, e);
			nw_release(e);
			nw_set_block((void **)&r->completion, NULL);
			free(r);
		} else {
			if (f->recv_tail)
				f->recv_tail->next = r;
			else
				f->recv_head = r;
			f->recv_tail = r;
			nw_connection_process_receives(connection);
		}
		nw_release(connection);
	});
}

void
nw_connection_receive(nw_connection_t connection, uint32_t minimum, uint32_t maximum,
    nw_connection_receive_completion_t completion)
{
	nw_connection_enqueue_receive(connection, minimum, maximum, false, completion);
}

void
nw_connection_receive_message(nw_connection_t connection, nw_connection_receive_completion_t completion)
{
	nw_connection_enqueue_receive(connection, 1, UINT32_MAX, true, completion);
}

static void
nw_connection_pop_inbound(struct nw_connection_s *f)
{
	struct nw_inbound *in = f->in_head;
	f->in_head = in->next;
	if (f->in_head == NULL)
		f->in_tail = NULL;
	nw_release(in->data);
	nw_release(in->context);
	free(in);
}

static void
nw_connection_complete_receive(struct nw_connection_s *f, dispatch_data_t data, nw_content_context_t context,
    bool is_complete)
{
	struct nw_pending_receive *r = f->recv_head;
	f->recv_head = r->next;
	if (f->recv_head == NULL)
		f->recv_tail = NULL;
	r->completion(data, context, is_complete, NULL);
	nw_set_block((void **)&r->completion, NULL);
	free(r);
}

static void
nw_connection_process_receives(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	if (f->state != nw_connection_state_ready)
		return;
	while (f->recv_head) {
		struct nw_pending_receive *r = f->recv_head;
		struct nw_inbound *in = f->in_head;
		if (in == NULL) {
			if (!f->in_eof)
				return;
			/* The peer finished: no more content. */
			nw_content_context_t final = nw_minkar_content_context_final_message();
			nw_connection_complete_receive(f, NULL, final, true);
			nw_release(final);
			continue;
		}
		size_t size = dispatch_data_get_size(in->data);
		bool complete = in->is_complete || (f->in_eof && in->next == NULL);
		if (r->message) {
			if (!complete)
				return;
			dispatch_data_t data = nw_retain(in->data);
			nw_content_context_t context = nw_retain(in->context);
			nw_connection_pop_inbound(f);
			nw_connection_complete_receive(f, size ? data : NULL, context, true);
			nw_release(data);
			nw_release(context);
			continue;
		}
		if (size < r->minimum && !complete)
			return;
		if (size > r->maximum) {
			dispatch_data_t head = dispatch_data_create_subrange(in->data, 0, r->maximum);
			dispatch_data_t rest = dispatch_data_create_subrange(in->data, r->maximum, size - r->maximum);
			nw_release(in->data);
			in->data = rest;
			nw_content_context_t context = nw_retain(in->context);
			nw_connection_complete_receive(f, head, context, false);
			nw_release(head);
			nw_release(context);
			continue;
		}
		dispatch_data_t data = nw_retain(in->data);
		nw_content_context_t context = nw_retain(in->context);
		nw_connection_pop_inbound(f);
		nw_connection_complete_receive(f, size ? data : NULL, context, complete);
		nw_release(data);
		nw_release(context);
	}
}

/* ------------------------------------------------------------ metadata */

nw_protocol_metadata_t
nw_connection_copy_protocol_metadata(nw_connection_t connection, nw_protocol_definition_t definition)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	for (struct nw_layer *l = f->top; l; l = l->below) {
		if (NW_FIELDS(nw_protocol_options, l->options)->definition != definition)
			continue;
		if (nw_options_kind(l->options) == NW_PROTO_TLS)
			return nw_tls_layer_copy_metadata(l);
		return nw_metadata_create(definition);
	}
	nw_protocol_options_t transport = NW_FIELDS(nw_protocol_stack,
	    NW_FIELDS(nw_parameters, f->parameters)->stack)->transport;
	if (transport && NW_FIELDS(nw_protocol_options, transport)->definition == definition)
		return nw_metadata_create(definition);
	return NULL;
}

char *
nw_connection_copy_description(nw_connection_t connection)
{
	struct nw_connection_s *f = NW_FIELDS(nw_connection, connection);
	static const char *states[] = { "invalid", "waiting", "preparing", "ready", "failed", "cancelled" };
	char *where = NULL;
	nw_endpoint_t e = f->endpoint;
	switch (nw_endpoint_get_type(e)) {
	case nw_endpoint_type_address:
		where = nw_sockaddr_copy_string(nw_endpoint_get_address(e), true);
		break;
	case nw_endpoint_type_host:
	case nw_endpoint_type_url:
		asprintf(&where, "%s:%s", nw_endpoint_get_hostname(e), NW_FIELDS(nw_endpoint, e)->port);
		break;
	case nw_endpoint_type_bonjour_service:
		asprintf(&where, "%s.%s%s", nw_endpoint_get_bonjour_service_name(e),
		    nw_endpoint_get_bonjour_service_type(e), nw_endpoint_get_bonjour_service_domain(e));
		break;
	default:
		where = strdup("?");
	}
	char *s = NULL;
	asprintf(&s, "[%s %s%s, %s]", where ? where : "?", f->udp ? "udp" : "tcp",
	    f->top ? " with application protocols" : "", states[f->state]);
	free(where);
	return s;
}
