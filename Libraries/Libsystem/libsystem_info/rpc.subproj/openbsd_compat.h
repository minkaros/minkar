/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What OpenBSD's libc sources of RPC and YP expect from the rest of
 * OpenBSD's libc: its symbol-visibility macros, reallocarray() and
 * <endian.h>. Included before each of those sources (libsystem_info's
 * makefile), never installed.
 */

#ifndef _LIBINFO_OPENBSD_COMPAT_H_
#define _LIBINFO_OPENBSD_COMPAT_H_

#include <sys/cdefs.h>
#include <sys/types.h>
#include <machine/endian.h>
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>

/* OpenBSD's libc names its own calls apart; here they are the calls. */
#define DEF_WEAK(x)
#define DEF_STRONG(x)
#define PROTO_NORMAL(x)
#define PROTO_DEPRECATED(x)
#define WRAP(x)			x
#define __BEGIN_HIDDEN_DECLS	__BEGIN_DECLS
#define __END_HIDDEN_DECLS	__END_DECLS

/* malloc(nmemb * size) that fails on overflow instead of wrapping. */
static inline void *
openbsd_reallocarray(void *p, size_t nmemb, size_t size)
{
	if (size != 0 && nmemb > SIZE_MAX / size) {
		errno = ENOMEM;
		return NULL;
	}
	return realloc(p, nmemb * size);
}
#define reallocarray	openbsd_reallocarray

#ifndef HOST_NAME_MAX
#define HOST_NAME_MAX		255	/* _POSIX_HOST_NAME_MAX */
#endif
#ifndef INFTIM
#define INFTIM			(-1)	/* poll(): wait for ever */
#endif
#define PROTO_STD_DEPRECATED(x)
#define PROTO_WRAP(x)

/* <sys/time.h>'s timespec arithmetic on OpenBSD. */
#ifndef timespecclear
#define timespecclear(tsp)	((tsp)->tv_sec = (tsp)->tv_nsec = 0)
#define timespecisset(tsp)	((tsp)->tv_sec || (tsp)->tv_nsec)
#define timespeccmp(tsp, usp, cmp)					\
	(((tsp)->tv_sec == (usp)->tv_sec) ?				\
	    ((tsp)->tv_nsec cmp (usp)->tv_nsec) :			\
	    ((tsp)->tv_sec cmp (usp)->tv_sec))
#define timespecadd(tsp, usp, vsp) do {					\
	(vsp)->tv_sec = (tsp)->tv_sec + (usp)->tv_sec;			\
	(vsp)->tv_nsec = (tsp)->tv_nsec + (usp)->tv_nsec;		\
	if ((vsp)->tv_nsec >= 1000000000L) {				\
		(vsp)->tv_sec++;					\
		(vsp)->tv_nsec -= 1000000000L;				\
	}								\
} while (0)
#define timespecsub(tsp, usp, vsp) do {					\
	(vsp)->tv_sec = (tsp)->tv_sec - (usp)->tv_sec;			\
	(vsp)->tv_nsec = (tsp)->tv_nsec - (usp)->tv_nsec;		\
	if ((vsp)->tv_nsec < 0) {					\
		(vsp)->tv_sec--;					\
		(vsp)->tv_nsec += 1000000000L;				\
	}								\
} while (0)
#endif

#ifndef TIMEVAL_TO_TIMESPEC
#define TIMEVAL_TO_TIMESPEC(tv, ts) do {				\
	(ts)->tv_sec = (tv)->tv_sec;					\
	(ts)->tv_nsec = (tv)->tv_usec * 1000;				\
} while (0)
#endif

/* ppoll() with no signal mask: poll() with the timeout in milliseconds. */
#include <poll.h>
#include <time.h>
static inline int
openbsd_ppoll(struct pollfd *fds, nfds_t nfds, const struct timespec *ts,
    const void *sigmask)
{
	int ms = -1;

	(void)sigmask;		/* every caller passes NULL */
	if (ts != NULL) {
		long long t = (long long)ts->tv_sec * 1000 +
		    (ts->tv_nsec + 999999) / 1000000;
		ms = t > 0x7fffffff ? 0x7fffffff : (int)t;
	}
	return poll(fds, nfds, ms);
}
#define ppoll	openbsd_ppoll

/* What OpenBSD declares in its libc-internal headers. */
#include <rpc/rpc.h>
#include <rpc/xdr.h>
__BEGIN_DECLS
int		__xprt_register(SVCXPRT *);
enum auth_stat	_svcauth_unix(struct svc_req *, struct rpc_msg *);
enum auth_stat	_svcauth_short(struct svc_req *, struct rpc_msg *);
__END_DECLS

/* strtonum(): a number in [min, max], or 0 and a reason in *errstrp. */
#include <limits.h>
static inline long long
openbsd_strtonum(const char *s, long long min, long long max,
    const char **errstrp)
{
	char *end;
	long long v;
	int save = errno;

	errno = 0;
	*errstrp = NULL;
	if (min > max) {
		*errstrp = "invalid";
		errno = EINVAL;
		return 0;
	}
	v = strtoll(s, &end, 10);
	if (end == s || *end != '\0') {
		*errstrp = "invalid";
		errno = EINVAL;
		return 0;
	}
	if ((v == LLONG_MIN && errno == ERANGE) || v < min) {
		*errstrp = "too small";
		errno = ERANGE;
		return 0;
	}
	if ((v == LLONG_MAX && errno == ERANGE) || v > max) {
		*errstrp = "too large";
		errno = ERANGE;
		return 0;
	}
	errno = save;
	return v;
}
#define strtonum	openbsd_strtonum

/* "thread_private.h": a mutex for each name. */
#include <pthread.h>
#define _THREAD_PRIVATE_KEY(name)					\
	static pthread_mutex_t _thread_private_##name = PTHREAD_MUTEX_INITIALIZER
#define _THREAD_PRIVATE_MUTEX_LOCK(name)				\
	pthread_mutex_lock(&_thread_private_##name)
#define _THREAD_PRIVATE_MUTEX_UNLOCK(name)				\
	pthread_mutex_unlock(&_thread_private_##name)

#endif /* _LIBINFO_OPENBSD_COMPAT_H_ */
