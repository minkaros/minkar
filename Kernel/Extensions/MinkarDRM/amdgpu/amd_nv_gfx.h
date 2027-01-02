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
 * The graphics engine of Navi 23 (GC 10.3.4) and its command processor's
 * ring: how it is started once the RLC has loaded its firmware, and the
 * packets of the ring (amdgpu's gfx_v10_0.c, nv.c and nvd.h, MIT). The ring
 * is a queue with its descriptor in memory, which this firmware reads (with
 * none it reads address 0 and stops), put into the registers by the driver,
 * as amdgpu's gfx_v10_0_gfx_queue_init_register did (Linux 5.10, MIT), with
 * no doorbell; no queue of the compute processor is used, since the ring
 * runs compute work too. Plain C, for the driver and
 * its host test.
 */

#ifndef _MINKAR_AMD_NV_GFX_H
#define _MINKAR_AMD_NV_GFX_H

#include "amd_nv_gart.h"
#include "amd_nv_gfx_regs.h"

#define NV_PM4(op, n)	(3u << 30 | (uint32_t)(op) << 8 | ((uint32_t)(n) & 0x3fff) << 16)
enum {
	NV_PM4_NOP = 0x10, NV_PM4_SET_BASE = 0x11, NV_PM4_CLEAR_STATE = 0x12, NV_PM4_CONTEXT_CONTROL = 0x28,
	NV_PM4_WRITE_DATA = 0x37, NV_PM4_WAIT_REG_MEM = 0x3c, NV_PM4_INDIRECT_BUFFER = 0x3f,
	NV_PM4_COPY_DATA = 0x40,
	NV_PM4_RELEASE_MEM = 0x49, NV_PM4_PREAMBLE_CNTL = 0x4a, NV_PM4_ACQUIRE_MEM = 0x58,
	NV_PM4_SET_CONTEXT_REG = 0x69, NV_PM4_SET_UCONFIG_REG = 0x79, NV_PM4_SWITCH_BUFFER = 0x8b, NV_PM4_FRAME_CONTROL = 0x90,
	NV_CONTEXT_REGS = 0xa000, NV_UCONFIG_REGS = 0xc000,
	NV_GFX_RING_ALIGN = 256,	/* words: the processor reads that many at a time */
	NV_GFX_CLEAR_WORDS = 1024,	/* room for the clear state's commands */
	NV_GFX_JOB_WORDS = 32,		/* the most nv_gfx_job writes */
};

struct amd_nv_gfx_ring {
	uint64_t ring;		/* its address in the GPU's space, 256-byte aligned */
	uint32_t words;		/* a power of two */
	uint64_t rptr, wptr;	/* where the processor writes and polls them */
	uint64_t clear;		/* the clear state's commands (nv_gfx_clear), for the RLC */
	uint32_t clear_words;
	uint64_t mqd;		/* the queue's descriptor, 256-byte aligned */
	volatile uint32_t *mqd_words;	/* the same, for the driver to write */
};

#define GRD(reg)	io->rd(io->ctx, mmNV_##reg)
#define GWR(reg, v)	io->wr(io->ctx, mmNV_##reg, (uint32_t)(v))
#define GSET(reg, field, v)	GWR(reg, NV_SET(GRD(reg), reg##__##field, v))

/* Which context's registers of the shaders' memory are reached (nv_grbm_select). */
static inline void
nv_gfx_select(const struct amd_nv_io *io, unsigned vmid)
{
	GWR(GRBM_GFX_CNTL, NV_SET(0, GRBM_GFX_CNTL__VMID, vmid));
}

/* gfx_v10_0_init_golden_registers. */
static inline void
nv_gfx_golden_registers(const struct amd_nv_io *io)
{
	for (unsigned i = 0; i < sizeof(nv_gfx_golden) / sizeof(nv_gfx_golden[0]); i++) {
		const uint32_t *g = nv_gfx_golden[i];
		uint32_t v = g[1] == 0xffffffff ? g[2] : (io->rd(io->ctx, g[0]) & ~g[1]) | (g[2] & g[1]);
		io->wr(io->ctx, g[0], v);
	}
}

/*
 * Seven registers that programs write under another number, mapped to
 * theirs, unless they are already (gfx_v10_0_check_grbm_cam_remapping,
 * _setup_grbm_cam_remapping). False: they were.
 */
static inline bool
nv_gfx_remap(const struct amd_nv_io *io)
{
	static const uint32_t map[7][2] = {
		{ mmNV_VGT_TF_RING_SIZE_UMD, mmNV_VGT_TF_RING_SIZE },
		{ mmNV_VGT_TF_MEMORY_BASE_UMD, mmNV_VGT_TF_MEMORY_BASE },
		{ mmNV_VGT_TF_MEMORY_BASE_HI_UMD, mmNV_VGT_TF_MEMORY_BASE_HI },
		{ mmNV_VGT_HS_OFFCHIP_PARAM_UMD, mmNV_VGT_HS_OFFCHIP_PARAM },
		{ mmNV_VGT_ESGS_RING_SIZE_UMD, mmNV_VGT_ESGS_RING_SIZE },
		{ mmNV_VGT_GSVS_RING_SIZE_UMD, mmNV_VGT_GSVS_RING_SIZE },
		{ mmNV_SPI_CONFIG_CNTL_REMAP, mmNV_SPI_CONFIG_CNTL },
	};
	const uint32_t pattern = 0xdeadbeef;
	uint32_t was = GRD(VGT_ESGS_RING_SIZE);

	GWR(VGT_ESGS_RING_SIZE, 0);
	GWR(VGT_ESGS_RING_SIZE_UMD, pattern);
	if (GRD(VGT_ESGS_RING_SIZE) == pattern) {
		GWR(VGT_ESGS_RING_SIZE_UMD, was);
		return false;
	}
	GWR(VGT_ESGS_RING_SIZE, was);
	GWR(GRBM_CAM_INDEX, 0);		/* it goes up with each one written */
	for (unsigned i = 0; i < 7; i++) {
		GWR(GRBM_CAM_DATA_UPPER, 0);
		GWR(GRBM_CAM_DATA, map[i][0] << NV_GRBM_CAM_DATA__CAM_ADDR__SHIFT |
		    map[i][1] << NV_GRBM_CAM_DATA__CAM_REMAPADDR__SHIFT);
	}
	return true;
}

/*
 * gfx_v10_0_constants_init. Every context but the kernel's is a client's
 * here, where amdgpu leaves the upper half to its compute driver; none has
 * the global data share, whose contents would pass from one to another.
 */
static inline void
nv_gfx_constants(const struct amd_nv_io *io)
{
	uint32_t config = NV_SET(0, SH_MEM_CONFIG__ALIGNMENT_MODE, 3);	/* any alignment, 64 bits */
	uint32_t bases = NV_SET(0, SH_MEM_BASES__PRIVATE_BASE, 0x1000);

	config = NV_SET(config, SH_MEM_CONFIG__INITIAL_INST_PREFETCH, 3);
	bases = NV_SET(bases, SH_MEM_BASES__SHARED_BASE, 0x2000);
	GSET(GRBM_CNTL, READ_TIMEOUT, 0xff);
	GWR(GRBM_GFX_INDEX, NV_GRBM_GFX_INDEX__INSTANCE_BROADCAST_WRITES_MASK |
	    NV_GRBM_GFX_INDEX__SE_BROADCAST_WRITES_MASK | NV_GRBM_GFX_INDEX__SA_BROADCAST_WRITES_MASK);
	GSET(DB_RING_CONTROL, COUNTER_CONTROL, 1);	/* one pipe */
	for (unsigned i = 0; i < kNVVMContexts; i++) {
		nv_gfx_select(io, i);
		GWR(SH_MEM_CONFIG, config);
		if (i != 0)
			GWR(SH_MEM_BASES, bases);
	}
	nv_gfx_select(io, 0);
	for (unsigned i = 1; i < kNVVMContexts; i++) {
		io->wr(io->ctx, mmNV_GDS_VMID0_BASE + 2 * i, 0);
		io->wr(io->ctx, mmNV_GDS_VMID0_SIZE + 2 * i, 0);
		io->wr(io->ctx, mmNV_GDS_GWS_VMID0 + i, 0);
		io->wr(io->ctx, mmNV_GDS_OA_VMID0 + i, 0);
	}
}

/* The context registers' first values, as commands: how many words
 * (gfx_v10_0_get_csb_buffer; at most NV_GFX_CLEAR_WORDS). */
static inline unsigned
nv_gfx_clear(uint32_t w[NV_GFX_CLEAR_WORDS])
{
	const unsigned count = sizeof(nv_gfx_clear_state) / 4;
	unsigned n = 0;

	w[n++] = NV_PM4(NV_PM4_PREAMBLE_CNTL, 0);
	w[n++] = 2u << 28;	/* the clear state begins */
	w[n++] = NV_PM4(NV_PM4_CONTEXT_CONTROL, 1);
	w[n++] = 0x80000000;
	w[n++] = 0x80000000;
	for (unsigned i = 0; i < count; ) {
		uint32_t reg = nv_gfx_clear_state[i++], values = nv_gfx_clear_state[i++];
		w[n++] = NV_PM4(NV_PM4_SET_CONTEXT_REG, values);
		w[n++] = reg - NV_CONTEXT_REGS;
		while (values-- > 0)
			w[n++] = nv_gfx_clear_state[i++];
	}
	w[n++] = NV_PM4(NV_PM4_SET_CONTEXT_REG, 1);
	w[n++] = mmNV_PA_SC_TILE_STEERING_OVERRIDE - NV_CONTEXT_REGS;
	w[n++] = 0;		/* GC 10.3 */
	w[n++] = NV_PM4(NV_PM4_PREAMBLE_CNTL, 0);
	w[n++] = 3u << 28;	/* and ends */
	w[n++] = NV_PM4(NV_PM4_CLEAR_STATE, 0);
	w[n++] = 0;
	return n;
}

/* The RLC, running since it loaded the firmware (gfx_v10_0_rlc_resume). */
static inline void
nv_gfx_rlc(const struct amd_nv_io *io, const struct amd_nv_gfx_ring *r)
{
	uint32_t v = GRD(RLC_SPM_MC_CNTL), spm = NV_SET(v, RLC_SPM_MC_CNTL__RLC_SPM_VMID, 0xf);

	GWR(RLC_CSIB_ADDR_HI, r->clear >> 32);
	GWR(RLC_CSIB_ADDR_LO, r->clear & 0xfffffffc);
	GWR(RLC_CSIB_LENGTH, r->clear_words);
	if (spm != v)
		GWR(RLC_SPM_MC_CNTL, spm);
	GWR(RLC_SRM_CNTL, GRD(RLC_SRM_CNTL) | NV_RLC_SRM_CNTL__AUTO_INCR_ADDR_MASK | NV_RLC_SRM_CNTL__SRM_ENABLE_MASK);
}

/* gfx_v10_0_enable_gui_idle_interrupt, off. */
static inline void
nv_gfx_no_idle_interrupts(const struct amd_nv_io *io)
{
	uint32_t v = GRD(CP_INT_CNTL_RING0);

	v &= ~(NV_CP_INT_CNTL_RING0__CNTX_BUSY_INT_ENABLE_MASK | NV_CP_INT_CNTL_RING0__CNTX_EMPTY_INT_ENABLE_MASK |
	    NV_CP_INT_CNTL_RING0__CMP_BUSY_INT_ENABLE_MASK | NV_CP_INT_CNTL_RING0__GFX_IDLE_INT_ENABLE_MASK);
	GWR(CP_INT_CNTL_RING0, v);
}

/*
 * The clocks of the graphics block's parts that have nothing to do, off
 * while it works (gfx_v10_0_update_medium_grain_clock_gating; Navi 23 has
 * no light sleep of the memories). The RLC in its safe mode meanwhile. The
 * override register before and after, in the result's halves.
 */
static inline uint64_t
nv_gfx_medium_gating(const struct amd_nv_io *io, int on)
{
	const uint32_t overrides = NV_RLC_CGTT_MGCG_OVERRIDE__GRBM_CGTT_SCLK_OVERRIDE_MASK |
	    NV_RLC_CGTT_MGCG_OVERRIDE__RLC_CGTT_SCLK_OVERRIDE_MASK | NV_RLC_CGTT_MGCG_OVERRIDE__GFXIP_MGCG_OVERRIDE_MASK |
	    NV_RLC_CGTT_MGCG_OVERRIDE__GFXIP_MGLS_OVERRIDE_MASK | NV_RLC_CGTT_MGCG_OVERRIDE__GFXIP_FGCG_OVERRIDE_MASK |
	    NV_RLC_CGTT_MGCG_OVERRIDE__ENABLE_CGTS_LEGACY_MASK;

	if (on) {
		GWR(GRBM_GFX_INDEX, 0xe0000000);
		GWR(CGTT_WD_CLK_CTRL, 0xff000000);
		GWR(CGTT_VGT_CLK_CTRL, 0xff000000);
		GWR(CGTT_IA_CLK_CTRL, 0xff000000);
	}
	uint32_t was = GRD(RLC_CGTT_MGCG_OVERRIDE), v = on ? was & ~overrides : was | overrides;
	if (v != was)
		GWR(RLC_CGTT_MGCG_OVERRIDE, v);
	return (uint64_t)was << 32 | GRD(RLC_CGTT_MGCG_OVERRIDE);
}

/* The command processor runs or is halted; false: it did not come to rest
 * in 100 ms (gfx_v10_0_cp_gfx_enable). */
static inline bool
nv_gfx_enable(const struct amd_nv_io *io, int on)
{
	uint32_t v = GRD(CP_ME_CNTL);

	v = NV_SET(v, CP_ME_CNTL__ME_HALT, !on);
	v = NV_SET(v, CP_ME_CNTL__PFP_HALT, !on);
	GWR(CP_ME_CNTL, NV_SET(v, CP_ME_CNTL__CE_HALT, !on));
	for (unsigned us = 0; us < 100000; us++) {
		if (io->rd(io->ctx, mmNV_CP_STAT) == 0)
			return true;
		io->usleep(io->ctx, 1);
	}
	return false;
}

/* The ring's queue: its descriptor written (gfx_v10_0_gfx_mqd_init) and put
 * in the registers (gfx_v10_0_gfx_queue_init_register). */
static inline void
nv_gfx_queue(const struct amd_nv_io *io, const struct amd_nv_gfx_ring *r)
{
	volatile uint32_t *q = r->mqd_words;
	uint32_t v, order = 0;

	while ((2u << order) < r->words)	/* its size, in units of eight bytes */
		order++;
	for (unsigned i = 0; i < NV_MQD_words; i++)
		q[i] = 0;
	q[NV_MQD_cp_mqd_base_addr] = (uint32_t)r->mqd & 0xfffffffc;
	q[NV_MQD_cp_mqd_base_addr_hi] = (uint32_t)(r->mqd >> 32);
	v = NV_SET(GRD(CP_GFX_MQD_CONTROL), CP_GFX_MQD_CONTROL__VMID, 0);
	v = NV_SET(v, CP_GFX_MQD_CONTROL__PRIV_STATE, 1);
	q[NV_MQD_cp_gfx_mqd_control] = NV_SET(v, CP_GFX_MQD_CONTROL__CACHE_POLICY, 0);
	q[NV_MQD_cp_gfx_hqd_queue_priority] = NV_SET(GRD(CP_GFX_HQD_QUEUE_PRIORITY),
	    CP_GFX_HQD_QUEUE_PRIORITY__PRIORITY_LEVEL, 0);
	q[NV_MQD_cp_gfx_hqd_quantum] = NV_SET(GRD(CP_GFX_HQD_QUANTUM), CP_GFX_HQD_QUANTUM__QUANTUM_EN, 1);
	q[NV_MQD_cp_gfx_hqd_base] = (uint32_t)(r->ring >> 8);
	q[NV_MQD_cp_gfx_hqd_base_hi] = (uint32_t)(r->ring >> 40);
	q[NV_MQD_cp_gfx_hqd_rptr_addr] = (uint32_t)r->rptr & 0xfffffffc;
	q[NV_MQD_cp_gfx_hqd_rptr_addr_hi] = (uint32_t)(r->rptr >> 32) & 0xffff;
	q[NV_MQD_cp_rb_wptr_poll_addr_lo] = (uint32_t)r->wptr & 0xfffffffc;
	q[NV_MQD_cp_rb_wptr_poll_addr_hi] = (uint32_t)(r->wptr >> 32) & 0xffff;
	v = NV_SET(GRD(CP_GFX_HQD_CNTL), CP_GFX_HQD_CNTL__RB_BUFSZ, order);
	q[NV_MQD_cp_gfx_hqd_cntl] = NV_SET(v, CP_GFX_HQD_CNTL__RB_BLKSZ, order - 2);
	q[NV_MQD_cp_rb_doorbell_control] = NV_SET(GRD(CP_RB_DOORBELL_CONTROL), CP_RB_DOORBELL_CONTROL__DOORBELL_EN, 0);
	q[NV_MQD_cp_gfx_hqd_rptr] = GRD(CP_GFX_HQD_RPTR);
	q[NV_MQD_cp_gfx_hqd_active] = 1;
	(void)q[NV_MQD_cp_gfx_hqd_active];	/* all of it written */

	GWR(CP_GFX_HQD_WPTR, q[NV_MQD_cp_gfx_hqd_wptr]);
	GWR(CP_GFX_HQD_WPTR_HI, q[NV_MQD_cp_gfx_hqd_wptr_hi]);
	GWR(CP_GFX_MQD_BASE_ADDR, q[NV_MQD_cp_mqd_base_addr]);
	GWR(CP_GFX_MQD_BASE_ADDR_HI, q[NV_MQD_cp_mqd_base_addr_hi]);
	GWR(CP_GFX_MQD_CONTROL, q[NV_MQD_cp_gfx_mqd_control]);
	GWR(CP_GFX_HQD_VMID, q[NV_MQD_cp_gfx_hqd_vmid]);
	GWR(CP_GFX_HQD_QUEUE_PRIORITY, q[NV_MQD_cp_gfx_hqd_queue_priority]);
	GWR(CP_GFX_HQD_QUANTUM, q[NV_MQD_cp_gfx_hqd_quantum]);
	GWR(CP_GFX_HQD_BASE, q[NV_MQD_cp_gfx_hqd_base]);
	GWR(CP_GFX_HQD_BASE_HI, q[NV_MQD_cp_gfx_hqd_base_hi]);
	GWR(CP_GFX_HQD_RPTR_ADDR, q[NV_MQD_cp_gfx_hqd_rptr_addr]);
	GWR(CP_GFX_HQD_RPTR_ADDR_HI, q[NV_MQD_cp_gfx_hqd_rptr_addr_hi]);
	GWR(CP_GFX_HQD_CNTL, q[NV_MQD_cp_gfx_hqd_cntl]);
	GWR(CP_RB_WPTR_POLL_ADDR_LO, q[NV_MQD_cp_rb_wptr_poll_addr_lo]);
	GWR(CP_RB_WPTR_POLL_ADDR_HI, q[NV_MQD_cp_rb_wptr_poll_addr_hi]);
	GWR(CP_RB_DOORBELL_CONTROL, q[NV_MQD_cp_rb_doorbell_control]);
	GWR(CP_GFX_HQD_ACTIVE, q[NV_MQD_cp_gfx_hqd_active]);
}

/* The ring, empty, and the processor on: the commands of nv_gfx_clear and
 * nv_gfx_begin go first (gfx_v10_0_kgq_init_queue, _cp_gfx_start). */
static inline bool
nv_gfx_resume(const struct amd_nv_io *io, const struct amd_nv_gfx_ring *r)
{
	nv_gfx_select(io, 0);	/* the first engine, pipe and queue too */
	nv_gfx_queue(io, r);
	nv_gfx_select(io, 0);
	GWR(CP_MAX_CONTEXT, 7);
	GWR(CP_DEVICE_ID, 1);
	return nv_gfx_enable(io, 1);
}

/* What the external power brake does to the clocks (gfx_v10_3_set_power_brake_sequence). */
static inline void
nv_gfx_power_brake(const struct amd_nv_io *io)
{
	uint32_t v = NV_SET(0, PWRBRK_STALL_PATTERN_CTRL__PWRBRK_STEP_INTERVAL, 1);

	GWR(GRBM_GFX_INDEX, NV_GRBM_GFX_INDEX__INSTANCE_BROADCAST_WRITES_MASK |
	    NV_GRBM_GFX_INDEX__SE_BROADCAST_WRITES_MASK | NV_GRBM_GFX_INDEX__SA_BROADCAST_WRITES_MASK);
	v = NV_SET(v, PWRBRK_STALL_PATTERN_CTRL__PWRBRK_BEGIN_STEP, 0x12);
	v = NV_SET(v, PWRBRK_STALL_PATTERN_CTRL__PWRBRK_END_STEP, 0x13);
	GWR(GC_CAC_IND_INDEX, mmNV_PWRBRK_STALL_PATTERN_CTRL_INDEX);
	GWR(GC_CAC_IND_DATA, NV_SET(v, PWRBRK_STALL_PATTERN_CTRL__PWRBRK_THROTTLE_PATTERN_BIT_NUMS, 0xf));
	v = NV_SET(0, GC_THROTTLE_CTRL__PWRBRK_STALL_EN, 1);
	v = NV_SET(v, GC_THROTTLE_CTRL__PATTERN_MODE, 1);
	GWR(GC_THROTTLE_CTRL, NV_SET(v, GC_THROTTLE_CTRL__RELEASE_STEP_INTERVAL, 5));
	GWR(DIDT_IND_INDEX, mmNV_DIDT_SQ_THROTTLE_CTRL_INDEX);
	GWR(DIDT_IND_DATA, NV_DIDT_SQ_THROTTLE_CTRL__PWRBRK_STALL_EN_MASK);
}

/* All of it, in gfx_v10_0_hw_init's order, up to the ring's first commands. */
static inline bool
nv_gfx_start(const struct amd_nv_io *io, const struct amd_nv_gfx_ring *r)
{
	nv_gfx_golden_registers(io);
	(void)nv_gfx_remap(io);
	nv_gfx_constants(io);
	nv_gfx_rlc(io, r);
	nv_gfx_no_idle_interrupts(io);
	return nv_gfx_resume(io, r);
}

/* After the clear state, the ring's first: four words. */
static inline unsigned
nv_gfx_begin(uint32_t w[4])
{
	w[0] = NV_PM4(NV_PM4_SET_BASE, 2);
	w[1] = 3;		/* the constant engine's partition */
	w[2] = 0x8000;
	w[3] = 0x8000;
	return 4;
}

/* n empty words. */
static inline unsigned
nv_gfx_pad(uint32_t *w, unsigned n)
{
	for (unsigned i = 0; i < n; i++)
		w[i] = NV_PM4(NV_PM4_NOP, 0x3fff);	/* one word long */
	return n;
}

/* A register of the user's own range written; three words. */
static inline unsigned
nv_gfx_write_uconfig(uint32_t w[3], uint32_t reg, uint32_t value)
{
	w[0] = NV_PM4(NV_PM4_SET_UCONFIG_REG, 1);
	w[1] = reg - NV_UCONFIG_REGS;
	w[2] = value;
	return 3;
}

/* Any register written (gfx_v10_0_ring_emit_wreg); five words. */
static inline unsigned
nv_gfx_write_register(uint32_t w[5], uint32_t reg, uint32_t value)
{
	w[0] = NV_PM4(NV_PM4_WRITE_DATA, 3);
	w[1] = 1u << 30 | 1u << 20;	/* by the prefetcher, confirmed */
	w[2] = reg;
	w[3] = 0;
	w[4] = value;
	return 5;
}

/* A word of memory written (gfx_v10_0_ring_test_ib); five words. */
static inline unsigned
nv_gfx_write_memory(uint32_t w[5], uint64_t at, uint32_t value)
{
	w[0] = NV_PM4(NV_PM4_WRITE_DATA, 3);
	w[1] = 5u << 8 | 1u << 20;	/* memory, confirmed */
	w[2] = (uint32_t)at;
	w[3] = (uint32_t)(at >> 32);
	w[4] = value;
	return 5;
}

/* Nothing after it until a word of memory is value
 * (gfx_v10_0_ring_emit_pipeline_sync); seven words. */
static inline unsigned
nv_gfx_wait(uint32_t w[7], uint64_t at, uint32_t value)
{
	w[0] = NV_PM4(NV_PM4_WAIT_REG_MEM, 5);
	w[1] = 1u << 8 | 1u << 4 | 3;	/* by the prefetcher, memory, equal */
	w[2] = (uint32_t)at;
	w[3] = (uint32_t)(at >> 32);
	w[4] = value;
	w[5] = 0xffffffff;
	w[6] = 4;
	return 7;
}

/* What was drawn written out, then value at an address, and an interrupt
 * when asked for (gfx_v10_0_ring_emit_fence); eight words. */
static inline unsigned
nv_gfx_fence(uint32_t w[8], uint64_t at, uint32_t value, bool interrupt)
{
	w[0] = NV_PM4(NV_PM4_RELEASE_MEM, 6);
	w[1] = 1u << 22 | 1u << 21 | 1u << 13 | 1u << 12 |	/* in order: L2 and its metadata */
	    3u << 25 | 0x14 | 5u << 8;	/* uncached; the caches flushed, a time stamp */
	w[2] = 1u << 29 | (interrupt ? 2u << 24 : 0);
	w[3] = (uint32_t)at;
	w[4] = (uint32_t)(at >> 32);
	w[5] = value;
	w[6] = 0;
	w[7] = 0;
	return 8;
}

/*
 * A client's buffer of words commands, run in its address space: every
 * cache dropped first, so that nothing another client left is found in
 * them, the context's registers loaded anew, the buffer, its fence, and the
 * processor's double buffer turned (amdgpu_ib_schedule, with
 * gfx_v10_0_emit_mem_sync, _emit_cntxcntl, _emit_frame_cntl,
 * _emit_ib_gfx, _emit_fence and _emit_sb). At most NV_GFX_JOB_WORDS.
 */
static inline unsigned
nv_gfx_job(uint32_t *w, unsigned vmid, uint64_t at, uint32_t words, uint64_t fence, uint32_t value, bool interrupt)
{
	unsigned n = 0;

	w[n++] = NV_PM4(NV_PM4_ACQUIRE_MEM, 6);
	w[n++] = 0;
	w[n++] = 0xffffffff;	/* all of memory */
	w[n++] = 0xffffff;
	w[n++] = 0;
	w[n++] = 0;
	w[n++] = 10;
	w[n++] = 1u << 15 | 1u << 14 | 1u << 9 | 1u << 8 | 1u << 7 | 1u << 5 | 1u << 4 | 1;
	w[n++] = NV_PM4(NV_PM4_CONTEXT_CONTROL, 1);
	w[n++] = 0x81018003;
	w[n++] = 0;
	w[n++] = NV_PM4(NV_PM4_FRAME_CONTROL, 0);
	w[n++] = 0;		/* begins, not secure */
	w[n++] = NV_PM4(NV_PM4_INDIRECT_BUFFER, 2);
	w[n++] = (uint32_t)at & 0xfffffffc;
	w[n++] = (uint32_t)(at >> 32);
	w[n++] = (words & 0xfffff) | (vmid & 0xf) << 24;
	w[n++] = NV_PM4(NV_PM4_FRAME_CONTROL, 0);
	w[n++] = 1u << 28;	/* ends */
	n += nv_gfx_fence(w + n, fence, value, interrupt);
	w[n++] = NV_PM4(NV_PM4_SWITCH_BUFFER, 0);
	w[n++] = 0;
	return n;
}

/* A word of memory copied; the encoding is Mesa's (sid.h, MIT); six words. */
static inline unsigned
nv_gfx_copy_word(uint32_t w[6], uint64_t to, uint64_t from)
{
	w[0] = NV_PM4(NV_PM4_COPY_DATA, 4);
	w[1] = 1u << 20 | 5u << 8 | 1;	/* memory to memory, confirmed */
	w[2] = (uint32_t)from;
	w[3] = (uint32_t)(from >> 32);
	w[4] = (uint32_t)to;
	w[5] = (uint32_t)(to >> 32);
	return 6;
}

/*
 * A processor that does not get through what it was told: the contexts it
 * ran and its queue dropped (while it still runs: it is who does it, as in
 * gfx_v10_0_reset_kgq), then halted, and it and the drawing blocks reset.
 * The RLC is not: the security processor gave it the firmware it loads into
 * the others. Everything is to be started again after it (nv_gfx_start).
 * The blocks are gfx_v10_0_soft_reset's, the order gfx_v11_0_soft_reset's
 * (Linux 6.18, MIT), whose firmware comes the same way. held: the contexts
 * the processor itself did not let go; the request is then taken back once
 * all it ran is gone, as gfx_v9_0_reset_kgq ends, or their next buffers
 * would never run. False: the request does not go.
 */
static inline bool
nv_gfx_reset(const struct amd_nv_io *io, uint32_t contexts, uint32_t *held)
{
	const uint32_t blocks = NV_GRBM_SOFT_RESET__SOFT_RESET_CP_MASK | NV_GRBM_SOFT_RESET__SOFT_RESET_GFX_MASK;
	uint32_t v;

	if (contexts != 0) {
		v = NV_SET(0, CP_VMID_RESET__RESET_REQUEST, contexts);
		GWR(CP_VMID_RESET, NV_SET(v, CP_VMID_RESET__PIPE0_QUEUES, 1));
		for (unsigned i = 0; i < 3; i++)	/* time for it */
			(void)GRD(CP_VMID_RESET);
		for (unsigned us = 0; us < 10000 && (GRD(CP_GFX_HQD_ACTIVE) & 1) != 0; us += 10)
			io->usleep(io->ctx, 10);
	}
	v = NV_SET(GRD(CP_ME_CNTL), CP_ME_CNTL__ME_HALT, 1);
	v = NV_SET(v, CP_ME_CNTL__PFP_HALT, 1);
	GWR(CP_ME_CNTL, NV_SET(v, CP_ME_CNTL__CE_HALT, 1));
	GWR(GRBM_SOFT_RESET, GRD(GRBM_SOFT_RESET) | blocks);
	(void)GRD(GRBM_SOFT_RESET);
	io->usleep(io->ctx, 50);
	GWR(GRBM_SOFT_RESET, GRD(GRBM_SOFT_RESET) & ~blocks);
	(void)GRD(GRBM_SOFT_RESET);
	io->usleep(io->ctx, 50);
	*held = GRD(CP_VMID_RESET);
	if (*held != 0)
		GWR(CP_VMID_RESET, 0);
	return GRD(CP_VMID_RESET) == 0;
}

/* Interrupts of the fences that ask for one
 * (gfx_v10_0_set_gfx_eop_interrupt_state). */
static inline void
nv_gfx_end_interrupts(const struct amd_nv_io *io)
{
	GSET(CP_INT_CNTL_RING0, TIME_STAMP_INT_ENABLE, 1);
}

/* Interrupts for what the processor refuses: registers and packets that are
 * the kernel's, packets it does not know (gfx_v10_0_set_priv_reg_fault_state
 * and its two neighbours). */
static inline void
nv_gfx_refusal_interrupts(const struct amd_nv_io *io)
{
	GWR(CP_INT_CNTL_RING0, GRD(CP_INT_CNTL_RING0) | NV_CP_INT_CNTL_RING0__PRIV_REG_INT_ENABLE_MASK |
	    NV_CP_INT_CNTL_RING0__PRIV_INSTR_INT_ENABLE_MASK | NV_CP_INT_CNTL_RING0__OPCODE_ERROR_INT_ENABLE_MASK);
}
#undef GRD
#undef GWR
#undef GSET

#endif
