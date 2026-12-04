/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <i386/_limits.h>, through <machine/_limits.h>: the limits that
 * <i386/limits.h> and <time.h> take from the machine, for x86.
 *
 * __DARWIN_CLK_TCK is the clock ticks per second of CLK_TCK, of
 * sysconf(_SC_CLK_TCK) and of CLOCKS_PER_SEC without __DARWIN_UNIX03:
 * 100, which getconf CLK_TCK prints on the reference system.
 */

#ifndef _I386__LIMITS_H_
#define _I386__LIMITS_H_

#if defined (__i386__) || defined (__x86_64__)

#define __DARWIN_CLK_TCK        100     /* ticks per second */

#endif /* defined (__i386__) || defined (__x86_64__) */

#endif /* _I386__LIMITS_H_ */
