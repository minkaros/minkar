/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the Solaris-born dtrace and CTF code needs that Darwin's headers
 * lack, written for Minkar from what its users leave undeclared (libctf's
 * ctf_impl.h; libdtrace's dt_regset.h, dt_strtab.h, dis_tables.h and the
 * files that call these functions; ctfconvert's hash.c, dump.c,
 * strtab.cpp and ctf_headers.h) and from the Solaris interfaces' public
 * manual pages (gmatch(3GEN), gethrtime(3C), sysinfo(2), p_online(2)).
 * darwin_shim.c implements the functions.
 */

#ifndef	_DARWIN_SHIM_H
#define	_DARWIN_SHIM_H

#include <stdint.h>
#include <sys/types.h>

/* Solaris's short names of the integer types. */
typedef unsigned char		uchar_t;
typedef unsigned short		ushort_t;
typedef unsigned int		uint_t;
typedef unsigned long		ulong_t;
typedef long long		longlong_t;
typedef unsigned long long	u_longlong_t;

/* x rounded up to a multiple of align, a power of two (Solaris's
 * <sys/sysmacros.h>; libctf's ctf_create.c). */
#ifndef P2ROUNDUP
#define	P2ROUNDUP(x, align)	(-(-(x) & -(align)))
#endif

/*
 * sysconf names Darwin lacks. dt_sysconf (dt_subr.c) answers them itself
 * from hw.ncpu and never passes them to sysconf, so they only need to be
 * apart from Darwin's own _SC_ values.
 */
#define	_SC_CPUID_MAX		0x7fff0001
#define	_SC_NPROCESSORS_MAX	0x7fff0002

/* sysinfo(2)'s requests (dt_open.c asks for the system's name and release). */
#define	SI_SYSNAME		1
#define	SI_RELEASE		2

/* p_online(2): P_STATUS asks for a processor's state; P_ONLINE is the
 * state of a processor that exists. */
#define	P_STATUS		0
#define	P_ONLINE		1

#ifdef __cplusplus
extern "C" {
#endif

/* Nonzero when s matches the shell pattern p. */
int		gmatch(const char *s, const char *p);

/* Nanoseconds from a monotonic clock. */
int64_t		gethrtime(void);

/* The string asked for into buf (at most len bytes, with its NUL); returns
 * the length it needs with the NUL, or -1. */
long		sysinfo(int command, char *buf, long len);

/* For P_STATUS: P_ONLINE for a processor that exists, -1 (EINVAL)
 * for one that does not. */
int		p_online(int processor, int flag);

#ifdef __cplusplus
}
#endif

#endif /* _DARWIN_SHIM_H */
