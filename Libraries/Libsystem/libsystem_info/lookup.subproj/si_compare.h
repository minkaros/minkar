/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 *
 * Destination address ordering (RFC 6724, section 6), libsystem_info's.
 * Installed as a private header (xcodescripts/install_files.sh).
 *
 * Both functions return 1 when the first destination is more desirable
 * than the second, -1 when it is less desirable and 0 when neither is
 * preferred: the sense lookup.subproj/si_getaddrinfo.c documents where it
 * sorts getaddrinfo's answers, and the one configd's IPMonitor relies on
 * when it orders DNS servers. The prototypes are their callers'.
 */

#ifndef _SI_COMPARE_H_
#define _SI_COMPARE_H_

#include <sys/cdefs.h>
#include <sys/socket.h>
#include <stdbool.h>

__BEGIN_DECLS

/*
 * Compares two destinations with what the kernel says about each: the
 * source address it would use, the address selection policy, whether the
 * destination is on a directly attached network. dst1_ifindex and
 * dst2_ifindex scope each lookup to an interface (0: any). With
 * statistics true, what the system has learnt about the destinations is
 * used too (see si_compare.c).
 */
int si_destination_compare(const struct sockaddr *dst1, int dst1_ifindex,
    const struct sockaddr *dst2, int dst2_ifindex, bool statistics);

/*
 * Compares two destinations by their addresses alone, without asking the
 * kernel anything (for callers that must not depend on the network
 * state): RFC 6724's precedence and scope rules.
 */
int si_destination_compare_no_dependencies(const struct sockaddr *dst1,
    const struct sockaddr *dst2);

__END_DECLS

#endif /* _SI_COMPARE_H_ */
