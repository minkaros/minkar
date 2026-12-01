/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Solaris functions of darwin_shim.h, on Darwin's own interfaces.
 */

#include <errno.h>
#include <fnmatch.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <sys/sysctl.h>
#include <sys/utsname.h>

#include "darwin_shim.h"

int
gmatch(const char *s, const char *p)
{
	return (fnmatch(p, s, 0) == 0);
}

int64_t
gethrtime(void)
{
	struct timespec ts;

	if (clock_gettime(CLOCK_MONOTONIC_RAW, &ts) != 0)
		return (0);
	return ((int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec);
}

long
sysinfo(int command, char *buf, long len)
{
	struct utsname u;
	const char *s;

	if (uname(&u) != 0)
		return (-1);
	switch (command) {
	case SI_SYSNAME:
		s = u.sysname;
		break;
	case SI_RELEASE:
		s = u.release;
		break;
	default:
		errno = EINVAL;
		return (-1);
	}
	if (buf != NULL && len > 0)
		(void) snprintf(buf, (size_t)len, "%s", s);
	return ((long)strlen(s) + 1);
}

int
p_online(int processor, int flag)
{
	int ncpu = 0;
	size_t size = sizeof (ncpu);

	if (flag != P_STATUS ||
	    sysctlbyname("hw.ncpu", &ncpu, &size, NULL, 0) != 0 ||
	    processor < 0 || processor >= ncpu) {
		errno = EINVAL;
		return (-1);
	}
	return (P_ONLINE);
}

/*
 * Whether a lock is held, which libdtrace asserts (dt_subr.c passes its
 * pthread locks as Solaris's lock types). pthreads cannot say who holds a
 * lock, so these say whether anyone does: a lock that can be taken was not
 * held (it is let go at once). libdtrace's mutexes are not recursive, so
 * its own thread cannot take one it holds.
 */
#include <pthread.h>

struct _lwp_mutex;
struct _rwlock;

int
_mutex_held(struct _lwp_mutex *m)
{
	pthread_mutex_t *mp = (pthread_mutex_t *)m;

	if (pthread_mutex_trylock(mp) == 0) {
		(void) pthread_mutex_unlock(mp);
		return (0);
	}
	return (1);
}

/* Held for reading or writing: no writer can get in. */
int
_rw_read_held(struct _rwlock *l)
{
	pthread_rwlock_t *lp = (pthread_rwlock_t *)l;

	if (pthread_rwlock_trywrlock(lp) == 0) {
		(void) pthread_rwlock_unlock(lp);
		return (0);
	}
	return (1);
}

/* Held for writing: no reader can get in. */
int
_rw_write_held(struct _rwlock *l)
{
	pthread_rwlock_t *lp = (pthread_rwlock_t *)l;

	if (pthread_rwlock_tryrdlock(lp) == 0) {
		(void) pthread_rwlock_unlock(lp);
		return (0);
	}
	return (1);
}
