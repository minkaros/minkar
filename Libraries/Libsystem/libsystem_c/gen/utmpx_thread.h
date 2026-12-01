/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * utmpx_t: an open utmpx(5) file of its own, so that a thread or a
 * program can read or write one without disturbing the process-wide
 * position that getutxent() and friends keep. Written for Minkar from
 * the functions that implement it (NetBSD/utmpx.c, utmpx-darwin.c).
 */

#ifndef _UTMPX_THREAD_H_
#define _UTMPX_THREAD_H_

#include <sys/cdefs.h>
#include <utmpx.h>

struct _utmpx;
typedef struct _utmpx *utmpx_t;

__BEGIN_DECLS

/* A handle on fname, or on the system's file when fname is NULL. */
utmpx_t		 _openutx(const char *fname);
int		 _closeutx(utmpx_t u);

void		 _endutxent(utmpx_t u);
struct utmpx	*_getutxent(utmpx_t u);
struct utmpx	*_getutxid(utmpx_t u, const struct utmpx *utx);
struct utmpx	*_getutxline(utmpx_t u, const struct utmpx *utx);
struct utmpx	*_pututxline(utmpx_t u, const struct utmpx *utx);
void		 _setutxent(utmpx_t u);
int		 _utmpxname(utmpx_t u, const char *fname);

__END_DECLS

#endif /* _UTMPX_THREAD_H_ */
