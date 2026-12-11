/*
 * Copyright 2014-2015 iXsystems, Inc.
 * Copyright 2026 Zoe Knox
 * All rights reserved
 * Modifications Copyright (c) 2026 The Minkar contributors
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted providing that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
 * DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
 * STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING
 * IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
 * POSSIBILITY OF SUCH DAMAGE.
 *
 */

#include <sys/types.h>
#include "xpc/xpc.h"
#include "xpc_internal.h"
#include "mpack.h"

/*
 * MessagePack extension types for the XPC types it has no format for.
 * (Integers: MessagePack sends a non-negative int64 as unsigned; the
 * getters accept either.)
 */
#define	XPC_MPACK_EXT_UUID	1	/* 16 bytes */
#define	XPC_MPACK_EXT_DATE	2	/* int64 nanoseconds, big-endian */
/*
 * Minkar: rights the message carries as port descriptors; the payload is
 * the index (4 bytes, big-endian) in the message's resources.
 */
#define	XPC_MPACK_EXT_ENDPOINT	3	/* a send right */
#define	XPC_MPACK_EXT_FD	4	/* a fileport */
#define	XPC_MPACK_EXT_RECEIVE	5	/* a receive right */
#define	XPC_MPACK_EXT_SHMEM	6	/* a memory entry: index, then 8-byte size */

extern int fileport_makeport(int, mach_port_t *);
extern int fileport_makefd(mach_port_t);

static void
write_index(mpack_writer_t *writer, int8_t type, size_t index)
{
	char be[4] = { (char)(index >> 24), (char)(index >> 16), (char)(index >> 8), (char)index };

	mpack_write_ext(writer, type, be, sizeof(be));
}

static struct xpc_resource *
read_resource(const char *data, size_t length)
{
	size_t index;

	if (length != 4 || _xpc_resources == NULL)
		return (NULL);
	index = ((size_t)(uint8_t)data[0] << 24) | ((size_t)(uint8_t)data[1] << 16) |
	    ((size_t)(uint8_t)data[2] << 8) | (uint8_t)data[3];
	if (index >= _xpc_resources->count)
		return (NULL);
	return (&_xpc_resources->items[index]);
}

static struct xpc_object *
mpack2xpc_extension(int8_t type, const char *data, size_t length)
{
	switch (type) {
	case XPC_MPACK_EXT_UUID:
		if (length != sizeof(uuid_t))
			return (NULL);
		return (xpc_uuid_create((const unsigned char *)data));

	case XPC_MPACK_EXT_DATE: {
		uint64_t v = 0;

		if (length != sizeof(v))
			return (NULL);
		for (size_t i = 0; i < sizeof(v); i++)
			v = v << 8 | (uint8_t)data[i];
		return (xpc_date_create((int64_t)v));
	}

	case XPC_MPACK_EXT_ENDPOINT:
	case XPC_MPACK_EXT_RECEIVE: {
		struct xpc_resource *res = read_resource(data, length);
		xpc_u val;

		/* The right must be what the tag says: the object releases it so. */
		if (res == NULL || res->xr_disposition != (type == XPC_MPACK_EXT_RECEIVE ?
		    MACH_MSG_TYPE_PORT_RECEIVE : MACH_MSG_TYPE_PORT_SEND))
			return (NULL);
		val.port = res->xr_port;
		res->xr_port = MACH_PORT_NULL;		/* the object has it */
		return (_xpc_prim_create_flags(_XPC_TYPE_ENDPOINT, val, 0,
		    type == XPC_MPACK_EXT_RECEIVE ? _XPC_PORT_RECEIVE : 0));
	}

	case XPC_MPACK_EXT_SHMEM: {
		struct xpc_resource *res = length == 12 ? read_resource(data, 4) : NULL;
		uint64_t size = 0;
		xpc_u val;

		if (res == NULL || res->xr_disposition != MACH_MSG_TYPE_PORT_SEND)
			return (NULL);
		for (int i = 4; i < 12; i++)
			size = size << 8 | (uint8_t)data[i];
		val.port = res->xr_port;
		res->xr_port = MACH_PORT_NULL;
		return (_xpc_prim_create(_XPC_TYPE_SHMEM, val, (size_t)size));
	}

	case XPC_MPACK_EXT_FD: {
		struct xpc_resource *res = read_resource(data, length);
		struct xpc_object *xo;
		xpc_u val;

		if (res == NULL || res->xr_disposition != MACH_MSG_TYPE_PORT_SEND)
			return (NULL);
		val.fd = fileport_makefd(res->xr_port);
		mach_port_deallocate(mach_task_self(), res->xr_port);
		res->xr_port = MACH_PORT_NULL;
		if (val.fd < 0)
			return (NULL);
		xo = _xpc_prim_create(_XPC_TYPE_FD, val, 1);
		return (xo);
	}

	default:
		return (NULL);
	}
}

struct xpc_object *
mpack2xpc(const mpack_node_t node)
{
	xpc_object_t xotmp;
	size_t i;
	xpc_u val;

	switch (mpack_node_type(node)) {
	case mpack_type_nil:
		xotmp = xpc_null_create();
		break;

	case mpack_type_int:
		val.i = mpack_node_i64(node);
		xotmp = xpc_int64_create(val.i);
		break;

	case mpack_type_uint:
		val.ui = mpack_node_u64(node);
		xotmp = xpc_uint64_create(val.ui);
		break;

	case mpack_type_bool:
		val.b = mpack_node_bool(node);
		xotmp = xpc_bool_create(val.b);
		break;

	case mpack_type_double:
		val.d = mpack_node_double(node);
		xotmp = xpc_double_create(val.d);
		break;

	case mpack_type_str:
		/* Minkar: any length (it was 64 KB at most); the object copies it. */
		val.str = mpack_node_cstr_alloc(node, mpack_node_strlen(node) + 1);
		xotmp = xpc_string_create(val.str ? val.str : "");
		free(val.str);
		break;

	case mpack_type_bin:
		xotmp = xpc_data_create(mpack_node_data(node),
		    mpack_node_data_len(node));
		break;

	case mpack_type_array:
		xotmp = xpc_array_create(NULL, 0);
		for (i = 0; i < mpack_node_array_length(node); i++) {
			xpc_object_t item = mpack2xpc(
			    mpack_node_array_at(node, i));

			if (item == NULL)
				continue;
			xpc_array_append_value(xotmp, item);
			xpc_release(item);	/* the array keeps it */
		}
		break;

	case mpack_type_map:
		xotmp = xpc_dictionary_create(NULL, NULL, 0);
		for (i = 0; i < mpack_node_map_count(node); i++) {
			char *key = mpack_node_cstr_alloc(
			    mpack_node_map_key_at(node, i), 1024);
			xpc_object_t value = mpack2xpc(
			    mpack_node_map_value_at(node, i));

			if (value == NULL || key == NULL) {
				free(key);
				if (value != NULL)
					xpc_release(value);
				continue;
			}
			xpc_dictionary_set_value(xotmp, key, value);
			xpc_release(value);	/* the dictionary keeps it */
			free(key);		/* and copies the key */
		}
		break;

	case mpack_type_ext:
		xotmp = mpack2xpc_extension(mpack_node_exttype(node),
		    mpack_node_data(node), mpack_node_data_len(node));
		break;

	default:
		xotmp = NULL;
		break;
	}

	return (xotmp);
}

void
xpc2mpack(mpack_writer_t *writer, xpc_object_t obj)
{
	struct xpc_object *xotmp = obj;

	switch (xotmp->xo_xpc_type) {
	case _XPC_TYPE_DICTIONARY:
		mpack_start_map(writer, xpc_dictionary_get_count(obj));
		xpc_dictionary_apply(obj, ^(const char *k, xpc_object_t v) {
		    mpack_write_cstr(writer, k);
		    xpc2mpack(writer, v);
		    return ((bool)true);
		});
		mpack_finish_map(writer);
		break;

	case _XPC_TYPE_ARRAY:
		mpack_start_array(writer, xpc_array_get_count(obj));
		xpc_array_apply(obj, ^(size_t index __unused, xpc_object_t v) {
		    xpc2mpack(writer, v);
		    return ((bool)true);
		});
		mpack_finish_array(writer);
		break;

	case _XPC_TYPE_NULL:
		mpack_write_nil(writer);
		break;

	case _XPC_TYPE_BOOL:
		mpack_write_bool(writer, xpc_bool_get_value(obj));
		break;

	case _XPC_TYPE_INT64:
		/* Signed on the wire, so it arrives an int64, not a uint64. */
		mpack_write_i64_signed(writer, xpc_int64_get_value(obj));
		break;

	case _XPC_TYPE_DOUBLE:
		mpack_write_double(writer, xpc_double_get_value(obj));
		break;

	case _XPC_TYPE_UINT64:
		mpack_write_u64(writer, xpc_uint64_get_value(obj));
		break;

	case _XPC_TYPE_STRING:
		mpack_write_cstr(writer, xpc_string_get_string_ptr(obj));
		break;

	case _XPC_TYPE_DATA:
		mpack_write_bin(writer, xpc_data_get_bytes_ptr(obj),
		    (uint32_t)xpc_data_get_length(obj));
		break;

	case _XPC_TYPE_UUID:
		mpack_write_ext(writer, XPC_MPACK_EXT_UUID,
		    (const char *)xpc_uuid_get_bytes(obj), sizeof(uuid_t));
		break;

	case _XPC_TYPE_DATE: {
		uint64_t v = (uint64_t)xpc_date_get_value(obj);
		char be[sizeof(v)];

		for (size_t i = 0; i < sizeof(v); i++)
			be[i] = (char)(v >> (8 * (sizeof(v) - 1 - i)));
		mpack_write_ext(writer, XPC_MPACK_EXT_DATE, be, sizeof(be));
		break;
	}

	case _XPC_TYPE_ENDPOINT: {
		struct xpc_object *xo = obj;
		bool receive = (xo->xo_flags & _XPC_PORT_RECEIVE) != 0;
		mach_port_t port = _xpc_object_port(xo);
		size_t index = (size_t)-1;

		/* A receive right moves once: an object met again is nil. */
		if (receive && _xpc_resources != NULL)
			for (size_t i = 0; i < _xpc_resources->count; i++)
				if (_xpc_resources->items[i].xr_owner == xo)
					port = MACH_PORT_NULL;
		if (MACH_PORT_VALID(port) && _xpc_resources != NULL)
			index = _xpc_resource_add(_xpc_resources, port,
			    receive ? MACH_MSG_TYPE_MOVE_RECEIVE : MACH_MSG_TYPE_COPY_SEND);
		if (index == (size_t)-1) {
			mpack_write_nil(writer);
			break;
		}
		/* A receive right leaves its object once the message is sent. */
		if (receive)
			_xpc_resources->items[index].xr_owner = xo;
		write_index(writer, receive ? XPC_MPACK_EXT_RECEIVE : XPC_MPACK_EXT_ENDPOINT, index);
		break;
	}

	case _XPC_TYPE_SHMEM: {
		struct xpc_object *xo = obj;
		mach_port_t port = _xpc_object_port(xo);
		size_t index = _xpc_resources == NULL || !MACH_PORT_VALID(port) ? (size_t)-1 :
		    _xpc_resource_add(_xpc_resources, port, MACH_MSG_TYPE_COPY_SEND);
		char payload[12];
		uint64_t size = xo->xo_size;

		if (index == (size_t)-1) {
			mpack_write_nil(writer);
			break;
		}
		payload[0] = (char)(index >> 24); payload[1] = (char)(index >> 16);
		payload[2] = (char)(index >> 8); payload[3] = (char)index;
		for (int i = 0; i < 8; i++)
			payload[4 + i] = (char)(size >> (8 * (7 - i)));
		mpack_write_ext(writer, XPC_MPACK_EXT_SHMEM, payload, sizeof(payload));
		break;
	}

	case _XPC_TYPE_FD: {
		struct xpc_object *xo = obj;
		mach_port_t port = MACH_PORT_NULL;
		size_t index = (size_t)-1;

		if (_xpc_resources != NULL && fileport_makeport(xo->xo_fd, &port) == 0)
			index = _xpc_resource_add(_xpc_resources, port, MACH_MSG_TYPE_MOVE_SEND);
		if (index == (size_t)-1)
			mpack_write_nil(writer);
		else
			write_index(writer, XPC_MPACK_EXT_FD, index);
		break;
	}

	default:
		/* No wire format (shared memory, connections): nil, so that
		 * the container's count still holds. */
		mpack_write_nil(writer);
		break;
	}
}

xpc_object_t
xpc_dictionary_create(const char * const *keys, const xpc_object_t *values,
    size_t count)
{
	struct xpc_object *xo;
	size_t i;
	xpc_u val;

	xo = _xpc_prim_create(_XPC_TYPE_DICTIONARY, val, count);
	
	for (i = 0; i < count; i++)
		xpc_dictionary_set_value(xo, keys[i], values[i]);
	
	return (xo);
}

xpc_object_t
xpc_dictionary_create_reply(xpc_object_t original)
{
	struct xpc_object *xo_orig;

	struct xpc_object *reply;

	xo_orig = original;
	if ((xo_orig->xo_flags & _XPC_FROM_WIRE) == 0)
		return (NULL);

	reply = xpc_dictionary_create(NULL, NULL, 0);
	if (reply != NULL) {
		reply->xo_connection = xo_orig->xo_connection;
		reply->xo_seqid = xo_orig->xo_seqid;
		reply->xo_flags |= _XPC_REPLY;
	}
	return (reply);
}

xpc_connection_t
xpc_dictionary_get_remote_connection(xpc_object_t xdict)
{
	struct xpc_object *xo;

	xo = xdict;
	return ((xpc_connection_t)xo->xo_connection);
}

#ifdef MACH
void
xpc_dictionary_get_audit_token(xpc_object_t xdict, audit_token_t *token)
{
	struct xpc_object *xo;

	xo = xdict;
	if (xo->xo_audit_token != NULL)
		memcpy(token, xo->xo_audit_token, sizeof(*token));
}

void
xpc_dictionary_set_mach_recv(xpc_object_t xdict, const char *key,
    mach_port_t port)
{
	struct xpc_object *xo = xdict;
	struct xpc_object *xotmp;
	xpc_u val;

	val.port = port;
	/* A receive right: it moves with the message. */
	xotmp = _xpc_prim_create_flags(_XPC_TYPE_ENDPOINT, val, 0, _XPC_PORT_RECEIVE);

	xpc_dictionary_set_value(xdict, key, xotmp);
	xpc_release(xotmp);
}

void
xpc_dictionary_set_mach_send(xpc_object_t xdict, const char *key,
    mach_port_t port)
{
	struct xpc_object *xotmp;
	xpc_u val;

	/* The dictionary holds a send right of its own (none if the port died:
	 * a dead name cannot gain a send right). */
	if (MACH_PORT_VALID(port) &&
	    mach_port_mod_refs(mach_task_self(), port, MACH_PORT_RIGHT_SEND, 1) != KERN_SUCCESS)
		port = MACH_PORT_NULL;
	val.port = port;
	xotmp = _xpc_prim_create(_XPC_TYPE_ENDPOINT, val, 0);

	xpc_dictionary_set_value(xdict, key, xotmp);
	xpc_release(xotmp);
}

mach_port_t
xpc_dictionary_copy_mach_send(xpc_object_t xdict, const char *key)
{
	struct xpc_object *xotmp = xpc_dictionary_get_value(xdict, key);

	/* A send right of the caller's own. */
	if (xotmp == NULL || xotmp->xo_xpc_type != _XPC_TYPE_ENDPOINT ||
	    (xotmp->xo_flags & _XPC_PORT_RECEIVE) || !MACH_PORT_VALID(_xpc_object_port(xotmp)))
		return (MACH_PORT_NULL);
	/* The port died: no right to give (the caller would release ours). */
	if (mach_port_mod_refs(mach_task_self(), xotmp->xo_port, MACH_PORT_RIGHT_SEND, 1) != KERN_SUCCESS)
		return (MACH_PORT_NULL);
	return (xotmp->xo_port);
}

/* The receive right, taken out of the dictionary's object. */
mach_port_t
xpc_dictionary_extract_mach_recv(xpc_object_t xdict, const char *key)
{
	struct xpc_object *xotmp = xpc_dictionary_get_value(xdict, key);
	mach_port_t port;

	if (xotmp == NULL || xotmp->xo_xpc_type != _XPC_TYPE_ENDPOINT ||
	    !(xotmp->xo_flags & _XPC_PORT_RECEIVE))
		return (MACH_PORT_NULL);
	port = _xpc_object_port(xotmp);
	xotmp->xo_port = MACH_PORT_NULL;
	return (port);
}
#endif

void
xpc_dictionary_set_value(xpc_object_t xdict, const char *key,
        xpc_object_t value)
{
	struct xpc_object *xo;
	struct xpc_dict_head *head;
	struct xpc_dict_pair *pair;

	xo = xdict;
	head = &xo->xo_dict;

	TAILQ_FOREACH(pair, head, xo_link) {
		if (!strcmp(pair->key, key)) {
			if (value == NULL) {
				/* A NULL value removes the key, as on macOS. */
				TAILQ_REMOVE(head, pair, xo_link);
				xo->xo_size--;
				xpc_release(pair->value);
				free(pair->key);
				free(pair);
				return;
			}
			xpc_retain(value);
			xpc_release(pair->value);
			pair->value = value;
			return;
		}
	}
	if (value == NULL)
		return;

	/* The dictionary keeps its own copy of the key. */
	/* (No strdup: <string.h> here is the kernel's, via usr/local/include/kernel.) */
	size_t keylen = strlen(key) + 1;
	pair = malloc(sizeof(struct xpc_dict_pair));
	if (pair == NULL || (pair->key = malloc(keylen)) == NULL) {
		free(pair);
		return;
	}
	memcpy(pair->key, key, keylen);
	xo->xo_size++;
	pair->value = value;
	TAILQ_INSERT_TAIL(&xo->xo_dict, pair, xo_link);
	xpc_retain(value);
}

xpc_object_t
xpc_dictionary_get_value(xpc_object_t xdict, const char *key)
{
	struct xpc_object *xo;
	struct xpc_dict_head *head;
	struct xpc_dict_pair *pair;

	xo = xdict;
	head = &xo->xo_dict;

	TAILQ_FOREACH(pair, head, xo_link) {
		if (!strcmp(pair->key, key))
			return (pair->value);
	}

	return (NULL);
}

size_t
xpc_dictionary_get_count(xpc_object_t xdict)
{
	struct xpc_object *xo;

	xo = xdict;
	return (xo->xo_size);
}

void
xpc_dictionary_set_bool(xpc_object_t xdict, const char *key, bool value)
{;
	struct xpc_object *xo, *xotmp;

	xo = xdict;
	xotmp = xpc_bool_create(value);
	xpc_dictionary_set_value(xdict, key, xotmp);
}

void
xpc_dictionary_set_int64(xpc_object_t xdict, const char *key, int64_t value)
{
	struct xpc_object *xo, *xotmp;

	xo = xdict;
	xotmp = xpc_int64_create(value);
	xpc_dictionary_set_value(xdict, key, xotmp);
}

void
xpc_dictionary_set_uint64(xpc_object_t xdict, const char *key, uint64_t value)
{
	struct xpc_object *xo, *xotmp;

	xo = xdict;
	xotmp = xpc_uint64_create(value);
	xpc_dictionary_set_value(xdict, key, xotmp); 
}

void
xpc_dictionary_set_string(xpc_object_t xdict, const char *key,
    const char *value)
{
	struct xpc_object *xo, *xotmp;

	xo = xdict;
	xotmp = xpc_string_create(value);
	xpc_dictionary_set_value(xdict, key, xotmp);
}

bool
xpc_dictionary_get_bool(xpc_object_t xdict, const char *key)
{
	xpc_object_t xo;

	xo = xpc_dictionary_get_value(xdict, key);
	/* A missing key, or another type, gives false. */
	if (xo == NULL || xpc_get_type(xo) != XPC_TYPE_BOOL)
		return (false);
	return (xpc_bool_get_value(xo));
}

int64_t
xpc_dictionary_get_int64(xpc_object_t xdict, const char *key)
{
	xpc_object_t xo;

	xo = xpc_dictionary_get_value(xdict, key);
	/* A missing key, or another type, gives 0. Signed and unsigned are
	 * one type on the wire (msgpack sends positive numbers unsigned). */
	if (xo != NULL && xpc_get_type(xo) == XPC_TYPE_UINT64)
		return ((int64_t)xpc_uint64_get_value(xo));
	if (xo == NULL || xpc_get_type(xo) != XPC_TYPE_INT64)
		return (0);
	return (xpc_int64_get_value(xo));
}

uint64_t
xpc_dictionary_get_uint64(xpc_object_t xdict, const char *key)
{
	xpc_object_t xo;

	xo = xpc_dictionary_get_value(xdict, key);
	/* A missing key, or another type, gives 0. Signed and unsigned are
	 * one type on the wire (msgpack sends positive numbers unsigned). */
	if (xo != NULL && xpc_get_type(xo) == XPC_TYPE_INT64)
		return ((uint64_t)xpc_int64_get_value(xo));
	if (xo == NULL || xpc_get_type(xo) != XPC_TYPE_UINT64)
		return (0);
	return (xpc_uint64_get_value(xo));
}

const char *
xpc_dictionary_get_string(xpc_object_t xdict, const char *key)
{
	xpc_object_t xo;

	xo = xpc_dictionary_get_value(xdict, key);
	/* A missing key, or another type, gives NULL. */
	if (xo == NULL || xpc_get_type(xo) != XPC_TYPE_STRING)
		return (NULL);
	return (xpc_string_get_string_ptr(xo));
}

xpc_object_t
xpc_dictionary_get_dictionary(xpc_object_t xdict, const char *key)
{
    xpc_object_t xo;
    xo = xpc_dictionary_get_value(xdict, key); // FIXME: does this need to be unpacked? (see `mpack`)
    if(xo) {
        if(xpc_get_type(xo) == XPC_TYPE_DICTIONARY)
            xpc_retain(xo);
        else
            xo = NULL;
    }
    return xo;
}

xpc_object_t
xpc_dictionary_get_array(xpc_object_t xdict, const char *key)
{
    xpc_object_t xo;
    xo = xpc_dictionary_get_value(xdict, key); // FIXME: does this need to be unpacked? (see `mpack`)
    if(xo) {
        if(xpc_get_type(xo) == XPC_TYPE_ARRAY)
            xpc_retain(xo);
        else
            xo = NULL;
    }
    return xo;
}

void
xpc_dictionary_set_data(xpc_object_t xdict, const char *key, const void *bytes,
    size_t length)
{
	xpc_object_t xotmp;

	xotmp = xpc_data_create(bytes, length);
	xpc_dictionary_set_value(xdict, key, xotmp);
	xpc_release(xotmp);
}

const void *
xpc_dictionary_get_data(xpc_object_t xdict, const char *key, size_t *length)
{
	xpc_object_t xo;

	xo = xpc_dictionary_get_value(xdict, key);
	if (xo == NULL || xpc_get_type(xo) != XPC_TYPE_DATA) {
		if (length != NULL)
			*length = 0;
		return (NULL);
	}
	if (length != NULL)
		*length = xpc_data_get_length(xo);
	return (xpc_data_get_bytes_ptr(xo));
}

void
xpc_dictionary_set_uuid(xpc_object_t xdict, const char *key, const uuid_t uuid)
{
	xpc_object_t xotmp;

	xotmp = xpc_uuid_create(uuid);
	xpc_dictionary_set_value(xdict, key, xotmp);
	xpc_release(xotmp);
}

const uint8_t *
xpc_dictionary_get_uuid(xpc_object_t xdict, const char *key)
{
	xpc_object_t xo;

	xo = xpc_dictionary_get_value(xdict, key);
	if (xo == NULL || xpc_get_type(xo) != XPC_TYPE_UUID)
		return (NULL);
	return (xpc_uuid_get_bytes(xo));
}

bool
xpc_dictionary_apply(xpc_object_t xdict, xpc_dictionary_applier_t applier)
{
	struct xpc_object *xo, *xotmp;
	struct xpc_dict_head *head;
	struct xpc_dict_pair *pair;

	xo = xdict;
	head = &xo->xo_dict;

	TAILQ_FOREACH(pair, head, xo_link) {
		if (!applier(pair->key, pair->value))
			return (false);
	}

	return (true);
}

int
xpc_dictionary_dup_fd(xpc_object_t dictionary, const char *key)
{
    xpc_object_t obj = xpc_dictionary_get_value(dictionary, key);
    if (obj == NULL) // not found or empty value
        return -1;
    return xpc_fd_dup(obj);
}

