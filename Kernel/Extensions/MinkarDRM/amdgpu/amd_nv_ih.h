/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * The interrupt ring of Navi 23 (IH, OSSSYS 5.0): the GPU writes one
 * 32-byte entry per interrupt to a ring in memory, moves its write
 * pointer, written back to memory too, and raises its interrupt; the
 * driver reads the entries and moves the read pointer. After amdgpu's
 * navi10_ih.c, nbio_v2_3.c and amdgpu_ih.c (MIT): its first ring, with no
 * doorbell. Plain C, for the driver and its host test.
 */

#ifndef _MINKAR_AMD_NV_IH_H
#define _MINKAR_AMD_NV_IH_H

#include "amd_nv_gart.h"

#define kNVIHEntryBytes		32
#define kNVIHClientSDMA0	8	/* SOC15_IH_CLIENTID_SDMA0 */
#define kNVIHSourceTrap		224	/* SDMA0_5_0__SRCID__SDMA_TRAP */
#define kNVIHClientGraphics	20	/* SOC15_IH_CLIENTID_GRBM_CP */
#define kNVIHSourceEnd		181	/* GFX_10_1__SRCID__CP_EOP_INTERRUPT */

struct amd_nv_ih_ring {
	uint64_t ring;		/* its address in the GPU's space, 256-byte aligned */
	uint32_t bytes;		/* a power of two, at most 256 KB */
	uint64_t wptr;		/* where the write pointer is written back */
	uint64_t dummy;		/* a page's physical address, read before the pin's interrupt */
	int msi;
};

#define SRD(reg)	io->rd(io->ctx, mmNV_##reg)
#define SWR(reg, v)	io->wr(io->ctx, mmNV_##reg, (uint32_t)(v))
#define SSET(reg, field, v)	SWR(reg, NV_SET(SRD(reg), reg##__##field, v))

/* navi10_ih_toggle_ring_interrupts. */
static inline void
nv_ih_toggle(const struct amd_nv_io *io, int on)
{
	uint32_t v = NV_SET(SRD(IH_RB_CNTL), IH_RB_CNTL__RB_ENABLE, on != 0);

	v = NV_SET(v, IH_RB_CNTL__RB_GPU_TS_ENABLE, 1);
	SWR(IH_RB_CNTL, NV_SET(v, IH_RB_CNTL__ENABLE_INTR, on != 0));
	if (!on) {
		SWR(IH_RB_RPTR, 0);
		SWR(IH_RB_WPTR, 0);
	}
}

/* force_update_wptr_for_self_int, with the threshold and the timeout amdgpu gives. */
static inline void
nv_ih_force_wptr(const struct amd_nv_io *io, int on)
{
	uint32_t v = NV_SET(SRD(IH_CNTL2), IH_CNTL2__SELF_IV_FORCE_WPTR_UPDATE_TIMEOUT, 8);

	v = NV_SET(v, IH_CNTL2__SELF_IV_FORCE_WPTR_UPDATE_ENABLE, on != 0);
	SSET(IH_RB_CNTL_RING1, RB_USED_INT_THRESHOLD, 0);
	SSET(IH_RB_CNTL_RING2, RB_USED_INT_THRESHOLD, 0);
	SWR(IH_CNTL2, v);
}

/* navi10_ih_irq_init. */
static inline void
nv_ih_start(const struct amd_nv_io *io, const struct amd_nv_ih_ring *r)
{
	uint32_t v, order = 0;

	while ((1u << order) < r->bytes / 4)
		order++;
	nv_ih_toggle(io, 0);
	/* nbio_v2_3_ih_control: no dummy read with an MSI, snooped writes. */
	SWR(INTERRUPT_CNTL2, r->dummy >> 8);
	v = NV_SET(SRD(INTERRUPT_CNTL), INTERRUPT_CNTL__IH_DUMMY_RD_OVERRIDE, 0);
	SWR(INTERRUPT_CNTL, NV_SET(v, INTERRUPT_CNTL__IH_REQ_NONSNOOP_EN, 0));
	/* navi10_ih_enable_ring. */
	SWR(IH_RB_BASE, r->ring >> 8);
	SWR(IH_RB_BASE_HI, (r->ring >> 40) & 0xff);
	v = NV_SET(SRD(IH_RB_CNTL), IH_RB_CNTL__MC_SPACE, 4);	/* the GPU's own addresses */
	v = NV_SET(v, IH_RB_CNTL__WPTR_OVERFLOW_CLEAR, 1);
	v = NV_SET(v, IH_RB_CNTL__WPTR_OVERFLOW_ENABLE, 1);
	v = NV_SET(v, IH_RB_CNTL__RB_SIZE, order);
	v = NV_SET(v, IH_RB_CNTL__WPTR_WRITEBACK_ENABLE, 1);
	v = NV_SET(v, IH_RB_CNTL__MC_SNOOP, 1);
	v = NV_SET(v, IH_RB_CNTL__MC_RO, 0);
	v = NV_SET(v, IH_RB_CNTL__MC_VMID, 0);
	SWR(IH_RB_CNTL, NV_SET(v, IH_RB_CNTL__RPTR_REARM, r->msi != 0));
	SWR(IH_RB_WPTR_ADDR_LO, r->wptr);
	SWR(IH_RB_WPTR_ADDR_HI, (r->wptr >> 32) & 0xffff);
	SWR(IH_RB_WPTR, 0);
	SWR(IH_RB_RPTR, 0);
	SWR(IH_DOORBELL_RPTR, 0);
	SSET(BIF_IH_DOORBELL_RANGE, SIZE, 0);
	nv_ih_toggle(io, 1);
	nv_ih_force_wptr(io, 1);
}

/* navi10_ih_irq_disable. */
static inline void
nv_ih_stop(const struct amd_nv_io *io)
{
	nv_ih_force_wptr(io, 0);
	nv_ih_toggle(io, 0);
}

/* After an overflow: cleared, and at once ready for the next (navi10_ih_get_wptr). */
static inline void
nv_ih_clear_overflow(const struct amd_nv_io *io)
{
	uint32_t v = NV_SET(SRD(IH_RB_CNTL), IH_RB_CNTL__WPTR_OVERFLOW_CLEAR, 1);

	SWR(IH_RB_CNTL, v);
	SWR(IH_RB_CNTL, NV_SET(v, IH_RB_CNTL__WPTR_OVERFLOW_CLEAR, 0));
}

struct nv_ih_entry {
	uint32_t client, source, ring, vmid, pasid;
	uint32_t data[4];
};

/* amdgpu_ih_decode_iv_helper. */
static inline void
nv_ih_decode(const volatile uint32_t *dw, struct nv_ih_entry *e)
{
	uint32_t first = dw[0];

	e->client = first & 0xff;
	e->source = (first >> 8) & 0xff;
	e->ring = (first >> 16) & 0xff;
	e->vmid = (first >> 24) & 0xf;
	e->pasid = dw[3] & 0xffff;
	for (unsigned i = 0; i < 4; i++)
		e->data[i] = dw[4 + i];
}

/*
 * The entries between rptr and the write pointer, each given to each();
 * returns the new read pointer. After an overflow (*overflowed) it starts
 * at the oldest entry not written over, as navi10_ih_get_wptr does.
 */
static inline uint32_t
nv_ih_drain(const volatile uint32_t *ring, uint32_t bytes, uint32_t rptr, uint32_t wptr,
    int *overflowed, void (*each)(const struct nv_ih_entry *, void *), void *info)
{
	uint32_t mask = bytes - 1;
	struct nv_ih_entry e;

	*overflowed = (wptr & NV_IH_RB_WPTR__RB_OVERFLOW_MASK) != 0;
	wptr &= mask & ~(uint32_t)(kNVIHEntryBytes - 1);
	if (*overflowed)
		rptr = (wptr + kNVIHEntryBytes) & mask;
	while (rptr != wptr) {
		nv_ih_decode(ring + rptr / 4, &e);
		each(&e, info);
		rptr = (rptr + kNVIHEntryBytes) & mask;
	}
	return rptr;
}
#undef SRD
#undef SWR
#undef SSET

#endif
