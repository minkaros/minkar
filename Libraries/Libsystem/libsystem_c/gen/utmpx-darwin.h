/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What NetBSD/utmpx.c, utmpx-darwin.c and util/ share about utmpx: the
 * state behind a utmpx_t, the 32-bit record the file holds on every
 * architecture, and the helpers that log a record to the system log.
 * Written for Minkar from the code that uses it.
 *
 * The magic tag, struct _utmpx and TEST_UTMPX_T's message are Minkar's
 * own decision (11 Dec 2026): utmpx_t is opaque, and no published binary
 * sees inside it. Which of these symbols libSystem exports is interface:
 * on the reference build (~/ref-libinfo, clean-room group libsystem_info,
 * 11 Dec 2026) dlsym() finds none of __utx_magic__, _utmpx_asl,
 * _utmpx_working_copy, _utmpx32_64 and _utmpx64_32, so they are hidden;
 * their callers are all in libsystem_c.
 */

#ifndef _UTMPX_DARWIN_H_
#define _UTMPX_DARWIN_H_

#include <sys/cdefs.h>
#include <sys/types.h>
#include <stdint.h>
#include <stdio.h>
#include <pthread.h>
#include <utmpx.h>
#include <utmpx_thread.h>

/*
 * The record of the utmpx file: struct utmpx as it is laid out with a
 * 32-bit time, so that the file reads the same in every process.
 */
struct utmpx32 {
	char		ut_user[_UTX_USERSIZE];
	char		ut_id[_UTX_IDSIZE];
	char		ut_line[_UTX_LINESIZE];
	int32_t		ut_pid;
	int16_t		ut_type;
	struct {
		int32_t	tv_sec;
		int32_t	tv_usec;
	} ut_tv;			/* 4-byte aligned, as on i386 */
	char		ut_host[_UTX_HOSTSIZE];
	uint32_t	ut_pad[16];
};

/* A utmpx_t starts with this tag, which TEST_UTMPX_T checks. */
#define UTMPX_MAGIC	8
#define __UTX_MAGIC__	"utmpx\0\0\0"
extern const char __utx_magic__[UTMPX_MAGIC]
		    __attribute__((visibility("hidden")));

struct _utmpx {
	char		magic[UTMPX_MAGIC];
	struct utmpx	ut;		/* the record read or written last */
	int		readonly;	/* fp was opened for reading only */
	int		utfile_system;	/* utfile is _PATH_UTMPX, not ours */
	FILE		*fp;
	char		*utfile;
	pthread_mutex_t	utmpx_mutex;
};

extern void abort_report_np(const char *, ...) __dead2 __printflike(1, 2);

#define TEST_UTMPX_T(name, U)						\
	do {								\
		if ((U) == NULL || memcmp((U)->magic, __utx_magic__,	\
		    UTMPX_MAGIC) != 0)					\
			abort_report_np("%s: invalid utmpx_t", (name));	\
	} while (0)

#define UTMPX_LOCK(U)	pthread_mutex_lock(&(U)->utmpx_mutex)
#define UTMPX_UNLOCK(U)	pthread_mutex_unlock(&(U)->utmpx_mutex)

__BEGIN_DECLS

extern const char _utmpx_vers[] __attribute__((visibility("hidden")));

struct _utmpx	*__default_utx(void);
void		 __endutxent(struct _utmpx *);
struct utmpx	*__getutxent(struct _utmpx *);
struct utmpx	*__pututxline(struct _utmpx *, const struct utmpx *);
void		 __setutxent(struct _utmpx *);
int		 __utmpxname(struct _utmpx *, const char *);

/* Logs a record to the login history (the wtmpx and lastlogx of old). */
void		 _utmpx_asl(const struct utmpx *)
		    __attribute__((visibility("hidden")));

/*
 * The record with the UTMPX_*_MASK bits taken out of ut_type and, with
 * UTMPX_AUTOFILL_MASK, the fields its type needs filled in (only ut_id
 * when onlyid is set); in temp, or NULL with errno set.
 */
const struct utmpx *_utmpx_working_copy(const struct utmpx *utx,
		    struct utmpx *temp, int onlyid)
		    __attribute__((visibility("hidden")));

void		 _utmpx32_64(const struct utmpx32 *, struct utmpx *)
		    __attribute__((visibility("hidden")));
void		 _utmpx64_32(const struct utmpx *, struct utmpx32 *)
		    __attribute__((visibility("hidden")));

__END_DECLS

#endif /* _UTMPX_DARWIN_H_ */
