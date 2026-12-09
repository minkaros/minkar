/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The printer database (printcap-style entries: names and properties).
 * Written for Minkar from the interface of the system's published header.
 *
 * The layout of prdb_property and prdb_ent is Minkar's own (decided
 * 2026-12-09, Docs/Decisions.md on darwin25): prdb_get and prdb_getbyname
 * in libinfo.c return NULL, so no binary ever receives these structures.
 * If a prdb_* function ever returns data again, the layout becomes
 * interface and needs a cited source.
 */

#ifndef _PRDB_H_
#define _PRDB_H_

#include <sys/cdefs.h>

typedef struct prdb_property {
	char	*pp_key;
	char	*pp_value;
} prdb_property;

typedef struct prdb_ent {
	char		**pe_name;
	unsigned int	pe_nprops;
	prdb_property	*pe_prop;
} prdb_ent;

__BEGIN_DECLS

void		 prdb_set(const char *);
const prdb_ent	*prdb_get(void);
const prdb_ent	*prdb_getbyname(const char *);
void		 prdb_end(void);

__END_DECLS

#endif /* _PRDB_H_ */
