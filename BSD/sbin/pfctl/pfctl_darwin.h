/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * pfctl_darwin.h: what OpenBSD 4.3's pfctl uses under other names on
 * Darwin, included before each of its files.
 */

#ifndef _PFCTL_DARWIN_H
#define _PFCTL_DARWIN_H

#include <sys/types.h>
#include <sys/queue.h>

/* OpenBSD's SIMPLEQ is STAILQ elsewhere. */
#define SIMPLEQ_HEAD			STAILQ_HEAD
#define SIMPLEQ_HEAD_INITIALIZER	STAILQ_HEAD_INITIALIZER
#define SIMPLEQ_ENTRY			STAILQ_ENTRY
#define SIMPLEQ_INIT			STAILQ_INIT
#define SIMPLEQ_FIRST			STAILQ_FIRST
#define SIMPLEQ_NEXT			STAILQ_NEXT
#define SIMPLEQ_EMPTY			STAILQ_EMPTY
#define SIMPLEQ_FOREACH			STAILQ_FOREACH
#define SIMPLEQ_INSERT_HEAD		STAILQ_INSERT_HEAD
#define SIMPLEQ_INSERT_TAIL		STAILQ_INSERT_TAIL
#define SIMPLEQ_REMOVE_HEAD		STAILQ_REMOVE_HEAD

#define SIMPLEQ_END(head)		NULL

/* Darwin has one routing table: "rtable" takes only 0. */
#define RT_TABLEID_MAX			0

/* OpenBSD's TAILQ_END. */
#ifndef TAILQ_END
#define TAILQ_END(head)			NULL
#endif

/* pf_ruleset.c's (built here): Darwin 25's <net/pfvar.h> declares them
 * for the kernel only (KERNEL_PRIVATE). */
struct pf_ruleset;
struct pf_anchor;
struct pf_rule;
int	pf_get_ruleset_number(u_int8_t);
void	pf_init_ruleset(struct pf_ruleset *);
struct pf_anchor	*pf_find_anchor(const char *);
struct pf_ruleset	*pf_find_ruleset(const char *);
struct pf_ruleset	*pf_find_or_create_ruleset(const char *);
void	pf_remove_if_empty_ruleset(struct pf_ruleset *);
int	pf_anchor_setup(struct pf_rule *, const struct pf_ruleset *, const char *);

#endif /* !_PFCTL_DARWIN_H */
