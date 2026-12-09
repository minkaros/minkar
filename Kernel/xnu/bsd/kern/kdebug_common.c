/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * kdebug's event storage (bsd/kern/kdebug_store.h): the pool of blocks the
 * streams write into, and the reader that merges them in timestamp order.
 * Nothing here filters or decides what to trace; kdebug.c does.
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/errno.h>
#include <sys/kdebug.h>
#include <sys/kdebug_private.h>
#include <kern/locks.h>
#include <kern/kalloc.h>
#include <machine/machine_routines.h>
#include <vm/vm_kern_xnu.h>

#include "kdebug_store.h"

static LCK_GRP_DECLARE(kds_lck_grp, "kdebug-storage");
static LCK_SPIN_DECLARE(kds_pool_lock, &kds_lck_grp);

/* Static, so that a writer can always take its lock, buffers or not. */
static lck_spin_t kds_stream_locks[KDS_MAX_STREAMS];
static struct kds_stream kds_streams[KDS_MAX_STREAMS];
static bool kds_locks_ready;

/* Set up by kds_init(); kds_live is read under a stream lock. */
static bool kds_live;
static vm_offset_t *kds_regions;
static uint32_t kds_nregions;
static struct kds_block *kds_blocks;
static uint32_t kds_nblocks;
static uint32_t kds_nstreams;
static uint32_t kds_free_head = KDS_NONE;
static uint32_t kds_nfree;
/* Set when a block was taken back; cleared by the reader. */
static bool kds_any_lost;

static inline kd_buf *
kds_event(uint32_t block, uint32_t i)
{
	vm_offset_t base = kds_regions[block / KDS_BLOCKS_PER_REGION];

	return (kd_buf *)base + (block % KDS_BLOCKS_PER_REGION) * KDS_BLOCK_EVENTS + i;
}

static void
kds_locks_init(void)
{
	if (kds_locks_ready) {
		return;
	}
	for (uint32_t i = 0; i < KDS_MAX_STREAMS; i++) {
		lck_spin_init(&kds_stream_locks[i], &kds_lck_grp, LCK_ATTR_NULL);
		kds_streams[i].ks_head = KDS_NONE;
		kds_streams[i].ks_tail = KDS_NONE;
	}
	kds_locks_ready = true;
}

static void
kds_lock_all(void)
{
	for (uint32_t i = 0; i < KDS_MAX_STREAMS; i++) {
		lck_spin_lock(&kds_stream_locks[i]);
	}
	lck_spin_lock(&kds_pool_lock);
}

/* The reader blocks only the streams in use; the others drop events. */
static void
kds_lock_used(uint32_t nstreams)
{
	for (uint32_t i = 0; i < nstreams; i++) {
		lck_spin_lock(&kds_stream_locks[i]);
	}
	lck_spin_lock(&kds_pool_lock);
}

static void
kds_unlock_used(uint32_t nstreams)
{
	lck_spin_unlock(&kds_pool_lock);
	for (uint32_t i = nstreams; i > 0; i--) {
		lck_spin_unlock(&kds_stream_locks[i - 1]);
	}
}

static void
kds_unlock_all(void)
{
	lck_spin_unlock(&kds_pool_lock);
	for (uint32_t i = KDS_MAX_STREAMS; i > 0; i--) {
		lck_spin_unlock(&kds_stream_locks[i - 1]);
	}
}

static void
kds_release_memory(vm_offset_t *regions, uint32_t nregions,
    struct kds_block *blocks, uint32_t nblocks)
{
	if (regions != NULL) {
		for (uint32_t i = 0; i < nregions; i++) {
			if (regions[i] != 0) {
				kmem_free(kernel_map, regions[i],
				    (vm_size_t)KDS_REGION_EVENTS * sizeof(kd_buf));
			}
		}
		kfree_data(regions, nregions * sizeof(vm_offset_t));
	}
	if (blocks != NULL) {
		kfree_data(blocks, nblocks * sizeof(struct kds_block));
	}
}

/*
 * Called with tracing disabled and the ktrace lock held; any storage is
 * freed first. `nevents` is a whole number of blocks.
 */
int
kds_init(uint32_t nevents, uint32_t nstreams)
{
	uint32_t nblocks = nevents / KDS_BLOCK_EVENTS;
	uint32_t nregions = (nblocks + KDS_BLOCKS_PER_REGION - 1) /
	    KDS_BLOCKS_PER_REGION;
	vm_offset_t *regions;
	struct kds_block *blocks;
	boolean_t intr;

	kds_locks_init();
	kds_free();

	if (nregions == 0 || nstreams == 0 || nstreams > KDS_MAX_STREAMS) {
		return EINVAL;
	}

	regions = kalloc_data(nregions * sizeof(vm_offset_t), Z_WAITOK | Z_ZERO);
	blocks = kalloc_data(nblocks * sizeof(struct kds_block), Z_WAITOK | Z_ZERO);
	if (regions == NULL || blocks == NULL) {
		kds_release_memory(regions, nregions, blocks, nblocks);
		return ENOMEM;
	}
	for (uint32_t i = 0; i < nregions; i++) {
		kern_return_t kr = kmem_alloc(kernel_map, &regions[i],
		    (vm_size_t)KDS_REGION_EVENTS * sizeof(kd_buf),
		    KMA_DATA | KMA_ZERO, VM_KERN_MEMORY_DIAG);
		if (kr != KERN_SUCCESS) {
			regions[i] = 0;
			kds_release_memory(regions, nregions, blocks, nblocks);
			return ENOMEM;
		}
	}
	for (uint32_t i = 0; i < nblocks; i++) {
		blocks[i].kb_next = (i + 1 < nblocks) ? i + 1 : KDS_NONE;
	}

	intr = ml_set_interrupts_enabled(FALSE);
	kds_lock_all();
	kds_regions = regions;
	kds_nregions = nregions;
	kds_blocks = blocks;
	kds_nblocks = nblocks;
	kds_nstreams = nstreams;
	kds_free_head = 0;
	kds_nfree = nblocks;
	kds_any_lost = false;
	for (uint32_t i = 0; i < KDS_MAX_STREAMS; i++) {
		kds_streams[i].ks_head = KDS_NONE;
		kds_streams[i].ks_tail = KDS_NONE;
		kds_streams[i].ks_lost = false;
		kds_streams[i].ks_last_ts = 0;
	}
	kds_live = true;
	kds_unlock_all();
	ml_set_interrupts_enabled(intr);
	return 0;
}

void
kds_free(void)
{
	vm_offset_t *regions;
	struct kds_block *blocks;
	uint32_t nregions, nblocks;
	boolean_t intr;

	if (!kds_locks_ready) {
		return;
	}

	/* Once every lock has been taken, no writer is inside. */
	intr = ml_set_interrupts_enabled(FALSE);
	kds_lock_all();
	regions = kds_regions;
	nregions = kds_nregions;
	blocks = kds_blocks;
	nblocks = kds_nblocks;
	kds_live = false;
	kds_regions = NULL;
	kds_nregions = 0;
	kds_blocks = NULL;
	kds_nblocks = 0;
	kds_nstreams = 0;
	kds_free_head = KDS_NONE;
	kds_nfree = 0;
	kds_unlock_all();
	ml_set_interrupts_enabled(intr);

	kds_release_memory(regions, nregions, blocks, nblocks);
}

bool
kds_ready(void)
{
	return kds_live;
}

uint32_t
kds_capacity(void)
{
	return kds_nblocks * KDS_BLOCK_EVENTS;
}

uint32_t
kds_used(void)
{
	uint32_t nblocks = kds_nblocks, nfree = kds_nfree;

	return nblocks > nfree ? (nblocks - nfree) * KDS_BLOCK_EVENTS : 0;
}

/*
 * A block for `stream`, with the pool lock held: a free one, or, unless
 * `nowrap`, the full block holding the oldest events of any stream.
 */
static uint32_t
kds_take_block(bool nowrap, bool *wrapped)
{
	uint32_t b = kds_free_head, victim_stream = KDS_NONE;
	uint64_t oldest = UINT64_MAX;

	if (b != KDS_NONE) {
		kds_free_head = kds_blocks[b].kb_next;
		kds_nfree--;
		return b;
	}
	if (nowrap) {
		return KDS_NONE;
	}

	for (uint32_t s = 0; s < kds_nstreams; s++) {
		uint32_t h = kds_streams[s].ks_head;
		struct kds_block *kb;

		if (h == KDS_NONE || h == kds_streams[s].ks_tail) {
			continue;
		}
		kb = &kds_blocks[h];
		if (kb->kb_read >= kb->kb_write) {
			continue;
		}
		uint64_t ts = kds_event(h, kb->kb_read)->timestamp;
		if (ts < oldest) {
			oldest = ts;
			victim_stream = s;
		}
	}
	if (victim_stream == KDS_NONE) {
		return KDS_NONE;
	}

	b = kds_streams[victim_stream].ks_head;
	kds_streams[victim_stream].ks_head = kds_blocks[b].kb_next;
	kds_streams[victim_stream].ks_lost = true;
	kds_any_lost = true;
	*wrapped = true;
	return b;
}

/* Called with interrupts disabled. */
enum kds_put
kds_put(uint32_t stream, const kd_buf *ev, bool nowrap, bool *wrapped)
{
	struct kds_stream *ks;
	uint32_t b;

	if (stream >= KDS_MAX_STREAMS || !kds_locks_ready) {
		return KDS_PUT_DROPPED;
	}

	lck_spin_lock(&kds_stream_locks[stream]);
	if (!kds_live || stream >= kds_nstreams) {
		lck_spin_unlock(&kds_stream_locks[stream]);
		return KDS_PUT_DROPPED;
	}
	ks = &kds_streams[stream];
	b = ks->ks_tail;
	if (b == KDS_NONE || kds_blocks[b].kb_write >= KDS_BLOCK_EVENTS) {
		uint32_t nb;

		lck_spin_lock(&kds_pool_lock);
		nb = kds_take_block(nowrap, wrapped);
		if (nb != KDS_NONE) {
			kds_blocks[nb].kb_next = KDS_NONE;
			kds_blocks[nb].kb_read = 0;
			kds_blocks[nb].kb_write = 0;
			if (ks->ks_tail != KDS_NONE) {
				kds_blocks[ks->ks_tail].kb_next = nb;
			}
			if (ks->ks_head == KDS_NONE) {
				ks->ks_head = nb;
			}
			ks->ks_tail = nb;
		}
		lck_spin_unlock(&kds_pool_lock);
		if (nb == KDS_NONE) {
			ks->ks_lost = true;
			lck_spin_unlock(&kds_stream_locks[stream]);
			return nowrap ? KDS_PUT_FULL_STOP : KDS_PUT_DROPPED;
		}
		b = nb;
	}
	*kds_event(b, kds_blocks[b].kb_write) = *ev;
	kds_blocks[b].kb_write++;
	ks->ks_last_ts = ev->timestamp;
	lck_spin_unlock(&kds_stream_locks[stream]);
	return KDS_PUT_OK;
}

/* All locks held: the stream whose next event is the oldest, up to cutoff. */
static uint32_t
kds_next_stream(uint64_t cutoff, uint64_t *tsp)
{
	uint32_t best = KDS_NONE;
	uint64_t best_ts = UINT64_MAX;

	for (uint32_t s = 0; s < kds_nstreams; s++) {
		uint32_t h = kds_streams[s].ks_head;
		uint64_t ts;

		if (h == KDS_NONE || kds_blocks[h].kb_read >= kds_blocks[h].kb_write) {
			continue;
		}
		ts = kds_event(h, kds_blocks[h].kb_read)->timestamp;
		if (ts > cutoff) {
			continue;
		}
		if (ts < best_ts) {
			best_ts = ts;
			best = s;
		}
	}
	*tsp = best_ts;
	return best;
}

/* Moves past the oldest event of stream `s`, freeing its block if done. */
static void
kds_consume(uint32_t s)
{
	struct kds_stream *ks = &kds_streams[s];
	uint32_t h = ks->ks_head;
	struct kds_block *kb = &kds_blocks[h];

	kb->kb_read++;
	if (kb->kb_read == kb->kb_write && kb->kb_write == KDS_BLOCK_EVENTS) {
		/* Read to the end of a full block: back to the pool. */
		ks->ks_head = kb->kb_next;
		if (ks->ks_tail == h) {
			ks->ks_tail = KDS_NONE;
			ks->ks_head = KDS_NONE;
		}
		kb->kb_next = kds_free_head;
		kds_free_head = h;
		kds_nfree++;
	}
}

/*
 * After a loss, events older than the earliest one still kept by a stream
 * that lost some are dropped, so the trace does not start with other
 * streams' events from before the gap (measured: after a wrap the
 * reference's first event past the marker is from the stream that wrapped,
 * and it returns about five blocks fewer). The earliest, not the latest:
 * a quiet stream whose only full block was taken keeps only recent events,
 * and cutting there dropped about 22000 events more than the reference.
 */
static void
kds_drop_before_loss(uint64_t cutoff)
{
	uint64_t barrier = UINT64_MAX, ts;
	uint32_t s;

	for (s = 0; s < kds_nstreams; s++) {
		struct kds_stream *ks = &kds_streams[s];
		struct kds_block *kb;

		if (!ks->ks_lost || ks->ks_head == KDS_NONE) {
			continue;
		}
		kb = &kds_blocks[ks->ks_head];
		if (kb->kb_read < kb->kb_write) {
			ts = kds_event(ks->ks_head, kb->kb_read)->timestamp;
			if (ts < barrier) {
				barrier = ts;
			}
		}
	}
	if (barrier == UINT64_MAX) {
		return;
	}
	while ((s = kds_next_stream(cutoff, &ts)) != KDS_NONE && ts < barrier) {
		kds_consume(s);
	}
}

uint32_t
kds_read(kd_buf *out, uint32_t max, uint64_t cutoff, bool *lost)
{
	uint32_t n = 0, nstreams;
	boolean_t intr;

	*lost = false;
	if (!kds_locks_ready || max == 0) {
		return 0;
	}

	intr = ml_set_interrupts_enabled(FALSE);
	/* kds_nstreams changes only under every lock, with no reader. */
	nstreams = kds_nstreams;
	kds_lock_used(nstreams);
	if (!kds_live) {
		kds_unlock_used(nstreams);
		ml_set_interrupts_enabled(intr);
		return 0;
	}

	if (kds_any_lost) {
		uint64_t ts;

		kds_drop_before_loss(cutoff);
		kds_any_lost = false;
		for (uint32_t s = 0; s < kds_nstreams; s++) {
			kds_streams[s].ks_lost = false;
		}
		*lost = true;
		/* The marker comes first: it gets the oldest timestamp kept. */
		if (kds_next_stream(cutoff, &ts) == KDS_NONE) {
			ts = cutoff;
		}
		bzero(&out[0], sizeof(out[0]));
		out[0].debugid = TRACE_LOST_EVENTS;
		out[0].timestamp = ts;
		n = 1;
	}

	while (n < max) {
		uint64_t ts;
		uint32_t s = kds_next_stream(cutoff, &ts);
		struct kds_block *kb;

		if (s == KDS_NONE) {
			break;
		}
		kb = &kds_blocks[kds_streams[s].ks_head];
		out[n++] = *kds_event(kds_streams[s].ks_head, kb->kb_read);
		kds_consume(s);
	}

	kds_unlock_used(nstreams);
	ml_set_interrupts_enabled(intr);
	return n;
}
