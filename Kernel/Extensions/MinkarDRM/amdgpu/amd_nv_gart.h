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
 * The GART of Navi 23 (GMC 10.3): system memory in the GPU's address space
 * through VM context 0's one-level page table, of the graphics hub and the
 * system's, VRAM kept out of the translation by the system aperture. The
 * order and the values follow amdgpu's gfxhub_v2_1.c, mmhub_v2_0.c and
 * gmc_v10_0.c (MIT). Plain C, for the driver and its host test: registers
 * are read and written through the caller's functions.
 */

#ifndef _MINKAR_AMD_NV_GART_H
#define _MINKAR_AMD_NV_GART_H

#include <stdbool.h>
#include <stdint.h>
#include "amd_nv_hub_regs.h"

#define kNVGPUPage		4096ull
#define kNVVMContexts		16u
#define kNVInvalidateEngines	18u
#define kNVGARTEngine		17u	/* the CPU's own, as in amdgpu */
/* Clients' spaces: four levels (a depth of 3), blocks of 2 MB, 48 bits. */
#define kNVVMDepth		3u
#define kNVVMBlockSize		9u
#define kNVVMPages		(1ull << (48 - 12))

/* Page table entries (amdgpu_vm.h). The memory type: uncached, since the
 * processor shares these pages. */
#define NV_PTE_VALID		(1ull << 0)
#define NV_PTE_SYSTEM		(1ull << 1)
#define NV_PTE_SNOOPED		(1ull << 2)
#define NV_PTE_EXECUTABLE	(1ull << 4)
#define NV_PTE_READABLE		(1ull << 5)
#define NV_PTE_WRITEABLE	(1ull << 6)
#define NV_MTYPE_UC		3u
#define NV_PTE_MTYPE(m)		((uint64_t)(m) << 48)
/* A fragment: 2^n pages that follow each other in both spaces, which the
 * translation caches keep as one (amdgpu_vm_pte_fragment). Never past a
 * page table, 2 MB. */
/* In a directory's entry of level 1: no table below it, a page of 2 MB. */
#define NV_PDE_PTE		(1ull << 54)
#define NV_PTE_FRAG(n)		((uint64_t)(n) << 7)
#define NV_PTE_FRAG_OF(pte)	((unsigned)((pte) >> 7) & 31)
#define NV_PTE_FRAG_MASK	NV_PTE_FRAG(31)

#define NV_SET(v, field, x) \
	(((v) & ~NV_##field##_MASK) | (((uint32_t)(x) << NV_##field##__SHIFT) & NV_##field##_MASK))
#define NV_GET(v, field)	(((v) & NV_##field##_MASK) >> NV_##field##__SHIFT)

struct amd_nv_io {
	void *ctx;
	uint32_t (*rd)(void *ctx, uint32_t reg);
	void (*wr)(void *ctx, uint32_t reg, uint32_t value);
	void (*usleep)(void *ctx, unsigned us);
};

/* Where things are, in the GPU's space (starts and lasts) and, for what
 * the hubs read on their own, as VRAM's physical addresses. */
struct amd_nv_gart_layout {
	uint64_t vram_start, vram_end;	/* the system aperture */
	uint64_t vram_offset;		/* what a VRAM offset has added to it */
	uint64_t start, end;		/* the GART's window */
	uint64_t table;			/* its table, as an offset in VRAM */
	uint64_t scratch;		/* where faults read and write, too */
};

static inline uint64_t
nv_gart_pte(uint64_t physical)
{
	return (physical & 0x0000fffffffff000ull) | NV_PTE_VALID | NV_PTE_SYSTEM | NV_PTE_SNOOPED |
	    NV_PTE_EXECUTABLE | NV_PTE_READABLE | NV_PTE_WRITEABLE | NV_PTE_MTYPE(NV_MTYPE_UC);
}

/*
 * Reads where the firmware put VRAM and places a GART of size bytes in the
 * 4 GB after the first: below VRAM, on a boundary of 4 GB as amdgpu has
 * it, and never at address 0, which is nobody's. False if VRAM leaves no
 * room there or the sizes make no sense.
 */
static inline bool
nv_gart_place(const struct amd_nv_io *io, const struct amd_nv_hub *hub, uint64_t size,
    uint64_t table, uint64_t scratch, struct amd_nv_gart_layout *l)
{
	const uint64_t four = 4ull << 30;

	l->vram_start = (uint64_t)NV_GET(io->rd(io->ctx, hub->MC_VM_FB_LOCATION_BASE),
	    MC_VM_FB_LOCATION_BASE__FB_BASE) << 24;
	l->vram_end = ((uint64_t)NV_GET(io->rd(io->ctx, hub->MC_VM_FB_LOCATION_TOP),
	    MC_VM_FB_LOCATION_TOP__FB_TOP) << 24) | 0xffffff;
	l->vram_offset = (uint64_t)io->rd(io->ctx, hub->MC_VM_FB_OFFSET) << 24;
	l->start = four;
	l->end = l->start + size - 1;
	l->table = table;
	l->scratch = scratch;
	return size != 0 && size <= four && (size & (kNVGPUPage - 1)) == 0 &&
	    ((table | scratch) & (kNVGPUPage - 1)) == 0 &&
	    l->vram_end > l->vram_start && l->vram_start >= 2 * four &&
	    table < l->vram_end - l->vram_start && scratch < l->vram_end - l->vram_start;
}

/* One hub, from the state the firmware leaves: context 0 for the GART,
 * contexts 1 to 15 with no table of their own yet (nv_vm_set_base), faults
 * to the scratch page. */
static inline void
nv_hub_enable(const struct amd_nv_io *io, const struct amd_nv_hub *h, const struct amd_nv_gart_layout *l)
{
	uint64_t scratch = l->scratch + l->vram_offset, base = (l->table + l->vram_offset) | NV_PTE_VALID;
	uint32_t v;
	unsigned i;

#define WR(reg, value)	io->wr(io->ctx, h->reg, (uint32_t)(value))
#define RD(reg)		io->rd(io->ctx, h->reg)
	/* The GART's table and its window (init_gart_aperture_regs). */
	WR(VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32, base);
	WR(VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_HI32, base >> 32);
	WR(VM_CONTEXT0_PAGE_TABLE_START_ADDR_LO32, l->start >> 12);
	WR(VM_CONTEXT0_PAGE_TABLE_START_ADDR_HI32, l->start >> 44);
	WR(VM_CONTEXT0_PAGE_TABLE_END_ADDR_LO32, l->end >> 12);
	WR(VM_CONTEXT0_PAGE_TABLE_END_ADDR_HI32, l->end >> 44);

	/* No AGP window (its bottom above its top); VRAM as it is
	 * (init_system_aperture_regs). */
	WR(MC_VM_AGP_BASE, 0);
	WR(MC_VM_AGP_BOT, 0x00ffffff);
	WR(MC_VM_AGP_TOP, 0);
	WR(MC_VM_SYSTEM_APERTURE_LOW_ADDR, l->vram_start >> 18);
	WR(MC_VM_SYSTEM_APERTURE_HIGH_ADDR, l->vram_end >> 18);
	WR(MC_VM_SYSTEM_APERTURE_DEFAULT_ADDR_LSB, scratch >> 12);
	WR(MC_VM_SYSTEM_APERTURE_DEFAULT_ADDR_MSB, scratch >> 44);
	WR(VM_L2_PROTECTION_FAULT_DEFAULT_ADDR_LO32, scratch >> 12);
	WR(VM_L2_PROTECTION_FAULT_DEFAULT_ADDR_HI32, scratch >> 44);
	WR(VM_L2_PROTECTION_FAULT_CNTL2, NV_SET(RD(VM_L2_PROTECTION_FAULT_CNTL2),
	    VM_L2_PROTECTION_FAULT_CNTL2__ACTIVE_PAGE_MIGRATION_PTE_READ_RETRY, 1));

	/* init_tlb_regs. */
	v = RD(MC_VM_MX_L1_TLB_CNTL);
	v = NV_SET(v, MC_VM_MX_L1_TLB_CNTL__ENABLE_L1_TLB, 1);
	v = NV_SET(v, MC_VM_MX_L1_TLB_CNTL__SYSTEM_ACCESS_MODE, 3);
	v = NV_SET(v, MC_VM_MX_L1_TLB_CNTL__ENABLE_ADVANCED_DRIVER_MODEL, 1);
	v = NV_SET(v, MC_VM_MX_L1_TLB_CNTL__SYSTEM_APERTURE_UNMAPPED_ACCESS, 0);
	v = NV_SET(v, MC_VM_MX_L1_TLB_CNTL__MTYPE, NV_MTYPE_UC);
	WR(MC_VM_MX_L1_TLB_CNTL, v);

	/* init_cache_regs. */
	v = RD(VM_L2_CNTL);
	v = NV_SET(v, VM_L2_CNTL__ENABLE_L2_CACHE, 1);
	v = NV_SET(v, VM_L2_CNTL__ENABLE_L2_FRAGMENT_PROCESSING, 0);
	v = NV_SET(v, VM_L2_CNTL__ENABLE_DEFAULT_PAGE_OUT_TO_SYSTEM_MEMORY, 1);
	v = NV_SET(v, VM_L2_CNTL__L2_PDE0_CACHE_TAG_GENERATION_MODE, 0);
	v = NV_SET(v, VM_L2_CNTL__PDE_FAULT_CLASSIFICATION, 0);
	v = NV_SET(v, VM_L2_CNTL__CONTEXT1_IDENTITY_ACCESS_MODE, 1);
	v = NV_SET(v, VM_L2_CNTL__IDENTITY_MODE_FRAGMENT_SIZE, 0);
	WR(VM_L2_CNTL, v);
	v = RD(VM_L2_CNTL2);
	v = NV_SET(v, VM_L2_CNTL2__INVALIDATE_ALL_L1_TLBS, 1);
	v = NV_SET(v, VM_L2_CNTL2__INVALIDATE_L2_CACHE, 1);
	WR(VM_L2_CNTL2, v);
	v = NV_SET(h->VM_L2_CNTL3_DEFAULT, VM_L2_CNTL3__BANK_SELECT, 9);
	WR(VM_L2_CNTL3, NV_SET(v, VM_L2_CNTL3__L2_CACHE_BIGK_FRAGMENT_SIZE, 6));
	v = NV_SET(h->VM_L2_CNTL4_DEFAULT, VM_L2_CNTL4__VMC_TAP_PDE_REQUEST_PHYSICAL, 0);
	WR(VM_L2_CNTL4, NV_SET(v, VM_L2_CNTL4__VMC_TAP_PTE_REQUEST_PHYSICAL, 0));
	WR(VM_L2_CNTL5, NV_SET(h->VM_L2_CNTL5_DEFAULT, VM_L2_CNTL5__L2_CACHE_SMALLK_FRAGMENT_SIZE, 0));

	/* enable_system_domain: one level, faults not retried. */
	v = RD(VM_CONTEXT0_CNTL);
	v = NV_SET(v, VM_CONTEXT0_CNTL__ENABLE_CONTEXT, 1);
	v = NV_SET(v, VM_CONTEXT0_CNTL__PAGE_TABLE_DEPTH, 0);
	WR(VM_CONTEXT0_CNTL, NV_SET(v, VM_CONTEXT0_CNTL__RETRY_PERMISSION_OR_INVALID_PAGE_FAULT, 0));

	/* disable_identity_aperture. */
	WR(VM_L2_CONTEXT1_IDENTITY_APERTURE_LOW_ADDR_LO32, 0xffffffff);
	WR(VM_L2_CONTEXT1_IDENTITY_APERTURE_LOW_ADDR_HI32, 0xf);
	WR(VM_L2_CONTEXT1_IDENTITY_APERTURE_HIGH_ADDR_LO32, 0);
	WR(VM_L2_CONTEXT1_IDENTITY_APERTURE_HIGH_ADDR_HI32, 0);
	WR(VM_L2_CONTEXT_IDENTITY_PHYSICAL_OFFSET_LO32, 0);
	WR(VM_L2_CONTEXT_IDENTITY_PHYSICAL_OFFSET_HI32, 0);

	/* setup_vmid_config. */
	for (i = 0; i < kNVVMContexts - 1; i++) {
		uint32_t c = h->VM_CONTEXT1_CNTL + i * h->ctx_distance, a = (i + 1) * h->ctx_addr_distance;

		v = io->rd(io->ctx, c);
		v = NV_SET(v, VM_CONTEXT1_CNTL__ENABLE_CONTEXT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__PAGE_TABLE_DEPTH, kNVVMDepth);
		v = NV_SET(v, VM_CONTEXT1_CNTL__RANGE_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__DUMMY_PAGE_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__PDE0_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__VALID_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__READ_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__WRITE_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__EXECUTE_PROTECTION_FAULT_ENABLE_DEFAULT, 1);
		v = NV_SET(v, VM_CONTEXT1_CNTL__PAGE_TABLE_BLOCK_SIZE, kNVVMBlockSize - 9);
		v = NV_SET(v, VM_CONTEXT1_CNTL__RETRY_PERMISSION_OR_INVALID_PAGE_FAULT, 0);
		io->wr(io->ctx, c, v);
		io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32 + a, 0);
		io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_HI32 + a, 0);
		io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_START_ADDR_LO32 + a, 0);
		io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_START_ADDR_HI32 + a, 0);
		io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_END_ADDR_LO32 + a, (uint32_t)(kNVVMPages - 1));
		io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_END_ADDR_HI32 + a, (uint32_t)((kNVVMPages - 1) >> 32));
	}

	/* program_invalidation: every engine may drop any address. */
	for (i = 0; i < kNVInvalidateEngines; i++) {
		io->wr(io->ctx, h->VM_INVALIDATE_ENG0_ADDR_RANGE_LO32 + i * h->eng_addr_distance, 0xffffffff);
		io->wr(io->ctx, h->VM_INVALIDATE_ENG0_ADDR_RANGE_HI32 + i * h->eng_addr_distance, 0x1f);
	}

	/* set_fault_enable_default. */
	v = RD(VM_L2_PROTECTION_FAULT_CNTL);
	v |= NV_VM_L2_PROTECTION_FAULT_CNTL__RANGE_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__PDE0_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__PDE1_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__PDE2_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__TRANSLATE_FURTHER_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__NACK_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__DUMMY_PAGE_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__VALID_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__READ_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__WRITE_PROTECTION_FAULT_ENABLE_DEFAULT_MASK |
	    NV_VM_L2_PROTECTION_FAULT_CNTL__EXECUTE_PROTECTION_FAULT_ENABLE_DEFAULT_MASK;
	WR(VM_L2_PROTECTION_FAULT_CNTL, v);
}

/* A client's space: its top directory, at an offset in VRAM. */
static inline void
nv_vm_set_base(const struct amd_nv_io *io, const struct amd_nv_hub *h, const struct amd_nv_gart_layout *l,
    unsigned vmid, uint64_t directory)
{
	uint64_t base = (directory + l->vram_offset) | NV_PTE_VALID;

	io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32 + vmid * h->ctx_addr_distance, (uint32_t)base);
	io->wr(io->ctx, h->VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_HI32 + vmid * h->ctx_addr_distance,
	    (uint32_t)(base >> 32));
}

/* What a client may do with a page of its own: always read it, and write it
 * or run it (commands, shaders) as access says. */
#define NV_PTE_ACCESS		(NV_PTE_WRITEABLE | NV_PTE_EXECUTABLE)

/* A page of VRAM for a client, by its offset in VRAM; uncached. */
static inline uint64_t
nv_vm_pte_vram(const struct amd_nv_gart_layout *l, uint64_t offset, uint64_t access)
{
	return ((offset + l->vram_offset) & 0x0000fffffffff000ull) | NV_PTE_VALID | NV_PTE_READABLE |
	    (access & NV_PTE_ACCESS) | NV_PTE_MTYPE(NV_MTYPE_UC);
}

/* A page of system memory for a client, by its physical address: snooped. */
static inline uint64_t
nv_vm_pte_system(uint64_t physical, uint64_t access)
{
	return (physical & 0x0000fffffffff000ull) | NV_PTE_VALID | NV_PTE_SYSTEM | NV_PTE_SNOOPED |
	    NV_PTE_READABLE | (access & NV_PTE_ACCESS) | NV_PTE_MTYPE(NV_MTYPE_UC);
}

/* The largest fragment that starts at va, is at address in the GPU's memory
 * and has no more than pages pages; the start aligned to it in both. */
static inline unsigned
nv_vm_fragment(uint64_t va, uint64_t address, uint64_t pages)
{
	unsigned n = 0;

	while (n < kNVVMBlockSize && (2ull << n) <= pages && (((va | address) >> 12) & ((2ull << n) - 1)) == 0)
		n++;
	return n;
}

/*
 * Before the pages from an entry on change: the fragment the entry is in
 * the middle of, if any, made of single pages again. Left whole, a page of
 * it that stays would bring the translation of one that went. table: the
 * 512 entries of the page table; to be flushed by the caller.
 */
static inline void
nv_vm_cut(volatile uint64_t *table, unsigned entry)
{
	if (entry == 0 || entry >= 512 || (table[entry - 1] & NV_PTE_VALID) == 0)
		return;
	unsigned n = NV_PTE_FRAG_OF(table[entry - 1]);
	if (n == 0 || n > kNVVMBlockSize)
		return;
	unsigned first = (entry - 1) & ~((1u << n) - 1), end = first + (1u << n);
	if (end <= entry)
		return;		/* it ends right there */
	for (unsigned i = first; i < end; i++)
		table[i] &= ~NV_PTE_FRAG_MASK;
}

/* The offset in VRAM of the table a directory's entry names; ~0 for none,
 * as when it is a page of 2 MB. */
static inline uint64_t
nv_vm_pde_table(const struct amd_nv_gart_layout *l, uint64_t pde)
{
	return (pde & NV_PTE_VALID) == 0 || (pde & NV_PDE_PTE) != 0 ? ~0ull : (pde & 0x0000fffffffff000ull) - l->vram_offset;
}

/* A directory's entry: the table below it, by its offset in VRAM. */
static inline uint64_t
nv_vm_pde(const struct amd_nv_gart_layout *l, uint64_t table)
{
	return ((table + l->vram_offset) & 0x0000fffffffff000ull) | NV_PTE_VALID;
}

/* An address's entry in the table of a level: 3 the top directory, 0 the
 * page table; 512 entries in each. */
static inline unsigned
nv_vm_index(uint64_t va, unsigned level)
{
	return (unsigned)(va >> (12 + 9 * level)) & 511;
}

/* get_invalidate_req: everything the caches hold of one context. */
static inline uint32_t
nv_invalidate_req(unsigned vmid)
{
	uint32_t v = 0;

	v = NV_SET(v, VM_INVALIDATE_ENG0_REQ__PER_VMID_INVALIDATE_REQ, 1u << vmid);
	v = NV_SET(v, VM_INVALIDATE_ENG0_REQ__INVALIDATE_L2_PTES, 1);
	v = NV_SET(v, VM_INVALIDATE_ENG0_REQ__INVALIDATE_L2_PDE0, 1);
	v = NV_SET(v, VM_INVALIDATE_ENG0_REQ__INVALIDATE_L2_PDE1, 1);
	v = NV_SET(v, VM_INVALIDATE_ENG0_REQ__INVALIDATE_L2_PDE2, 1);
	return NV_SET(v, VM_INVALIDATE_ENG0_REQ__INVALIDATE_L1_PTES, 1);
}

/* Asks and waits, 100 ms at most; the caller has flushed the HDP. semaphore:
 * the system's hub is held meanwhile, or it loses the answer when it goes
 * to sleep. False: no answer. */
static inline bool
nv_flush_tlb(const struct amd_nv_io *io, const struct amd_nv_hub *h, unsigned vmid, bool semaphore)
{
	const uint32_t e = kNVGARTEngine * h->eng_distance;
	bool done = false;
	unsigned i;

	for (i = 0; semaphore && i < 100000; i++) {
		if (io->rd(io->ctx, h->VM_INVALIDATE_ENG0_SEM + e) & 1)
			break;
		io->usleep(io->ctx, 1);
	}
	if (semaphore && i == 100000)
		return false;
	io->wr(io->ctx, h->VM_INVALIDATE_ENG0_REQ + e, nv_invalidate_req(vmid));
	for (i = 0; !done && i < 100000; i++) {
		done = (io->rd(io->ctx, h->VM_INVALIDATE_ENG0_ACK + e) & (1u << vmid)) != 0;
		if (!done)
			io->usleep(io->ctx, 1);
	}
	if (semaphore)
		io->wr(io->ctx, h->VM_INVALIDATE_ENG0_SEM + e, 0);
	return done;
}

/* gart_disable: no table is used, and the caches are off. */
static inline void
nv_hub_disable(const struct amd_nv_io *io, const struct amd_nv_hub *h)
{
	uint32_t v;

	for (unsigned i = 0; i < kNVVMContexts; i++)
		io->wr(io->ctx, h->VM_CONTEXT0_CNTL + i * h->ctx_distance, 0);
	v = NV_SET(RD(MC_VM_MX_L1_TLB_CNTL), MC_VM_MX_L1_TLB_CNTL__ENABLE_L1_TLB, 0);
	WR(MC_VM_MX_L1_TLB_CNTL, NV_SET(v, MC_VM_MX_L1_TLB_CNTL__ENABLE_ADVANCED_DRIVER_MODEL, 0));
	WR(VM_L2_CNTL, NV_SET(RD(VM_L2_CNTL), VM_L2_CNTL__ENABLE_L2_CACHE, 0));
	WR(VM_L2_CNTL3, 0);
}
#undef WR
#undef RD

#endif
