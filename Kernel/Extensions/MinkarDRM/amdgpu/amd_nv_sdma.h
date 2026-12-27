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
 * The copy engine of Navi 23 (SDMA 5.2), its first instance and that one's
 * graphics ring: how it is started and stopped, and the packets of a copy
 * and a fence (amdgpu's sdma_v5_2.c and navi10_sdma_pkt_open.h, MIT), with
 * no doorbell: the write pointer goes through its register. Plain C, for
 * the driver and its host test.
 */

#ifndef _MINKAR_AMD_NV_SDMA_H
#define _MINKAR_AMD_NV_SDMA_H

#include "amd_nv_gart.h"

#define NV_SDMA_MAX_COPY	(1u << 22)	/* sdma_v5_2_buffer_funcs */

struct amd_nv_sdma_ring {
	uint64_t ring;		/* its address in the GPU's space, 256-byte aligned */
	uint32_t words;		/* a power of two */
	uint64_t rptr, wptr;	/* where the engine writes and polls them */
};

#define SRD(reg)	io->rd(io->ctx, mmNV_##reg)
#define SWR(reg, v)	io->wr(io->ctx, mmNV_##reg, (uint32_t)(v))
#define SSET(reg, field, v)	SWR(reg, NV_SET(SRD(reg), reg##__##field, v))

/* sdma_v5_2_soft_reset. */
static inline void
nv_sdma_reset(const struct amd_nv_io *io)
{
	SSET(GRBM_SOFT_RESET, SOFT_RESET_SDMA0, 1);
	(void)SRD(GRBM_SOFT_RESET);
	io->usleep(io->ctx, 50);
	SSET(GRBM_SOFT_RESET, SOFT_RESET_SDMA0, 0);
	(void)SRD(GRBM_SOFT_RESET);
	io->usleep(io->ctx, 50);
}

/* sdma_v5_2_ctx_switch_enable, with amdgpu's quantum of 32 units. */
static inline void
nv_sdma_switch(const struct amd_nv_io *io, int on)
{
	if (on) {
		uint32_t quantum = 32u << NV_SDMA0_PHASE0_QUANTUM__VALUE__SHIFT;
		SWR(SDMA0_PHASE0_QUANTUM, quantum);
		SWR(SDMA0_PHASE1_QUANTUM, quantum);
		SWR(SDMA0_PHASE2_QUANTUM, quantum);
	}
	SSET(SDMA0_CNTL, AUTO_CTXSW_ENABLE, on != 0);
}

/*
 * An engine that does not get through what it was told, brought to a stop
 * before its reset: a reset alone leaves its processor waiting
 * (sdma_v5_2_stop_queue of Linux 6.18, MIT). The microseconds it took to
 * freeze; ~0 when it did not and is still working.
 */
static inline unsigned
nv_sdma_freeze(const struct amd_nv_io *io)
{
	const unsigned most = 100000;	/* amdgpu's usec_timeout */
	unsigned us;

	SSET(SDMA0_GFX_RB_CNTL, RB_ENABLE, 0);
	SSET(SDMA0_GFX_IB_CNTL, IB_ENABLE, 0);
	SSET(SDMA0_FREEZE, FREEZE, 1);
	for (us = 0; us < most && !(SRD(SDMA0_FREEZE) & NV_SDMA0_FREEZE__FROZEN_MASK); us++)
		io->usleep(io->ctx, 1);
	if (us == most && (SRD(SDMA0_STATUS1_REG) & 0x3ff) != 0x3ff)
		us = ~0u;
	SSET(SDMA0_F32_CNTL, HALT, 1);
	SSET(SDMA0_CNTL, UTC_L1_ENABLE, 0);
	return us;
}

static inline void
nv_sdma_unfreeze(const struct amd_nv_io *io)
{
	SSET(SDMA0_FREEZE, FREEZE, 0);
}

/* The RLC told that the graphics block's clocks are to stay as they are,
 * around a reset (gfx_v10_0_set_safe_mode and gfx_v10_0_unset_safe_mode). */
static inline void
nv_rlc_safe_mode(const struct amd_nv_io *io, int on)
{
	SWR(RLC_SAFE_MODE, NV_RLC_SAFE_MODE__CMD_MASK | (on ? 1u << NV_RLC_SAFE_MODE__MESSAGE__SHIFT : 0));
	for (unsigned us = 0; on && us < 100000 && (SRD(RLC_SAFE_MODE) & NV_RLC_SAFE_MODE__CMD_MASK); us++)
		io->usleep(io->ctx, 1);
}

/*
 * After its reset, its processor running with context switches on before
 * its ring is set up (sdma_v5_2_gfx_resume).
 */
static inline void
nv_sdma_resume(const struct amd_nv_io *io, const struct amd_nv_sdma_ring *r)
{
	uint32_t cntl, v, order = 0;

	SSET(SDMA0_F32_CNTL, HALT, 0);
	nv_sdma_switch(io, 1);
	while ((1u << order) < r->words)
		order++;
	SWR(SDMA0_SEM_WAIT_FAIL_TIMER_CNTL, 0);
	cntl = NV_SET(SRD(SDMA0_GFX_RB_CNTL), SDMA0_GFX_RB_CNTL__RB_SIZE, order);
	SWR(SDMA0_GFX_RB_CNTL, cntl);
	SWR(SDMA0_GFX_RB_RPTR, 0);
	SWR(SDMA0_GFX_RB_RPTR_HI, 0);
	SWR(SDMA0_GFX_RB_WPTR, 0);
	SWR(SDMA0_GFX_RB_WPTR_HI, 0);
	SWR(SDMA0_GFX_RB_WPTR_POLL_ADDR_LO, r->wptr);
	SWR(SDMA0_GFX_RB_WPTR_POLL_ADDR_HI, r->wptr >> 32);
	SSET(SDMA0_GFX_RB_WPTR_POLL_CNTL, F32_POLL_ENABLE, 1);
	SWR(SDMA0_GFX_RB_RPTR_ADDR_HI, r->rptr >> 32);
	SWR(SDMA0_GFX_RB_RPTR_ADDR_LO, r->rptr & 0xfffffffc);
	cntl = NV_SET(cntl, SDMA0_GFX_RB_CNTL__RPTR_WRITEBACK_ENABLE, 1);
	SWR(SDMA0_GFX_RB_BASE, r->ring >> 8);
	SWR(SDMA0_GFX_RB_BASE_HI, r->ring >> 40);
	SWR(SDMA0_GFX_MINOR_PTR_UPDATE, 1);
	SWR(SDMA0_GFX_RB_WPTR, 0);
	SWR(SDMA0_GFX_RB_WPTR_HI, 0);
	SSET(SDMA0_GFX_DOORBELL, ENABLE, 0);
	SWR(SDMA0_GFX_DOORBELL_OFFSET, SRD(SDMA0_GFX_DOORBELL_OFFSET));
	SWR(SDMA0_GFX_MINOR_PTR_UPDATE, 0);
	v = NV_SET(SRD(SDMA0_CNTL), SDMA0_CNTL__UTC_L1_ENABLE, 1);
	SWR(SDMA0_CNTL, NV_SET(v, SDMA0_CNTL__MIDCMD_PREEMPT_ENABLE, 1));
	v = NV_SET(SRD(SDMA0_UTCL1_CNTL), SDMA0_UTCL1_CNTL__RESP_MODE, 3);
	SWR(SDMA0_UTCL1_CNTL, NV_SET(v, SDMA0_UTCL1_CNTL__REDO_DELAY, 9));
	/* The caches' default policies for reads and writes. */
	v = SRD(SDMA0_UTCL1_PAGE) & 0xff0fff;
	SWR(SDMA0_UTCL1_PAGE, v | 0x00000002 << 12 | 0x00000003 << 14 | NV_SDMA0_UTCL1_PAGE__LLC_NOALLOC_MASK);
	SSET(SDMA0_F32_CNTL, HALT, 0);
	SWR(SDMA0_GFX_RB_CNTL, NV_SET(cntl, SDMA0_GFX_RB_CNTL__RB_ENABLE, 1));
	SSET(SDMA0_GFX_IB_CNTL, IB_ENABLE, 1);
}

/* sdma_v5_2_start, one instance. */
static inline void
nv_sdma_start(const struct amd_nv_io *io, const struct amd_nv_sdma_ring *r)
{
	nv_sdma_reset(io);
	nv_sdma_resume(io, r);
}

/* sdma_v5_2_hw_fini: no switches, no ring, and the engine halted. */
static inline void
nv_sdma_stop(const struct amd_nv_io *io)
{
	nv_sdma_switch(io, 0);
	SSET(SDMA0_GFX_RB_CNTL, RB_ENABLE, 0);
	SSET(SDMA0_GFX_IB_CNTL, IB_ENABLE, 0);
	SSET(SDMA0_F32_CNTL, HALT, 1);
}

/* At most NV_SDMA_MAX_COPY bytes; seven words. */
static inline unsigned
nv_sdma_copy(uint32_t w[7], uint64_t to, uint64_t from, uint32_t bytes)
{
	w[0] = 1;	/* SDMA_OP_COPY, linear */
	w[1] = bytes - 1;
	w[2] = 0;
	w[3] = (uint32_t)from;
	w[4] = (uint32_t)(from >> 32);
	w[5] = (uint32_t)to;
	w[6] = (uint32_t)(to >> 32);
	return 7;
}

/* Four words. */
static inline unsigned
nv_sdma_fence(uint32_t w[4], uint64_t at, uint32_t value)
{
	w[0] = 5 | NV_MTYPE_UC << 16;	/* SDMA_OP_FENCE, uncached */
	w[1] = (uint32_t)at;
	w[2] = (uint32_t)(at >> 32);
	w[3] = value;
	return 4;
}

/* An interrupt when the ring gets here; two words (a fence before it). */
static inline unsigned
nv_sdma_trap(uint32_t w[2])
{
	w[0] = 6;	/* SDMA_OP_TRAP */
	w[1] = 0;
	return 2;
}

/*
 * A client's buffer of words commands (32-byte aligned, a multiple of
 * eight), run in its address space: at most 13 words. The packet has to
 * end on eight, so next, the ring's write pointer in words, says how many
 * empty ones come before it (sdma_v5_2_ring_emit_ib).
 */
static inline unsigned
nv_sdma_indirect(uint32_t w[13], uint32_t next, unsigned vmid, uint64_t at, uint32_t words)
{
	unsigned n = 0;

	while ((next + n + 6) & 7)
		w[n++] = 0;	/* SDMA_OP_NOP */
	w[n++] = 4 | (vmid & 0xf) << 16;	/* SDMA_OP_INDIRECT */
	w[n++] = (uint32_t)at & 0xffffffe0;
	w[n++] = (uint32_t)(at >> 32);
	w[n++] = words;
	w[n++] = 0;		/* where to save a preempted one: nowhere */
	w[n++] = 0;
	return n;
}

/* A value in every word of a range, at most 4 MB (sdma_v5_2_emit_fill_buffer). */
static inline unsigned
nv_sdma_fill(uint32_t w[5], uint64_t to, uint32_t value, uint32_t bytes)
{
	w[0] = 11;	/* SDMA_OP_CONST_FILL, words */
	w[1] = (uint32_t)to;
	w[2] = (uint32_t)(to >> 32);
	w[3] = value;
	w[4] = bytes - 1;
	return 5;
}

/* A register written; three words (sdma_v5_2_ring_emit_wreg). */
static inline unsigned
nv_sdma_write_register(uint32_t w[3], uint32_t reg, uint32_t value)
{
	w[0] = 14 | 0xfu << 28;	/* SDMA_OP_SRBM_WRITE, all four bytes */
	w[1] = reg;
	w[2] = value;
	return 3;
}

/* Nothing after it until the word at an address is value; six words
 * (sdma_v5_2_ring_emit_pipeline_sync). */
static inline unsigned
nv_sdma_wait(uint32_t w[6], uint64_t at, uint32_t value)
{
	w[0] = 8 | 3u << 28 | 1u << 31;	/* SDMA_OP_POLL_REGMEM: equal, memory */
	w[1] = (uint32_t)at & 0xfffffffc;
	w[2] = (uint32_t)(at >> 32);
	w[3] = value;
	w[4] = 0xffffffff;
	w[5] = 0xfffu << 16 | 4;	/* again and again */
	return 6;
}

/* sdma_v5_2_set_trap_irq_state. */
static inline void
nv_sdma_trap_enable(const struct amd_nv_io *io, int on)
{
	SSET(SDMA0_CNTL, TRAP_ENABLE, on != 0);
}
#undef SRD
#undef SWR
#undef SSET

#endif
