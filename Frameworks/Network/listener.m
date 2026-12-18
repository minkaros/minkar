/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Listeners: a socket bound to a port (any port when none is given: the
 * kernel's), on IPv6 and IPv4 at once where it can. Each connection it
 * accepts is handed to the new connection handler, with the listener's
 * parameters, not started: the handler sets its queue and starts it, as
 * the documentation of nw_listener_set_new_connection_handler says. For
 * UDP, a new connection stands for each new remote address and port, and
 * the listener's socket carries its datagrams. With an advertise
 * descriptor, the service is registered with DNS-SD (dns_sd.h) once the
 * listener is ready.
 */

#include "internal.h"
#include <dns_sd.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <unistd.h>

struct nw_advertise_descriptor_s {
	NW_HEADER;
	char *name, *type, *domain;
	nw_txt_record_t txt;
};

NW_CLASS(nw_advertise_descriptor)

static void
nw_advertise_descriptor_finalize(nw_advertise_descriptor_t d)
{
	struct nw_advertise_descriptor_s *f = NW_FIELDS(nw_advertise_descriptor, d);
	free(f->name);
	free(f->type);
	free(f->domain);
	nw_release_opt(f->txt);
}

nw_advertise_descriptor_t
nw_advertise_descriptor_create_bonjour_service(const char *name, const char *type, const char *domain)
{
	nw_advertise_descriptor_t d = NW_ALLOC(nw_advertise_descriptor);
	struct nw_advertise_descriptor_s *f = NW_FIELDS(nw_advertise_descriptor, d);
	f->name = nw_strdup_opt(name);
	f->type = strdup(type);
	f->domain = nw_strdup_opt(domain);
	return d;
}

void
nw_advertise_descriptor_set_txt_record_object(nw_advertise_descriptor_t d, nw_txt_record_t txt)
{
	nw_set((void **)&NW_FIELDS(nw_advertise_descriptor, d)->txt, txt);
}

struct nw_listener_s {
	NW_HEADER;
	nw_parameters_t parameters;
	uint16_t port;
	dispatch_queue_t user_queue, queue;
	nw_listener_state_changed_handler_t state_handler;
	nw_listener_new_connection_handler_t connection_handler;
	nw_listener_state_t state;
	nw_advertise_descriptor_t advertise;
	DNSServiceRef registration;
	int fd;
	bool udp, started;
	dispatch_source_t source;
	CFMutableDictionaryRef udp_connections;	/* "address:port" -> nw_connection_t */
};

NW_CLASS(nw_listener)

static void
nw_listener_finalize(nw_listener_t listener)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	nw_release_opt(f->parameters);
	nw_release_opt(f->advertise);
	nw_set_block((void **)&f->state_handler, NULL);
	nw_set_block((void **)&f->connection_handler, NULL);
	if (f->queue)
		dispatch_release(f->queue);
	if (f->user_queue)
		dispatch_release(f->user_queue);
	if (f->udp_connections)
		CFRelease(f->udp_connections);
	if (f->fd >= 0)
		close(f->fd);
}

nw_listener_t
nw_listener_create_with_port(const char *port, nw_parameters_t parameters)
{
	char *end;
	unsigned long p = strtoul(port, &end, 10);
	if (*port == '\0' || *end != '\0' || p > 65535)
		return NULL;
	nw_listener_t listener = NW_ALLOC(nw_listener);
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	f->parameters = nw_parameters_copy(parameters);
	f->port = (uint16_t)p;
	f->fd = -1;
	nw_protocol_options_t transport = NW_FIELDS(nw_protocol_stack,
	    NW_FIELDS(nw_parameters, f->parameters)->stack)->transport;
	f->udp = transport && nw_options_kind(transport) == NW_PROTO_UDP;
	return listener;
}

nw_listener_t
nw_listener_create(nw_parameters_t parameters)
{
	return nw_listener_create_with_port("0", parameters);
}

int
nw_listener_udp_fd(nw_listener_t listener)
{
	return NW_FIELDS(nw_listener, listener)->fd;
}

void
nw_listener_set_queue(nw_listener_t listener, dispatch_queue_t queue)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	if (f->started)
		return;
	dispatch_retain(queue);
	if (f->user_queue)
		dispatch_release(f->user_queue);
	f->user_queue = queue;
}

void
nw_listener_set_state_changed_handler(nw_listener_t listener, nw_listener_state_changed_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_listener, listener)->state_handler, handler);
}

void
nw_listener_set_new_connection_handler(nw_listener_t listener, nw_listener_new_connection_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_listener, listener)->connection_handler, handler);
}

uint16_t
nw_listener_get_port(nw_listener_t listener)
{
	return NW_FIELDS(nw_listener, listener)->port;
}

static void DNSSD_API
nw_listener_registered(DNSServiceRef ref, DNSServiceFlags flags, DNSServiceErrorType err, const char *name,
    const char *type, const char *domain, void *context)
{
	(void)ref; (void)flags; (void)name; (void)type; (void)domain; (void)context;
	if (err != kDNSServiceErr_NoError)
		fprintf(stderr, "Network: registering the listener's service failed: %d\n", err);
}

/* On the queue. */
static void
nw_listener_register(nw_listener_t listener)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	if (f->registration) {
		DNSServiceRefDeallocate(f->registration);
		f->registration = NULL;
	}
	if (f->advertise == NULL || f->state != nw_listener_state_ready)
		return;
	struct nw_advertise_descriptor_s *a = NW_FIELDS(nw_advertise_descriptor, f->advertise);
	size_t txtlen = 0;
	uint8_t *txt = a->txt ? nw_txt_record_copy_wire(a->txt, &txtlen) : NULL;
	DNSServiceRef ref = NULL;
	DNSServiceErrorType err = DNSServiceRegister(&ref, 0, 0, a->name, a->type, a->domain, NULL, htons(f->port),
	    (uint16_t)txtlen, txt, nw_listener_registered, NULL);
	free(txt);
	if (err == kDNSServiceErr_NoError)
		err = DNSServiceSetDispatchQueue(ref, f->queue);
	if (err != kDNSServiceErr_NoError) {
		if (ref)
			DNSServiceRefDeallocate(ref);
		fprintf(stderr, "Network: registering the listener's service failed: %d\n", err);
		return;
	}
	f->registration = ref;
}

void
nw_listener_set_advertise_descriptor(nw_listener_t listener, nw_advertise_descriptor_t descriptor)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	if (!f->started) {
		nw_set((void **)&f->advertise, descriptor);
		return;
	}
	nw_retain_opt(descriptor);
	nw_retain(listener);
	dispatch_async(f->queue, ^{
		nw_set((void **)&f->advertise, descriptor);
		nw_listener_register(listener);
		nw_release_opt(descriptor);
		nw_release(listener);
	});
}

static void
nw_listener_set_state(nw_listener_t listener, nw_listener_state_t state, nw_error_t error)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	if (f->state == nw_listener_state_cancelled || f->state == nw_listener_state_failed)
		return;
	f->state = state;
	if (f->state_handler)
		f->state_handler(state, error);
	if (state == nw_listener_state_ready)
		nw_listener_register(listener);
	if (state == nw_listener_state_failed || state == nw_listener_state_cancelled) {
		if (f->registration) {
			DNSServiceRefDeallocate(f->registration);
			f->registration = NULL;
		}
		if (f->source) {
			dispatch_source_cancel(f->source);
			dispatch_release(f->source);
			f->source = NULL;
		} else if (f->fd >= 0) {
			close(f->fd);
		}
		f->fd = -1;
		/* Its UDP connections hold it: let them go. */
		if (f->udp_connections)
			CFDictionaryRemoveAllValues(f->udp_connections);
		nw_set_block((void **)&f->state_handler, NULL);
		nw_set_block((void **)&f->connection_handler, NULL);
		nw_release(listener);	/* start's */
	}
}

static void
nw_listener_accept(nw_listener_t listener)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	for (;;) {
		struct sockaddr_storage peer;
		socklen_t len = sizeof(peer);
		int fd = accept(f->fd, (struct sockaddr *)&peer, &len);
		if (fd < 0)
			return;
		if (f->connection_handler == NULL) {
			close(fd);
			continue;
		}
		struct sockaddr_storage local;
		socklen_t llen = sizeof(local);
		getsockname(fd, (struct sockaddr *)&local, &llen);
		nw_connection_t connection = nw_connection_create_inbound(fd, f->parameters, (struct sockaddr *)&peer,
		    (struct sockaddr *)&local);
		f->connection_handler(connection);
		nw_release(connection);
	}
}

static void
nw_listener_receive_udp(nw_listener_t listener)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	for (int i = 0; i < 64; i++) {
		uint8_t buf[65536];
		struct sockaddr_storage peer;
		socklen_t len = sizeof(peer);
		ssize_t n = recvfrom(f->fd, buf, sizeof(buf), 0, (struct sockaddr *)&peer, &len);
		if (n < 0)
			return;
		char *key = nw_sockaddr_copy_string((struct sockaddr *)&peer, true);
		if (key == NULL)
			continue;
		CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
		free(key);
		nw_connection_t connection = (nw_connection_t)CFDictionaryGetValue(f->udp_connections, k);
		if (connection == NULL || NW_FIELDS(nw_connection, connection)->state >= nw_connection_state_failed) {
			if (f->connection_handler == NULL) {
				CFRelease(k);
				continue;
			}
			connection = nw_connection_create_inbound_udp(listener, f->parameters, (struct sockaddr *)&peer);
			CFDictionarySetValue(f->udp_connections, k, connection);
			nw_release(connection);
			f->connection_handler(connection);
		}
		dispatch_data_t data = nw_data_create(buf, (size_t)n);
		nw_connection_udp_deliver(connection, data);
		nw_release(data);
		CFRelease(k);
	}
}

static int
nw_listener_bind(nw_listener_t listener, int *error)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	struct nw_parameters_s *p = NW_FIELDS(nw_parameters, f->parameters);
	int type = f->udp ? SOCK_DGRAM : SOCK_STREAM;
	int one = 1, zero = 0;
	const struct sockaddr *local = p->local_endpoint ? nw_endpoint_get_address(p->local_endpoint) : NULL;
	struct sockaddr_storage ss;
	memset(&ss, 0, sizeof(ss));
	int fd = -1;
	if (local) {
		memcpy(&ss, local, local->sa_len);
		if (ss.ss_family == AF_INET)
			((struct sockaddr_in *)&ss)->sin_port = htons(f->port);
		else if (ss.ss_family == AF_INET6)
			((struct sockaddr_in6 *)&ss)->sin6_port = htons(f->port);
		fd = socket(ss.ss_family, type, 0);
	} else {
		/* IPv6 and IPv4 on one socket; IPv4 alone if the system has no IPv6. */
		fd = socket(AF_INET6, type, 0);
		if (fd >= 0) {
			setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof(zero));
			struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)&ss;
			sin6->sin6_len = sizeof(*sin6);
			sin6->sin6_family = AF_INET6;
			sin6->sin6_addr = in6addr_any;
			sin6->sin6_port = htons(f->port);
		} else {
			fd = socket(AF_INET, type, 0);
			struct sockaddr_in *sin = (struct sockaddr_in *)&ss;
			sin->sin_len = sizeof(*sin);
			sin->sin_family = AF_INET;
			sin->sin_addr.s_addr = htonl(INADDR_ANY);
			sin->sin_port = htons(f->port);
		}
	}
	if (fd < 0) {
		*error = errno;
		return -1;
	}
	fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
	fcntl(fd, F_SETFD, FD_CLOEXEC);
	setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	if (p->reuse_local_address)
		setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &one, sizeof(one));
	if (p->required_interface) {
		int index = (int)if_nametoindex(p->required_interface);
		if (ss.ss_family == AF_INET6)
			setsockopt(fd, IPPROTO_IPV6, IPV6_BOUND_IF, &index, sizeof(index));
		else
			setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &index, sizeof(index));
	}
	if (bind(fd, (struct sockaddr *)&ss, ss.ss_len) < 0 || (!f->udp && listen(fd, 128) < 0)) {
		*error = errno;
		close(fd);
		return -1;
	}
	struct sockaddr_storage bound;
	socklen_t len = sizeof(bound);
	if (getsockname(fd, (struct sockaddr *)&bound, &len) == 0)
		f->port = ntohs(bound.ss_family == AF_INET6 ? ((struct sockaddr_in6 *)&bound)->sin6_port
		    : ((struct sockaddr_in *)&bound)->sin_port);
	return fd;
}

void
nw_listener_start(nw_listener_t listener)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	if (f->started || f->user_queue == NULL)
		return;
	f->started = true;
	f->queue = dispatch_queue_create_with_target("org.minkar.network.listener", DISPATCH_QUEUE_SERIAL,
	    f->user_queue);
	nw_retain(listener);	/* until it fails or is cancelled */
	dispatch_async(f->queue, ^{
		if (f->state == nw_listener_state_cancelled)
			return;
		int error = 0;
		int fd = nw_listener_bind(listener, &error);
		if (fd < 0) {
			nw_error_t e = nw_error_create_posix(error);
			nw_listener_set_state(listener, nw_listener_state_failed, e);
			nw_release(e);
			return;
		}
		f->fd = fd;
		if (f->udp)
			f->udp_connections = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
			    &nw_object_value_callbacks);
		f->source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)fd, 0, f->queue);
		bool udp = f->udp;
		dispatch_source_set_event_handler(f->source, ^{
			if (udp)
				nw_listener_receive_udp(listener);
			else
				nw_listener_accept(listener);
		});
		dispatch_source_set_cancel_handler(f->source, ^{
			close(fd);
		});
		dispatch_resume(f->source);
		nw_listener_set_state(listener, nw_listener_state_ready, NULL);
	});
}

void
nw_listener_cancel(nw_listener_t listener)
{
	struct nw_listener_s *f = NW_FIELDS(nw_listener, listener);
	if (!f->started) {
		f->state = nw_listener_state_cancelled;
		return;
	}
	dispatch_async(f->queue, ^{
		nw_listener_set_state(listener, nw_listener_state_cancelled, NULL);
	});
}
