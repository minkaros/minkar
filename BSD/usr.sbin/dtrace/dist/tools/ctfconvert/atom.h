/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Atoms: interned strings, for ctfconvert and ctfmerge. Written for Minkar
 * from how the tools use them. Equal strings give the same atom, so atoms
 * compare by pointer (strtab.cpp's map, tdata.c). An atom's text is its
 * first byte: strtab.cpp reads an atom_t * as the string itself. Atoms are
 * never freed, and may be made from several threads (ctfmerge's).
 */

#ifndef	_ATOM_H
#define	_ATOM_H

#ifdef __cplusplus
extern "C" {
#endif

typedef struct atom {
	char	value[1];	/* the string, as long as it is */
} atom_t;

/* No name: what the tools store for an anonymous type or member. */
#define	ATOM_NULL	((atom_t *)0)

/* The atom of s (NULL gives ATOM_NULL). */
atom_t		*atom_get(const char *s);

/* atom_get, then frees s, which the caller allocated with malloc. */
atom_t		*atom_get_consume(char *s);

/* The atom's text, or dflt for ATOM_NULL. */
const char	*atom_pretty(const atom_t *a, const char *dflt);

/* A hash of the atom's text, from 0 to INT_MAX (callers take it modulo a
 * signed bucket count). ATOM_NULL hashes to 0. */
unsigned int	atom_hash(const atom_t *a);

#ifdef __cplusplus
}
#endif

#endif /* _ATOM_H */
