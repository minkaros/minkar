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
 * What a graphics engine of GC 10.3 has, for the clients' drivers: its sizes,
 * from the table the card's firmware leaves near the end of the VRAM
 * (amdgpu's discovery.h and amdgpu_discovery.c, MIT), and which of its units
 * this card has on, from the registers (gfx_v10_0.c, MIT). The table is
 * checked before anything in it is believed. Plain C, for the driver and its
 * host test.
 */

#ifndef _MINKAR_AMD_NV_GFX_INFO_H
#define _MINKAR_AMD_NV_GFX_INFO_H

#include "amd_nv_gfx.h"

enum {
	NV_DISCOVERY_FROM_END = 64 << 10,	/* bytes before the VRAM's end */
	NV_DISCOVERY_BYTES = 10 << 10,
	NV_DISCOVERY_SIGNATURE = 0x28211407,
	NV_GFX_ENGINES = 4, NV_GFX_ARRAYS = 2,	/* the most that are told */
};

#define GRD(reg)	io->rd(io->ctx, mmNV_##reg)
#define GWR(reg, v)	io->wr(io->ctx, mmNV_##reg, (uint32_t)(v))

struct amd_nv_gfx_info {
	uint32_t engines, arrays_per_engine, cus_per_array, rbs_per_engine;
	uint32_t l2_caches, vgprs, gs_threads, gs_table_depth, gs_buffer_depth;
	uint32_t double_offchip, wave_size;
	uint32_t cu_mask[NV_GFX_ENGINES][NV_GFX_ARRAYS];
	uint32_t cus, rb_mask, rbs, l2_disabled, addr_config;
};

static inline uint32_t
nv_info_u16(const uint8_t *p)
{
	return (uint32_t)p[0] | (uint32_t)p[1] << 8;
}

static inline uint32_t
nv_info_u32(const uint8_t *p)
{
	return nv_info_u16(p) | nv_info_u16(p + 2) << 16;
}

static inline uint32_t
nv_info_count(uint32_t mask)
{
	uint32_t n = 0;
	for (; mask != 0; mask &= mask - 1)
		n++;
	return n;
}

/* The sizes, from the table's NV_DISCOVERY_BYTES. 0, or why it is not taken:
 * 1 no table, 2 a sum or a size that is not right, 3 no graphics engine in
 * it, 4 sizes no chip of this family has. */
static inline int
nv_gfx_discovery(const uint8_t *table, struct amd_nv_gfx_info *info)
{
	enum { kSumFrom = 10, kGraphicsEntry = 20, kHeader = 12, kWords = 19 };
	uint32_t size = nv_info_u16(table + 10), at = nv_info_u16(table + kGraphicsEntry);
	uint32_t w[kWords];
	uint16_t sum = 0;

	if (nv_info_u32(table) != NV_DISCOVERY_SIGNATURE)
		return 1;
	if (size <= kSumFrom || size > NV_DISCOVERY_BYTES)
		return 2;
	for (uint32_t i = kSumFrom; i < size; i++)
		sum = (uint16_t)(sum + table[i]);
	if (sum != nv_info_u16(table + 8))
		return 2;
	if (at == 0 || at + kHeader + sizeof(w) > size || nv_info_u16(table + at + 4) != 1)
		return 3;
	for (unsigned i = 0; i < kWords; i++)
		w[i] = nv_info_u32(table + at + kHeader + i * 4);
	if (w[0] == 0 || w[0] > NV_GFX_ENGINES || w[16] == 0 || w[16] > NV_GFX_ARRAYS || w[1] > 16 || w[2] > 16 ||
	    w[1] + w[2] == 0 || w[1] + w[2] > 16 || w[3] == 0 || w[3] % w[16] != 0 || w[3] > 32 / w[0] ||
	    w[4] == 0 || w[4] > 32)
		return 4;
	info->engines = w[0];
	info->cus_per_array = 2 * (w[1] + w[2]);
	info->rbs_per_engine = w[3];
	info->l2_caches = w[4];
	info->vgprs = w[5];
	info->gs_threads = w[6];
	info->gs_table_depth = w[7];
	info->gs_buffer_depth = w[8];
	info->double_offchip = w[10];
	info->wave_size = w[11];
	info->arrays_per_engine = w[16];
	return 0;
}

/* The units that are on, with the sizes known. */
static inline void
nv_gfx_units(const struct amd_nv_io *io, struct amd_nv_gfx_info *info)
{
	uint32_t rbs = info->rbs_per_engine / info->arrays_per_engine, off;

	info->cus = info->rb_mask = 0;
	for (uint32_t se = 0; se < NV_GFX_ENGINES; se++)
		for (uint32_t sa = 0; sa < NV_GFX_ARRAYS; sa++) {
			info->cu_mask[se][sa] = 0;
			if (se >= info->engines || sa >= info->arrays_per_engine)
				continue;
			uint32_t pick = NV_SET(0, GRBM_GFX_INDEX__INSTANCE_BROADCAST_WRITES, 1);
			pick = NV_SET(pick, GRBM_GFX_INDEX__SE_INDEX, se);
			GWR(GRBM_GFX_INDEX, NV_SET(pick, GRBM_GFX_INDEX__SA_INDEX, sa));
			off = NV_GET(GRD(CC_RB_BACKEND_DISABLE) | GRD(GC_USER_RB_BACKEND_DISABLE),
			    CC_RB_BACKEND_DISABLE__BACKEND_DISABLE);
			info->rb_mask |= (~off & ((1ull << rbs) - 1)) << ((se * info->arrays_per_engine + sa) * rbs);
			off = NV_GET(GRD(CC_GC_SHADER_ARRAY_CONFIG), CC_GC_SHADER_ARRAY_CONFIG__INACTIVE_WGPS) |
			    NV_GET(GRD(GC_USER_SHADER_ARRAY_CONFIG), GC_USER_SHADER_ARRAY_CONFIG__INACTIVE_WGPS);
			for (uint32_t pair = 0; pair < info->cus_per_array / 2; pair++)
				if (!(off >> pair & 1))
					info->cu_mask[se][sa] |= 3u << 2 * pair;
			info->cus += nv_info_count(info->cu_mask[se][sa]);
		}
	uint32_t all = NV_SET(0, GRBM_GFX_INDEX__INSTANCE_BROADCAST_WRITES, 1);
	all = NV_SET(all, GRBM_GFX_INDEX__SA_BROADCAST_WRITES, 1);
	GWR(GRBM_GFX_INDEX, NV_SET(all, GRBM_GFX_INDEX__SE_BROADCAST_WRITES, 1));
	info->rbs = nv_info_count(info->rb_mask);
	off = GRD(CGTS_TCC_DISABLE) | GRD(CGTS_USER_TCC_DISABLE);
	info->l2_disabled = NV_GET(off, CGTS_TCC_DISABLE__TCC_DISABLE) |
	    NV_GET(off, CGTS_TCC_DISABLE__HI_TCC_DISABLE) << 16;
	info->addr_config = GRD(GB_ADDR_CONFIG);
}

#undef GRD
#undef GWR

#endif
