/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * kvbuf: a packed list of dictionaries of keys with zero or more values,
 * the form lookup requests and replies travel in; kvarray: the same
 * decoded. Written for Minkar from kvbuf.c and its users.
 */

#ifndef _KVBUF_H_
#define _KVBUF_H_

#include <stdint.h>
#include <malloc/malloc.h>

#define KVBUF_START_SIZE 128

typedef struct {
	uint32_t	datalen;
	char		*databuf;
	uint32_t	_size;
	uint32_t	_dict;
	uint32_t	_key;
	uint32_t	_vlist;
	uint32_t	_val;
} kvbuf_t;

typedef struct {
	uint32_t	kcount;
	const char	**key;
	uint32_t	*vcount;
	const char	***val;
} kvdict_t;

typedef struct {
	uint32_t	count;
	uint32_t	curr;
	kvdict_t	*dict;
	kvbuf_t		*kv;
} kvarray_t;

__BEGIN_DECLS

kvbuf_t		*kvbuf_new(void);
kvbuf_t		*kvbuf_new_zone(malloc_zone_t *zone);
kvbuf_t		*kvbuf_init(char *buffer, uint32_t length);
kvbuf_t		*kvbuf_init_zone(malloc_zone_t *zone, char *buffer,
		    uint32_t length);
void		 kvbuf_add_dict(kvbuf_t *kv);
void		 kvbuf_add_key(kvbuf_t *kv, const char *key);
void		 kvbuf_add_val(kvbuf_t *kv, const char *val);
void		 kvbuf_add_val_len(kvbuf_t *kv, const char *val, uint32_t len);
uint32_t	 kvbuf_get_len(const char *p);
void		 kvbuf_make_purgeable(kvbuf_t *kv);
int		 kvbuf_make_nonpurgeable(kvbuf_t *kv);
void		 kvbuf_free(kvbuf_t *kv);
kvarray_t	*kvbuf_decode(kvbuf_t *kv);
void		 kvarray_free(kvarray_t *kva);
void		 kvbuf_append_kvbuf(kvbuf_t *kv, const kvbuf_t *kv2);
uint32_t	 kvbuf_reset(kvbuf_t *kv);
uint32_t	 kvbuf_next_dict(kvbuf_t *kv);
char		*kvbuf_next_key(kvbuf_t *kv, uint32_t *val_count);
char		*kvbuf_next_val(kvbuf_t *kv);
char		*kvbuf_next_val_len(kvbuf_t *kv, uint32_t *len);
kvbuf_t		*kvbuf_query(char *fmt, ...);
kvbuf_t		*kvbuf_query_key_int(const char *key, int32_t i);
kvbuf_t		*kvbuf_query_key_uint(const char *key, uint32_t u);
kvbuf_t		*kvbuf_query_key_val(const char *key, const char *val);

__END_DECLS

#endif /* _KVBUF_H_ */
