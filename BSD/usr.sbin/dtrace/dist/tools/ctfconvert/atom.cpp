/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The atoms of atom.h: a chained hash table of the strings, behind one
 * lock. Each atom is allocated with a hidden header in front of its text
 * (its hash and the next atom in its bucket), so the atom_t * the tools
 * see points at the text itself.
 */

#include <limits.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "atom.h"
#include "memory.h"

namespace {

struct atom_header {
	struct atom_header	*next;
	uint32_t		hash;
	uint32_t		len;
};

inline atom_header *
header_of(const atom_t *a)
{
	return (reinterpret_cast<atom_header *>(
	    const_cast<atom_t *>(a)) - 1);
}

inline atom_t *
atom_of(atom_header *h)
{
	return (reinterpret_cast<atom_t *>(h + 1));
}

/* FNV-1a, kept within 31 bits. */
uint32_t
text_hash(const char *s, size_t len)
{
	uint32_t h = 2166136261u;

	for (size_t i = 0; i < len; i++) {
		h ^= (unsigned char)s[i];
		h *= 16777619u;
	}
	return (h & INT_MAX);
}

pthread_mutex_t	table_lock = PTHREAD_MUTEX_INITIALIZER;
atom_header	**table;
size_t		table_size;
size_t		table_count;

void
table_grow(void)
{
	size_t nsize = table_size != 0 ? table_size * 2 : 4096;
	atom_header **nt = static_cast<atom_header **>(
	    xcalloc(sizeof (atom_header *) * nsize));

	for (size_t i = 0; i < table_size; i++) {
		atom_header *h = table[i];
		while (h != NULL) {
			atom_header *next = h->next;
			size_t b = h->hash & (nsize - 1);
			h->next = nt[b];
			nt[b] = h;
			h = next;
		}
	}
	free(table);
	table = nt;
	table_size = nsize;
}

} /* namespace */

extern "C" atom_t *
atom_get(const char *s)
{
	if (s == NULL)
		return (ATOM_NULL);

	size_t len = strlen(s);
	uint32_t hash = text_hash(s, len);

	pthread_mutex_lock(&table_lock);
	if (table_count >= table_size)
		table_grow();
	size_t b = hash & (table_size - 1);
	for (atom_header *h = table[b]; h != NULL; h = h->next) {
		if (h->hash == hash && h->len == len &&
		    memcmp(atom_of(h)->value, s, len) == 0) {
			pthread_mutex_unlock(&table_lock);
			return (atom_of(h));
		}
	}
	atom_header *h = static_cast<atom_header *>(
	    xmalloc(sizeof (atom_header) + len + 1));
	h->hash = hash;
	h->len = (uint32_t)len;
	memcpy(atom_of(h)->value, s, len + 1);
	h->next = table[b];
	table[b] = h;
	table_count++;
	pthread_mutex_unlock(&table_lock);
	return (atom_of(h));
}

extern "C" atom_t *
atom_get_consume(char *s)
{
	atom_t *a = atom_get(s);

	free(s);
	return (a);
}

extern "C" const char *
atom_pretty(const atom_t *a, const char *dflt)
{
	return (a != ATOM_NULL ? a->value : dflt);
}

extern "C" unsigned int
atom_hash(const atom_t *a)
{
	return (a != ATOM_NULL ? header_of(a)->hash : 0);
}
