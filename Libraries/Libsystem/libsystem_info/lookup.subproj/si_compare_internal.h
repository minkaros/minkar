/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 *
 * Destination ordering within libsystem_info only: si_compare.c's
 * snapshot functions, which si_getaddrinfo.c sorts getaddrinfo's answers
 * with. Not installed, and not exported from the library.
 *
 * A snapshot holds what the kernel says about a list of destinations,
 * asked once, for sorting them all: getaddrinfo takes one for each answer
 * it sorts, sorts with it and frees it, so that the kernel is asked once
 * per destination and the interface list read once per sort, not again
 * for every comparison (and not at all while si_compare.c's one-second
 * cache of the kernel's answers holds them).
 */

#ifndef _SI_COMPARE_INTERNAL_H_
#define _SI_COMPARE_INTERNAL_H_

#include <sys/cdefs.h>
#include <sys/socket.h>
#include <stdbool.h>
#include <stddef.h>

__BEGIN_DECLS

typedef struct si_destination_snapshot si_destination_snapshot_t;

/*
 * dst holds count destinations (none NULL); they must stay valid until the
 * snapshot is freed. Returns NULL when memory runs out.
 */
__attribute__((visibility("hidden")))
si_destination_snapshot_t *si_destination_snapshot_create(
    const struct sockaddr * const *dst, size_t count, bool statistics);

/*
 * Fills order[0 .. count-1] with the destinations' indexes, the most
 * desirable first, as qsort(3) with si_destination_compare would.
 */
__attribute__((visibility("hidden")))
void si_destination_snapshot_sort(si_destination_snapshot_t *snapshot, size_t *order);

__attribute__((visibility("hidden")))
void si_destination_snapshot_free(si_destination_snapshot_t *snapshot);

__END_DECLS

#endif /* _SI_COMPARE_INTERNAL_H_ */
