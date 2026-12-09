/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Private to bsd/kern/kdebug.c and kdebug_common.c: the storage that holds
 * kdebug's events while tracing.
 *
 * The events live in one pool shared by every stream (a CPU, or a
 * registered coprocessor). The pool is memory in regions of KDS_REGION_EVENTS
 * events, cut into blocks of KDS_BLOCK_EVENTS; a stream takes a free block
 * when the one it writes fills, so a single busy CPU can use nearly all of
 * the pool (as the reference does: one CPU filled about 95 % of it with
 * KDBG_NOWRAP set). When no block is free, either the oldest full block of
 * any stream is taken back (events are lost and KDBG_WRAPPED is set) or,
 * with KDBG_NOWRAP, tracing stops.
 *
 * Locking: each stream has a spin lock, taken with interrupts disabled, that
 * covers its list of blocks and the block it writes; the pool lock covers
 * the free list and moving blocks between lists. Order: stream locks in
 * ascending order, then the pool lock. A writer holds only its own stream
 * lock; the reader holds all of them while it merges a batch.
 */

#ifndef BSD_KERN_KDEBUG_STORE_H
#define BSD_KERN_KDEBUG_STORE_H

#include <sys/kdebug_private.h>
#include <stdbool.h>
#include <stdint.h>

/*
 * KERN_KDSETUP rounds the size asked down to whole blocks of 2048 events,
 * with at least 64 blocks plus 4 per CPU (measured on the reference with
 * 1, 2, 4, 8 and 16 CPUs: 0 to 2000 events give 139264, 147456, 163840,
 * 196608 and 262144; 200000 gives 198656, 1000000 gives 999424, 4000000
 * gives 3999744 and 16770848 gives 16769024).
 */
#define KDS_BLOCK_EVENTS       2048U
#define KDS_MIN_BLOCKS         64U
#define KDS_MIN_BLOCKS_PER_CPU 4U

/*
 * The storage the trace=<n> boot-arg makes has at least 128 blocks plus 4
 * per CPU, the CPUs being those of the machine (measured on the reference
 * with trace=1, read with KERN_KDGETBUF right after boot: 1, 2, 4, 8 and
 * 16 CPUs give 270336, 278528, 294912, 327680 and 393216; 8 CPUs with
 * 2 GiB and with trace=100000 give 327680; trace=300000 gives 299008 with
 * 1 CPU and 327680 with 8).
 */
#define KDS_MIN_BLOCKS_BOOT    128U

/* Memory is taken in regions of 16 blocks (internal, not visible). */
#define KDS_BLOCKS_PER_REGION 16U
#define KDS_REGION_EVENTS     (KDS_BLOCKS_PER_REGION * KDS_BLOCK_EVENTS)

/*
 * Streams: one per CPU (cpu_number() is below KDS_MAX_CPUS), then one per
 * registered coprocessor. Both limits are internal and could not be
 * measured: the reference is a RELEASE kernel, so KERN_KDTEST (the only
 * way to register coprocessors from user space) returns ENOTSUP. 256 CPUs
 * is above the 24 threads of PC 2.
 */
#define KDS_MAX_CPUS    256U
#define KDS_MAX_COPROCS 8U
#define KDS_MAX_STREAMS (KDS_MAX_CPUS + KDS_MAX_COPROCS)

#define KDS_NONE UINT32_MAX

struct kds_block {
	uint32_t kb_next;       /* next block of the stream, or free */
	uint32_t kb_read;       /* next event to read */
	uint32_t kb_write;      /* next event to write */
};

struct kds_stream {
	uint32_t ks_head;       /* oldest block, KDS_NONE if none */
	uint32_t ks_tail;       /* block being written, KDS_NONE if none */
	bool ks_lost;           /* events of this stream were dropped */
	uint64_t ks_last_ts;    /* timestamp of the last event written */
};

/* The result of trying to add an event. */
enum kds_put {
	KDS_PUT_OK,
	KDS_PUT_DROPPED,        /* dropped, tracing goes on */
	KDS_PUT_FULL_STOP,      /* dropped, tracing must stop (KDBG_NOWRAP) */
};

/* kdebug_common.c */
int kds_init(uint32_t nevents, uint32_t nstreams);
void kds_free(void);
bool kds_ready(void);
uint32_t kds_capacity(void);
uint32_t kds_used(void);
enum kds_put kds_put(uint32_t stream, const kd_buf *ev, bool nowrap,
    bool *wrapped);

/*
 * Reading: kds_read() moves at most `max` events, older than `cutoff`, in
 * timestamp order, into `out`, a kernel buffer; it returns how many. If
 * events were lost since the last read, the first one moved is a
 * TRACE_LOST_EVENTS event.
 */
uint32_t kds_read(kd_buf *out, uint32_t max, uint64_t cutoff, bool *lost);

#endif /* !defined(BSD_KERN_KDEBUG_STORE_H) */
