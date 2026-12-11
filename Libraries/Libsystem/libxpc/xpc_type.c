/*
 * Copyright 2014-2015 iXsystems, Inc.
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
#include <time.h>
#include <string.h>
#include <sys/bsm/audit.h>
#include <bsm/libbsm.h>
#include "xpc/xpc.h"
#include "xpc_internal.h"

char *strdup(const char *);

struct _xpc_type_s {
};

typedef const struct _xpc_type_s xt;
xt _xpc_type_array;
xt _xpc_type_bool;
xt _xpc_type_connection;
xt _xpc_type_data;
xt _xpc_type_date;
xt _xpc_type_dictionary;
xt _xpc_type_endpoint;
xt _xpc_type_null;
xt _xpc_type_error;
xt _xpc_type_fd;
xt _xpc_type_int64;
xt _xpc_type_uint64;
xt _xpc_type_shmem;
xt _xpc_type_string;
xt _xpc_type_uuid;
xt _xpc_type_double;


/*
 * Minkar: the global objects are objects (they were empty structures, so
 * that xpc_get_type() and xpc_dictionary_get_string() read other memory):
 * the booleans, and the errors, each a dictionary with its description.
 */
struct _xpc_bool_s {
	struct xpc_object	xo;
};

typedef const struct _xpc_bool_s xb;

xb _xpc_bool_true = { { .xo_xpc_type = _XPC_TYPE_BOOL, .xo_flags = _XPC_GLOBAL,
    .xo_refcnt = 1, .xo_u = { .b = true } } };
xb _xpc_bool_false = { { .xo_xpc_type = _XPC_TYPE_BOOL, .xo_flags = _XPC_GLOBAL,
    .xo_refcnt = 1, .xo_u = { .b = false } } };

struct _xpc_dictionary_s {
	struct xpc_object	xo;
};

typedef const struct _xpc_dictionary_s xs;

#define XPC_GLOBAL_ERROR(name, text)						\
	static struct xpc_object name##_text = { .xo_xpc_type = _XPC_TYPE_STRING, \
	    .xo_flags = _XPC_GLOBAL, .xo_refcnt = 1, .xo_size = sizeof(text) - 1, \
	    .xo_u = { .str = (char *)text } };					\
	extern xs name;								\
	static struct xpc_dict_pair name##_pair = { .key = (char *)"XPCErrorDescription", \
	    .value = &name##_text, .xo_link = { NULL,				\
	    (struct xpc_dict_pair **)&name.xo.xo_u.dict.tqh_first } };		\
	xs name = { { .xo_xpc_type = _XPC_TYPE_ERROR, .xo_flags = _XPC_GLOBAL,	\
	    .xo_refcnt = 1, .xo_size = 1, .xo_u = { .dict = { &name##_pair,	\
	    &name##_pair.xo_link.tqe_next } } } };

XPC_GLOBAL_ERROR(_xpc_error_connection_interrupted, "Connection interrupted")
XPC_GLOBAL_ERROR(_xpc_error_connection_invalid, "Connection invalid")
XPC_GLOBAL_ERROR(_xpc_error_connection_imminent, "Connection termination imminent")
XPC_GLOBAL_ERROR(_xpc_error_termination_imminent, "Connection termination imminent")

/* The key of an error dictionary's description (XPC_ERROR_KEY_DESCRIPTION). */
const char *const _xpc_error_key_description = "XPCErrorDescription";

static size_t xpc_data_hash(const uint8_t *data, size_t length);

static xpc_type_t xpc_typemap[] = {
	NULL,
	XPC_TYPE_DICTIONARY,
	XPC_TYPE_ARRAY,
	XPC_TYPE_BOOL,
	XPC_TYPE_CONNECTION,
	XPC_TYPE_ENDPOINT,
	XPC_TYPE_NULL,
	NULL,
	XPC_TYPE_INT64,
	XPC_TYPE_UINT64,
	XPC_TYPE_DATE,
	XPC_TYPE_DATA,
	XPC_TYPE_STRING,
	XPC_TYPE_UUID,
	XPC_TYPE_FD,
	XPC_TYPE_SHMEM,
	XPC_TYPE_ERROR,
	XPC_TYPE_DOUBLE
};

static const char *xpc_typestr[] = {
	"invalid",
	"dictionary",
	"array",
	"bool",
	"connection",
	"endpoint",
	"null",
	"invalid",
	"int64",
	"uint64",
	"date",
	"data",
	"string",
	"uuid",
	"fd",
	"shmem",
	"error",
	"double"
};

__private_extern__ struct xpc_object *
_xpc_prim_create(int type, xpc_u value, size_t size)
{

	return (_xpc_prim_create_flags(type, value, size, 0));
}

__private_extern__ struct xpc_object *
_xpc_prim_create_flags(int type, xpc_u value, size_t size, uint16_t flags)
{
	struct xpc_object *xo;

	/* Zeroed: the audit token, connection and id start empty. */
	if ((xo = calloc(1, sizeof(*xo))) == NULL)
		return (NULL);

	xo->xo_size = size;
	xo->xo_xpc_type = type;
	xo->xo_flags = flags;
	xo->xo_u = value;
	xo->xo_refcnt = 1;
	xo->xo_port_gen = _xpc_port_generation;
#if MACH
	xo->xo_audit_token = NULL;
#endif

	if (type == _XPC_TYPE_DICTIONARY)
		TAILQ_INIT(&xo->xo_dict);

	if (type == _XPC_TYPE_ARRAY) {
		xo->xo_array.items = NULL;	/* xpc_array.c grows it */
		xo->xo_array.capacity = 0;
		xo->xo_size = 0;
	}

	return (xo);
}

xpc_object_t
xpc_null_create(void)
{
	xpc_u val;
	return _xpc_prim_create(_XPC_TYPE_NULL, val, 0);
}

xpc_object_t
xpc_bool_create(bool value)
{
	xpc_u val;

	val.b = value;
	return _xpc_prim_create(_XPC_TYPE_BOOL, val, 1);
}

bool
xpc_bool_get_value(xpc_object_t xbool)
{
	struct xpc_object *xo;

	xo = xbool;
	if (xo == NULL)
		return (0);

	if (xo->xo_xpc_type == _XPC_TYPE_BOOL)
		return (xo->xo_bool);

	return (false);
}

xpc_object_t
xpc_int64_create(int64_t value)
{
	xpc_u val;

	val.i = value;
	return _xpc_prim_create(_XPC_TYPE_INT64, val, 1);
}

int64_t
xpc_int64_get_value(xpc_object_t xint)
{
	struct xpc_object *xo;

	xo = xint;
	if (xo == NULL)
		return (0);

	if (xo->xo_xpc_type == _XPC_TYPE_INT64)
		return (xo->xo_int);
	/* MessagePack sends a non-negative int64 as an unsigned integer. */
	if (xo->xo_xpc_type == _XPC_TYPE_UINT64)
		return ((int64_t)xo->xo_uint);

	return (0);	
}

xpc_object_t
xpc_uint64_create(uint64_t value)
{
	xpc_u val;

	val.ui = value;
	return _xpc_prim_create(_XPC_TYPE_UINT64, val, 1);
}

uint64_t
xpc_uint64_get_value(xpc_object_t xuint)
{
	struct xpc_object *xo;

	xo = xuint;
	if (xo == NULL)
		return (0);

	if (xo->xo_xpc_type == _XPC_TYPE_UINT64)
		return (xo->xo_uint);
	/* The other way round, for symmetry. */
	if (xo->xo_xpc_type == _XPC_TYPE_INT64)
		return ((uint64_t)xo->xo_int);

	return (0);
}

xpc_object_t
xpc_double_create(double value)
{
	xpc_u val;

	val.d = value;
	return _xpc_prim_create(_XPC_TYPE_DOUBLE, val, 1);
}

double
xpc_double_get_value(xpc_object_t xdouble)
{
	struct xpc_object *xo = xdouble;

	if (xo->xo_xpc_type == _XPC_TYPE_DOUBLE)
		return (xo->xo_d);

	return (0);	
}

xpc_object_t
xpc_date_create(int64_t interval)
{
	xpc_u val;

	val.i = interval;
	return _xpc_prim_create(_XPC_TYPE_DATE, val, 1);
}

xpc_object_t
xpc_date_create_from_current(void)
{
	xpc_u val;
	struct timespec tp;

	clock_gettime(CLOCK_REALTIME, &tp);

	val.ui = *(uint64_t *)&tp;
	return _xpc_prim_create(_XPC_TYPE_DATE, val, 1);
}

int64_t
xpc_date_get_value(xpc_object_t xdate)
{
	struct xpc_object *xo = xdate;

	if (xo == NULL)
		return (0);

	if (xo->xo_xpc_type == _XPC_TYPE_DATE)
		return (xo->xo_int);

	return (0);	
}

xpc_object_t
xpc_data_create(const void *bytes, size_t length)
{
	xpc_u val;

	/* Minkar: the bytes are copied, as the API has it (it kept the caller's). */
	void *copy = malloc(length ? length : 1);

	if (copy == NULL)
		return (NULL);
	if (length > 0)
		memcpy(copy, bytes, length);
	val.ptr = (uintptr_t)copy;
	return _xpc_prim_create(_XPC_TYPE_DATA, val, length);
}

#ifdef MACH
/* A data object with dispatch data's bytes, made contiguous and copied
   (authd sends a password so, out of band on the reference platform). */
xpc_object_t
xpc_data_create_with_dispatch_data(dispatch_data_t ddata)
{
	dispatch_data_t map;
	const void *bytes = NULL;
	size_t length = 0;
	xpc_object_t result;

	if (ddata == NULL)
		return (NULL);
	map = dispatch_data_create_map(ddata, &bytes, &length);
	if (map == NULL)
		return (NULL);
	result = xpc_data_create(bytes, length);
	dispatch_release(map);
	return (result);
}
#endif

size_t
xpc_data_get_length(xpc_object_t xdata)
{
	struct xpc_object *xo = xdata;

	if (xo == NULL)
		return (0);

	if (xo->xo_xpc_type == _XPC_TYPE_DATA)
		return (xo->xo_size);

	return (0);	
}

const void *
xpc_data_get_bytes_ptr(xpc_object_t xdata)
{
	struct xpc_object *xo = xdata;

	if (xo == NULL)
		return (NULL);

	if (xo->xo_xpc_type == _XPC_TYPE_DATA)
		return ((const void *)xo->xo_ptr);

	return (0);	
}

size_t
xpc_data_get_bytes(xpc_object_t xdata, void *buffer, size_t off, size_t length)
{

	MINKAR_STUB();
	return (0);
}

xpc_object_t
xpc_fd_create(int fd)
{
	xpc_u val;

	/* Minkar: a duplicate, the object's own (it took the caller's). */
	if ((val.fd = dup(fd)) < 0)
		return (NULL);
	return _xpc_prim_create(_XPC_TYPE_FD, val, 1);
}

int
xpc_fd_dup(xpc_object_t xfd)
{
	struct xpc_object *xo;

	xo = xfd;
	if (xo == NULL)
		return -1;

	if (xo->xo_xpc_type == _XPC_TYPE_FD)
		return dup(xo->xo_fd);

	return (-1);
}

xpc_object_t
xpc_string_create(const char *string)
{
	xpc_u val;

	/* Minkar: the string is copied, as the API has it. */
	if ((val.str = strdup(string)) == NULL)
		return (NULL);
	return _xpc_prim_create(_XPC_TYPE_STRING, val, strlen(string));
}

xpc_object_t
xpc_string_create_with_format(const char *fmt, ...)
{
	va_list ap;
	xpc_u val;

	va_start(ap, fmt);
	vasprintf(&val.str, fmt, ap);
	va_end(ap);
	/* The string vasprintf made is the object's. */
	return _xpc_prim_create(_XPC_TYPE_STRING, val, strlen(val.str));
}

xpc_object_t
xpc_string_create_with_format_and_arguments(const char *fmt, va_list ap)
{
	xpc_u val;

	vasprintf(&val.str, fmt, ap);
	return _xpc_prim_create(_XPC_TYPE_STRING, val, strlen(val.str));
}

size_t
xpc_string_get_length(xpc_object_t xstring)
{
	struct xpc_object *xo = xstring;

	if (xo == NULL)
		return (0);

	if (xo->xo_xpc_type == _XPC_TYPE_STRING)
		return (xo->xo_size);

	return (0);
}

const char *
xpc_string_get_string_ptr(xpc_object_t xstring)
{
	struct xpc_object *xo = xstring;

	if (xo == NULL)
		return (NULL);

	if (xo->xo_xpc_type == _XPC_TYPE_STRING)
		return (xo->xo_str);

	return (NULL);
}

xpc_object_t
xpc_uuid_create(const uuid_t uuid)
{
	xpc_u val;

	memcpy(val.uuid, uuid, sizeof(uuid_t));
	return _xpc_prim_create(_XPC_TYPE_UUID, val, 1);
}

const uint8_t *
xpc_uuid_get_bytes(xpc_object_t xuuid)
{
	struct xpc_object *xo;

	xo = xuuid;
	if (xo == NULL)
		return (NULL);

	if (xo->xo_xpc_type == _XPC_TYPE_UUID)
		return ((uint8_t*)&xo->xo_uuid);

	return (NULL);
}

xpc_type_t
xpc_get_type(xpc_object_t obj)
{
	struct xpc_object *xo;

	xo = obj;
	return (xpc_typemap[xo->xo_xpc_type]);
}

bool
xpc_equal(xpc_object_t x1, xpc_object_t x2)
{
	struct xpc_object *xo1, *xo2;

	xo1 = x1;
	xo2 = x2;

	MINKAR_STUB();
	return (false);
}

xpc_object_t
xpc_copy(xpc_object_t obj)
{
	struct xpc_object *xo, *xotmp;
	const void *newdata;

	xo = obj;
	switch (xo->xo_xpc_type) {
		case _XPC_TYPE_BOOL:
		case _XPC_TYPE_INT64:
		case _XPC_TYPE_UINT64:
		case _XPC_TYPE_DATE:
			return _xpc_prim_create(xo->xo_xpc_type, xo->xo_u, 1);

		case _XPC_TYPE_ENDPOINT:
			/* A receive right has one owner: the object itself. */
			if (xo->xo_flags & _XPC_PORT_RECEIVE)
				return (xpc_retain(obj));
			/* A copy holds a send right of its own. */
			if (!MACH_PORT_VALID(_xpc_object_port(xo)) || mach_port_mod_refs(mach_task_self(),
			    xo->xo_port, MACH_PORT_RIGHT_SEND, 1) != KERN_SUCCESS) {
				xpc_u none = { .port = MACH_PORT_NULL };
				return _xpc_prim_create(xo->xo_xpc_type, none, 1);
			}
			return _xpc_prim_create(xo->xo_xpc_type, xo->xo_u, 1);

		case _XPC_TYPE_STRING:
			return xpc_string_create(xpc_string_get_string_ptr(xo));

		case _XPC_TYPE_DATA:
			newdata = xpc_data_get_bytes_ptr(obj);
			return (xpc_data_create(newdata,
			    xpc_data_get_length(obj)));

		case _XPC_TYPE_DICTIONARY:
			xotmp = xpc_dictionary_create(NULL, NULL, 0);
			xpc_dictionary_apply(obj, ^(const char *k, xpc_object_t v) {
			    xpc_object_t copy = xpc_copy(v);
			    xpc_dictionary_set_value(xotmp, k, copy);
			    xpc_release(copy);
			    return (bool)true;
			});
			return (xotmp);

		case _XPC_TYPE_ARRAY:
			xotmp = xpc_array_create(NULL, 0);
			xpc_array_apply(obj, ^(size_t idx __unused, xpc_object_t v) {
			    xpc_object_t copy = xpc_copy(v);
			    xpc_array_append_value(xotmp, copy);
			    xpc_release(copy);
			    return ((bool)true);
			});
			return (xotmp);
	}

	return (0);
}

static size_t
xpc_data_hash(const uint8_t *data, size_t length)
{
    size_t hash = 5381;

    while (length--)
        hash = ((hash << 5) + hash) + data[length];

    return (hash);
}

size_t
xpc_hash(xpc_object_t obj)
{
	struct xpc_object *xo;
	__block size_t hash = 0;

	xo = obj;
	switch (xo->xo_xpc_type) {
	case _XPC_TYPE_BOOL:
	case _XPC_TYPE_INT64:
	case _XPC_TYPE_UINT64:
	case _XPC_TYPE_DATE:
	case _XPC_TYPE_ENDPOINT:
		return ((size_t)xo->xo_u.ui);

	case _XPC_TYPE_STRING:
		return (xpc_data_hash(
		    (const uint8_t *)xpc_string_get_string_ptr(obj),
		    xpc_string_get_length(obj)));

	case _XPC_TYPE_DATA:
		return (xpc_data_hash(
		    xpc_data_get_bytes_ptr(obj),
		    xpc_data_get_length(obj)));

	case _XPC_TYPE_DICTIONARY:
		xpc_dictionary_apply(obj, ^(const char *k, xpc_object_t v) {
			hash ^= xpc_data_hash((const uint8_t *)k, strlen(k));
			hash ^= xpc_hash(v);
			return ((bool)true);
		});
		return (hash);

	case _XPC_TYPE_ARRAY:
		xpc_array_apply(obj, ^(size_t idx, xpc_object_t v) {
			hash ^= xpc_hash(v);
			return ((bool)true);
		});
		return (hash);
	}

	return (0);
}

__private_extern__ const char *
_xpc_get_type_name(xpc_object_t obj)
{
	struct xpc_object *xo;

	xo = obj;
	return (xpc_typestr[xo->xo_xpc_type]);	
}
