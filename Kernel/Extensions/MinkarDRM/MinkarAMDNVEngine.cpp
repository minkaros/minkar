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
 * Navi 23 for its clients (R3): the memory hubs, the interrupt ring and
 * the copy engine turned on and left on, and over them what
 * MinkarAMDUserClient asks of MinkarAMDGPU: copies, buffers cleared before
 * they are given, system memory at GPU addresses, and an address space for
 * each client. Every packet is made here; a client's own commands are not
 * run (the copy engine's can write registers).
 */

#include <IOKit/IOLib.h>
#include <libkern/OSAtomic.h>
#include "MinkarAMDGPU.h"
#include "MinkarAMDNV.h"
#include "MinkarAMDGPUInterface.h"
#include "amd_nv_sdma.h"
#include "amd_nv_gfx.h"
#include "amd_nv_ih.h"
#include "amd_si_vm.h"		/* si_vm_range_ok: the interface's address range */

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: engine: " fmt "\n", ##__VA_ARGS__)

enum {
	kNVPage = 4096,
	kNVSystemWriteback = kNVIHBytes, kNVSystemDummy = kNVSystemWriteback + kNVPage,
	kNVSystemBytes = kNVSystemDummy + kNVPage,
	kNVPieceBytes = 4 << 20,	/* a packet's most */
	kNVPieces = 64,			/* packets between two fences: they fit the ring */
	kNVTimeoutMS = 1000,
	kNVEntries = 512,		/* of a client's table, one page */
};

static uint32_t
readRegister(void *ctx, uint32_t reg)
{
	return MinkarAMDRead((struct MinkarAMDRegs *)ctx, reg);
}

static void
writeRegister(void *ctx, uint32_t reg, uint32_t value)
{
	MinkarAMDWrite((struct MinkarAMDRegs *)ctx, reg, value);
}

static void
pause(void *, unsigned us)
{
	IODelay(us);
}

/* What the CPU wrote to VRAM is there before the GPU reads it. */
static void
flushWrites(struct MinkarNVEngine *e)
{
	OSSynchronizeIO();
	MinkarAMDWrite(e->regs, mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)MinkarAMDRead(e->regs, mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
}

/* A context's tables changed: what the hubs hold of them is dropped. The
 * clients' contexts are the graphics hub's alone. Hubs that do not answer
 * may still reach pages taken back: the engine is halted for good. */
static bool
flushContext(struct MinkarNVEngine *e, unsigned vmid)
{
	IOLockLock(e->flushLock);
	flushWrites(e);
	bool done = nv_flush_tlb(&e->io, &amd_nv_gfxhub, vmid, false);
	if (vmid == 0)
		done = nv_flush_tlb(&e->io, &amd_nv_mmhub, 0, true) && done;
	if (!done) {
		LOG("context %u: the hubs did not drop its entries; the engine is halted", vmid);
		e->on = false;
		nv_sdma_stop(&e->io);
	}
	IOLockUnlock(e->flushLock);
	return done;
}

/* The copy engine after a reset, its ring empty. */
static void
startRing(struct MinkarNVEngine *e, uint64_t vram)
{
	struct amd_nv_sdma_ring r = { vram + kNVRingOffset, kNVRingWords,
	    vram + kNVWritebackOffset, vram + kNVWritebackOffset + 8 };

	for (unsigned i = 0; i < kNVRingWords; i++)
		e->ring[i] = 0;
	for (unsigned i = 0; i < 8; i++)
		e->writeback[i] = 0;
	e->next = 0;
	e->fence = 0;
	flushWrites(e);
	nv_sdma_resume(&e->io, &r);
	if (e->listening)
		nv_sdma_trap_enable(&e->io, 1);
}

/*
 * The GPU's memory hubs, interrupts and copy engine on, and VRAM's and the
 * GART's allocators. Once the graphics block has its firmware
 * (nvLoadGFXFirmware). Called once.
 */
IOReturn
MinkarAMDGPU::nvEngineStart()
{
	if (fNV != NULL)
		return kIOReturnSuccess;
	if (!(readReg(mmNV_RLC_RLCS_BOOTLOAD_STATUS) & NV_RLC_RLCS_BOOTLOAD_STATUS__BOOTLOAD_COMPLETE_MASK))
		return kIOReturnNotReady;
	if (fWindow == NULL || (uint64_t)kNVEngineEnd > fWindow->getLength())
		return kIOReturnNoSpace;

	MinkarNVEngine *e = (MinkarNVEngine *)IOMallocZero(sizeof(*e));
	if (e == NULL)
		return kIOReturnNoMemory;
	e->regs = &fRegs;
	e->io = (struct amd_nv_io){ &fRegs, readRegister, writeRegister, pause };
	IOReturn err = kIOReturnNoMemory;
	uint64_t vram, vramBytes, systemAt;
	IOLock *lock = IOLockAlloc();
	e->flushLock = IOLockAlloc();
	if (fDMALock == NULL)
		fDMALock = IOLockAlloc();
	IODeviceMemory *range = IODeviceMemory::withSubRange(fWindow, kNVTableOffset, kNVEngineEnd - kNVTableOffset);
	e->map = range != NULL ? range->map(kIOMapInhibitCache) : NULL;
	OSSafeReleaseNULL(range);
	e->system = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task, kIODirectionInOut, kNVSystemBytes, kNVPage);
	bool wired = e->system != NULL && e->system->prepare() == kIOReturnSuccess;
	if (lock == NULL || e->flushLock == NULL || fDMALock == NULL || e->map == NULL || !wired)
		goto fail;
	if (!nv_gart_place(&e->io, &amd_nv_gfxhub, kNVGARTBytes, kNVTableOffset, kNVScratchOffset, &e->layout)) {
		err = kIOReturnNoSpace;
		goto fail;
	}
	vram = e->layout.vram_start;
	vramBytes = e->layout.vram_end + 1 - vram;

	/* VRAM for clients: not the framebuffers at its start (setUpVRAM), not the PSP's
	 * region and the engine's own, and not its end, where the firmware
	 * keeps what it runs. */
	setUpVRAM((uint32_t)(vramBytes >> 20));
	if (fVRAMLock == NULL || fVRAMRanges == NULL || fVRAM.size == 0)
		goto fail;
	{
	const struct { uint64_t start, end; } kept[] = {
		{ 128ull << 20, kNVEngineEnd }, { vramBytes - (256ull << 20), vramBytes },
	};
	for (unsigned i = 0; i < sizeof(kept) / sizeof(kept[0]); i++)
		if (minkar_vram_reserve(&fVRAM, kept[i].start, kept[i].end - kept[i].start) != 0) {
			LOG("VRAM 0x%llx-0x%llx cannot be kept", (unsigned long long)kept[i].start,
			    (unsigned long long)kept[i].end);
			err = kIOReturnNoSpace;
			goto fail;
		}
	}
	if (fGARTRanges == NULL)
		fGARTRanges = (struct minkar_vram_range *)IOMallocZero(kGARTRanges * sizeof(*fGARTRanges));
	if (fGARTRanges == NULL)
		goto fail;
	minkar_vram_init(&fGARTPages, kNVGARTBytes, fGARTRanges, kGARTRanges);
	if (minkar_vram_alloc(&fGARTPages, kNVSystemBytes, kNVPage, &systemAt) != 0)
		goto fail;

	{
	uint8_t *base = (uint8_t *)e->map->getVirtualAddress();
	e->table = (volatile uint64_t *)base;
	e->ring = (volatile uint32_t *)(base + kNVRingOffset - kNVTableOffset);
	e->writeback = (volatile uint32_t *)(base + kNVWritebackOffset - kNVTableOffset);
	for (unsigned i = 0; i < (kNVTableBytes + kNVPage) / 8; i++)	/* and the scratch page */
		e->table[i] = 0;
	bzero(e->system->getBytesNoCopy(), kNVSystemBytes);
	for (unsigned i = 0; i < kNVSystemBytes / kNVPage; i++) {
		addr64_t physical = e->system->getPhysicalSegment((IOByteCount)i * kNVPage, NULL, kIOMemoryMapperNone);
		if (physical == 0)
			goto fail;
		e->table[systemAt / kNVPage + i] = nv_gart_pte(physical);
	}
	flushWrites(e);
	nv_hub_enable(&e->io, &amd_nv_gfxhub, &e->layout);
	nv_hub_enable(&e->io, &amd_nv_mmhub, &e->layout);
	if (!flushContext(e, 0)) {
		err = kIOReturnNotResponding;
		goto fail;
	}

	/* The interrupts; without them, fences are looked at. */
	volatile uint32_t *words = (volatile uint32_t *)e->system->getBytesNoCopy();
	MinkarNVInterrupts in = { e->io, words, words + kNVSystemWriteback / 4, lock, 0, 0, 0, 0, 0, 0 };
	e->interrupts = (MinkarNVInterrupts *)IOMallocZero(sizeof(in));
	if (e->interrupts == NULL)
		goto fail;
	*e->interrupts = in;
	if (nvInterruptsOn(e->interrupts)) {
		struct amd_nv_ih_ring ih = { e->layout.start + systemAt, kNVIHBytes,
		    e->layout.start + systemAt + kNVSystemWriteback,
		    e->system->getPhysicalSegment(kNVSystemDummy, NULL, kIOMemoryMapperNone), true };
		nv_ih_start(&e->io, &ih);
		e->listening = true;
	}
	}
	fVRAMStart = vram;
	e->on = true;
	nv_sdma_reset(&e->io);
	startRing(e, vram);
	fNV = e;

	{
	/* A first fill and copy, before anyone is given the engine. */
	uint64_t at = 0, ns = 0;
	err = createBuffer(2 * kNVPage, &at);
	if (err == kIOReturnSuccess) {
		volatile uint32_t *p = (volatile uint32_t *)vramPointer(at, 2 * kNVPage);
		unsigned wrong = p == NULL ? 1 : 0;
		for (unsigned i = 0; p != NULL && i < 2 * kNVPage / 4; i++)
			wrong += p[i] != 0;
		for (unsigned i = 0; p != NULL && i < kNVPage / 4; i++)
			p[i] = i * 2654435761u;
		flushWrites(e);
		err = copy(vram + at + kNVPage, vram + at, kNVPage, &ns);
		for (unsigned i = 0; p != NULL && err == kIOReturnSuccess && i < kNVPage / 4; i++)
			wrong += p[kNVPage / 4 + i] != i * 2654435761u;
		if (err == kIOReturnSuccess && wrong != 0)
			err = kIOReturnIOError;
		destroyBuffer(at, 2 * kNVPage);
	}
	LOG("%s: VRAM %llu MB (%llu free), GART %u MB at 0x%llx, interrupts %s, a copy in %llu us (0x%x)",
	    err == kIOReturnSuccess ? "on" : "FAILED", (unsigned long long)vramBytes >> 20,
	    (unsigned long long)fVRAM.freeBytes >> 20, kNVGARTBytes >> 20, (unsigned long long)e->layout.start,
	    e->listening ? "on" : "off", (unsigned long long)ns / 1000, err);
	}
	setProperty("MinkarNVEngine", err == kIOReturnSuccess);
	if (err != kIOReturnSuccess) {
		nvEngineStop();
		return err;
	}
	/* For the checks by hand alone (kMinkarAMDGPUCheckClient). */
	setProperty("MinkarVRAMMegabytes", (unsigned long long)vramBytes >> 20, 32);
	setProperty("MinkarGARTMegabytes", kNVGARTBytes >> 20, 32);
	setProperty("IOUserClientClass", "MinkarAMDUserClient");
	return kIOReturnSuccess;
fail:
	LOG("not started (0x%x)", err);
	if (wired)
		e->system->complete();
	OSSafeReleaseNULL(e->system);
	OSSafeReleaseNULL(e->map);
	if (e->interrupts != NULL)
		IOFree(e->interrupts, sizeof(*e->interrupts));
	if (lock != NULL)
		IOLockFree(lock);
	if (e->flushLock != NULL)
		IOLockFree(e->flushLock);
	IOFree(e, sizeof(*e));
	return err;
}

/* The engine halted and its interrupts off; the memory they were given is
 * freed after them. The hubs stay: nothing is asked of them. */
void
MinkarAMDGPU::nvEngineStop()
{
	MinkarNVEngine *e = fNV;

	if (e == NULL)
		return;
	if (e->gfxOn) {
		e->gfxOn = false;
		(void)nv_gfx_enable(&e->io, 0);
	}
	nv_sdma_stop(&e->io);
	if (e->listening) {
		nv_ih_stop(&e->io);
		IOSleep(1);
		nvInterruptsOff();
	}
	for (unsigned i = 0; i < kNVTableBytes / 8; i++)
		e->table[i] = 0;
	(void)flushContext(e, 0);
	fNV = NULL;
	e->system->complete();
	OSSafeReleaseNULL(e->system);
	OSSafeReleaseNULL(e->map);
	IOLockFree(e->interrupts->lock);
	IOFree(e->interrupts, sizeof(*e->interrupts));
	IOLockFree(e->flushLock);
	IOFree(e, sizeof(*e));
}

/* n words on the ring, and the engine told. */
static void
submit(struct MinkarNVEngine *e, const uint32_t *w, unsigned n)
{
	for (unsigned i = 0; i < n; i++)
		e->ring[(e->next + i) & (kNVRingWords - 1)] = w[i];
	e->next += n;
	e->writeback[2] = (uint32_t)(e->next << 2);
	e->writeback[3] = (uint32_t)(e->next >> 30);
	flushWrites(e);
	MinkarAMDWrite(e->regs, mmNV_SDMA0_GFX_RB_WPTR, (uint32_t)(e->next << 2));
	MinkarAMDWrite(e->regs, mmNV_SDMA0_GFX_RB_WPTR_HI, (uint32_t)(e->next >> 30));
}

/* The engine from a hang: stopped, reset, and a fence through it. When it
 * does not come back it is halted for good, so that nobody waits for it.
 * Called with fDMALock held. */
void
MinkarAMDGPU::nvRecover()
{
	MinkarNVEngine *e = fNV;
	uint32_t w[4];

	e->resets++;
	setProperty("MinkarNVResets", e->resets, 32);
	nv_rlc_safe_mode(&e->io, 1);
	unsigned us = nv_sdma_freeze(&e->io);
	nv_sdma_reset(&e->io);
	nv_sdma_unfreeze(&e->io);
	startRing(e, fVRAMStart);
	nv_rlc_safe_mode(&e->io, 0);
	submit(e, w, nv_sdma_fence(w, fVRAMStart + kNVWritebackOffset + 16, ++e->fence));
	for (unsigned ms = 0; ms < 100; ms++) {
		writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
		if (e->writeback[4] == e->fence) {
			LOG("reset %u: frozen in %d us, back in %u ms", e->resets, (int)us, ms);
			return;
		}
		IOSleep(1);
	}
	LOG("reset %u: frozen in %d us, not back: status 0x%x 0x%x, pointer 0x%x; halted", e->resets, (int)us,
	    readReg(mmNV_SDMA0_STATUS_REG), readReg(mmNV_SDMA0_STATUS1_REG), readReg(mmNV_SDMA0_GFX_RB_RPTR));
	e->on = false;
	setProperty("MinkarNVEngine", false);
	nv_sdma_stop(&e->io);
}

/* The packets in w (n words, room for six more), then a fence, waited for
 * asleep. An engine that does not get there is reset, so that nothing it
 * was told is done later. Called with fDMALock held. */
IOReturn
MinkarAMDGPU::nvRun(uint32_t *w, unsigned n)
{
	MinkarNVEngine *e = fNV;
	MinkarNVInterrupts *in = e->interrupts;
	uint64_t now, end;

	if (!e->on)
		return kIOReturnNotResponding;
	e->fence++;
	n += nv_sdma_fence(w + n, fVRAMStart + kNVWritebackOffset + 16, e->fence);
	if (e->listening)
		n += nv_sdma_trap(w + n);
	submit(e, w, n);
	clock_interval_to_deadline(kNVTimeoutMS, kMillisecondScale, &end);
	do {
		writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
		if (e->writeback[4] == e->fence)
			return kIOReturnSuccess;
		if (e->listening) {
			/* Until its trap, a millisecond at most: the fence is what counts. */
			AbsoluteTime soon;
			clock_interval_to_deadline(1, kMillisecondScale, &soon);
			IOLockLock(in->lock);
			writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
			if (e->writeback[4] != e->fence)
				(void)IOLockSleepDeadline(in->lock, &in->traps, soon, THREAD_UNINT);
			IOLockUnlock(in->lock);
		} else
			IODelay(5);
		now = mach_absolute_time();
	} while (now < end);
	LOG("fence %u not reached (%u): status 0x%x, pointers 0x%x/0x%x, faults 0x%x; reset", e->fence,
	    e->writeback[4], readReg(mmNV_SDMA0_STATUS_REG), readReg(mmNV_SDMA0_GFX_RB_RPTR),
	    readReg(mmNV_SDMA0_GFX_RB_WPTR), readReg(amd_nv_gfxhub.VM_L2_PROTECTION_FAULT_STATUS));
	nvRecover();
	return kIOReturnTimeout;
}

/* bytes from src to dst, or of zeros when src is ~0. */
IOReturn
MinkarAMDGPU::nvCopy(uint64_t dst, uint64_t src, uint64_t bytes, uint64_t *ns)
{
	const bool fill = src == ~0ull;
	const uint32_t most = 7 * kNVPieces + 8;
	uint64_t t0, t1;
	IOReturn err = kIOReturnSuccess;

	if (bytes == 0 || (fill && ((dst | bytes) & 3) != 0))
		return kIOReturnBadArgument;
	uint32_t *w = (uint32_t *)IOMallocZero(most * sizeof(*w));
	if (w == NULL)
		return kIOReturnNoMemory;
	IOLockLock(fDMALock);
	absolutetime_to_nanoseconds(mach_absolute_time(), &t0);
	for (uint64_t done = 0; err == kIOReturnSuccess && done < bytes; ) {
		unsigned n = 0;
		for (unsigned p = 0; p < kNVPieces && done < bytes; p++) {
			uint32_t piece = bytes - done > kNVPieceBytes ? kNVPieceBytes : (uint32_t)(bytes - done);
			n += fill ? nv_sdma_fill(w + n, dst + done, 0, piece) :
			    nv_sdma_copy(w + n, dst + done, src + done, piece);
			done += piece;
		}
		err = nvRun(w, n);
	}
	absolutetime_to_nanoseconds(mach_absolute_time(), &t1);
	IOLockUnlock(fDMALock);
	IOFree(w, most * sizeof(*w));
	if (ns != NULL)
		*ns = t1 - t0;
	return err;
}

/* ---- System memory at GPU addresses ---- */

/* Prepared memory's pages in the GART from page first. Called with fVRAMLock held. */
bool
MinkarAMDGPU::nvGARTMap(uint32_t first, IOMemoryDescriptor *m, uint64_t *gpuAddress)
{
	MinkarNVEngine *e = fNV;
	uint32_t pages = (uint32_t)((m->getLength() + kNVPage - 1) / kNVPage);

	if (first >= kNVTableBytes / 8 || pages > kNVTableBytes / 8 - first)
		return false;
	for (uint32_t i = 0; i < pages; i++) {
		addr64_t physical = m->getPhysicalSegment((IOByteCount)i * kNVPage, NULL, kIOMemoryMapperNone);
		if (physical == 0 || (physical & (kNVPage - 1)) != 0) {
			nvGARTUnmap(first, i);
			return false;
		}
		e->table[first + i] = nv_vm_pte_system(physical, NV_PTE_WRITEABLE);
	}
	if (!flushContext(e, 0)) {
		nvGARTUnmap(first, pages);
		return false;
	}
	*gpuAddress = e->layout.start + (uint64_t)first * kNVPage;
	return true;
}

void
MinkarAMDGPU::nvGARTUnmap(uint32_t first, uint32_t count)
{
	for (uint32_t i = 0; i < count && first + i < kNVTableBytes / 8; i++)
		fNV->table[first + i] = 0;
	(void)flushContext(fNV, 0);
}

uint64_t
MinkarAMDGPU::nvGARTStart()
{
	return fNV->layout.start;
}

/* ---- Clients' address spaces ---- */

static const uint64_t kLargePage = (uint64_t)kNVPage << kNVVMBlockSize;		/* 2 MB */

/* An empty table in VRAM: its offset, or 0 (never a table's). */
uint64_t
MinkarAMDGPU::nvNewTable()
{
	uint64_t at = 0;

	IOLockLock(fVRAMLock);
	bool have = minkar_vram_alloc(&fVRAM, kNVPage, kNVPage, &at) == 0;
	IOLockUnlock(fVRAMLock);
	volatile uint64_t *p = have ? vramPointer(at, kNVPage) : NULL;
	if (p == NULL) {
		if (have)
			destroyBuffer(at, kNVPage);
		return 0;
	}
	for (unsigned i = 0; i < kNVEntries; i++)
		p[i] = 0;
	return at;
}

IOReturn
MinkarAMDGPU::nvCreateVM(unsigned *vmid)
{
	MinkarNVEngine *e = fNV;
	IOReturn err = kIOReturnNoResources;

	IOLockLock(fDMALock);
	for (unsigned id = 1; id < 16; id++) {
		if (e->directory[id] != 0)
			continue;
		uint64_t top = nvNewTable();
		err = kIOReturnNoMemory;
		if (top == 0)
			break;
		nv_vm_set_base(&e->io, &amd_nv_gfxhub, &e->layout, id, top);
		if (!flushContext(e, id)) {
			destroyBuffer(top, kNVPage);
			err = kIOReturnNotResponding;
			break;
		}
		e->directory[id] = top;
		*vmid = id;
		err = kIOReturnSuccess;
		break;
	}
	IOLockUnlock(fDMALock);
	return err;
}

/* A table's page, and those of the tables below it. */
void
MinkarAMDGPU::nvFreeTables(uint64_t table, unsigned level)
{
	volatile uint64_t *p = vramPointer(table, kNVPage);

	for (unsigned i = 0; level > 0 && p != NULL && i < kNVEntries; i++) {
		uint64_t below = nv_vm_pde_table(&fNV->layout, p[i]);
		if (below != ~0ull)
			nvFreeTables(below, level - 1);
	}
	destroyBuffer(table, kNVPage);
}

void
MinkarAMDGPU::nvDestroyVM(unsigned vmid)
{
	MinkarNVEngine *e = fNV;

	if (vmid == 0 || vmid >= 16)
		return;
	IOLockLock(fDMALock);
	uint64_t top = e->directory[vmid];
	if (top != 0) {
		/* Off its tables before they go: an address of 0 is not valid. */
		writeReg(amd_nv_gfxhub.VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32 + vmid * amd_nv_gfxhub.ctx_addr_distance, 0);
		writeReg(amd_nv_gfxhub.VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_HI32 + vmid * amd_nv_gfxhub.ctx_addr_distance, 0);
		if (flushContext(e, vmid)) {
			nvFreeTables(top, 3);
			e->directory[vmid] = 0;
		}	/* else its tables and its number are never used again */
	}
	IOLockUnlock(fDMALock);
}

/* An address's entry in the directory of level 1, its tables made when
 * make says so; NULL when there is none. */
volatile uint64_t *
MinkarAMDGPU::nvDirectoryEntry(unsigned vmid, uint64_t va, bool make)
{
	uint64_t table = fNV->directory[vmid];

	if (table == 0)
		return NULL;
	for (unsigned level = 3; level > 1; level--) {
		volatile uint64_t *p = vramPointer(table, kNVPage);
		unsigned i = nv_vm_index(va, level);
		uint64_t below = p != NULL ? nv_vm_pde_table(&fNV->layout, p[i]) : ~0ull;
		if (p == NULL || (below == ~0ull && !make))
			return NULL;
		if (below == ~0ull) {
			below = nvNewTable();
			if (below == 0)
				return NULL;
			p[i] = nv_vm_pde(&fNV->layout, below);
		}
		table = below;
	}
	volatile uint64_t *p = vramPointer(table, kNVPage);
	return p != NULL ? p + nv_vm_index(va, 1) : NULL;
}

/* An address's entry in the page table, its tables made when make says
 * so; NULL when there is none. A page of 2 MB it is in is made of single
 * pages first; without memory for that the whole of it goes, never a page
 * that should have gone stays. */
volatile uint64_t *
MinkarAMDGPU::nvEntry(unsigned vmid, uint64_t va, bool make)
{
	volatile uint64_t *d = nvDirectoryEntry(vmid, va, make);

	if (d == NULL)
		return NULL;
	uint64_t whole = *d;
	bool large = (whole & NV_PTE_VALID) != 0 && (whole & NV_PDE_PTE) != 0;
	uint64_t table = nv_vm_pde_table(&fNV->layout, whole);
	if (table == ~0ull && !large && !make)
		return NULL;
	if (table == ~0ull) {
		table = nvNewTable();
		volatile uint64_t *n = table != 0 ? vramPointer(table, kNVPage) : NULL;
		if (n == NULL) {
			if (large)
				*d = 0;
			return NULL;
		}
		for (unsigned i = 0; large && i < kNVEntries; i++)
			n[i] = (whole & ~NV_PDE_PTE) + i * kNVPage;
		OSSynchronizeIO();	/* there before the directory names it */
		*d = nv_vm_pde(&fNV->layout, table);
	}
	volatile uint64_t *p = vramPointer(table, kNVPage);
	return p != NULL ? p + nv_vm_index(va, 0) : NULL;
}

/* The fragments that go past either end of a range about to change. */
void
MinkarAMDGPU::nvCut(unsigned vmid, uint64_t va, uint64_t bytes)
{
	const uint64_t ends[2] = { va, va + bytes };

	for (unsigned i = 0; i < 2; i++) {
		unsigned entry = nv_vm_index(ends[i], 0);
		volatile uint64_t *at = entry != 0 ? nvEntry(vmid, ends[i], false) : NULL;
		if (at != NULL)
			nv_vm_cut(at - entry, entry);
	}
}

/* memory's pages from offset, or VRAM's; access: kMinkarAMDGPUMap*. */
IOReturn
MinkarAMDGPU::nvMap(unsigned vmid, uint64_t va, uint64_t bytes, uint64_t offset, IOMemoryDescriptor *memory,
    uint32_t access)
{
	const uint64_t may = ((access & kMinkarAMDGPUMapWriteable) != 0 ? NV_PTE_WRITEABLE : 0) |
	    ((access & kMinkarAMDGPUMapExecutable) != 0 ? NV_PTE_EXECUTABLE : 0);
	IOReturn err = kIOReturnSuccess;

	if (vmid == 0 || vmid >= 16 || !si_vm_range_ok(va, bytes))
		return kIOReturnBadArgument;
	IOLockLock(fDMALock);
	nvCut(vmid, va, bytes);
	uint64_t whole = 0;	/* where the fragment ends */
	unsigned fragment = 0;
	for (uint64_t done = 0; err == kIOReturnSuccess && done < bytes; done += kNVPage) {
		uint64_t pte = 0;
		if (memory != NULL) {
			addr64_t physical = memory->getPhysicalSegment((IOByteCount)(offset + done), NULL,
			    kIOMemoryMapperNone);
			if (physical == 0 || (physical & (kNVPage - 1)) != 0)
				err = kIOReturnVMError;
			else
				pte = nv_vm_pte_system(physical, may);
		} else
			pte = nv_vm_pte_vram(&fNV->layout, offset + done, may);
		/* The card's memory in fragments, the largest the addresses
		 * allow, and a whole one of 2 MB as one page. */
		if (memory == NULL) {
			if (done >= whole) {
				fragment = nv_vm_fragment(va + done, offset + done + fNV->layout.vram_offset,
				    (bytes - done) / kNVPage);
				whole = done + (kNVPage << fragment);
			}
			pte |= NV_PTE_FRAG(fragment);
		}
		if (err == kIOReturnSuccess && memory == NULL && fragment == kNVVMBlockSize &&
		    whole == done + kLargePage) {
			volatile uint64_t *d = nvDirectoryEntry(vmid, va + done, true);
			if (d == NULL) {
				err = kIOReturnNoMemory;
				break;
			}
			uint64_t table = nv_vm_pde_table(&fNV->layout, *d);
			*d = pte | NV_PDE_PTE;
			/* The table that was there, once nothing remembers it. */
			if (table != ~0ull && flushContext(fNV, vmid))
				destroyBuffer(table, kNVPage);
			done += kLargePage - kNVPage;
			continue;
		}
		volatile uint64_t *entry = err == kIOReturnSuccess ? nvEntry(vmid, va + done, true) : NULL;
		if (entry != NULL)
			*entry = pte;
		else if (err == kIOReturnSuccess)
			err = kIOReturnNoMemory;
	}
	if (!flushContext(fNV, vmid) && err == kIOReturnSuccess)
		err = kIOReturnNotResponding;
	IOLockUnlock(fDMALock);
	if (err != kIOReturnSuccess)
		nvUnmap(vmid, va, bytes);	/* what was mapped of it */
	return err;
}

void
MinkarAMDGPU::nvUnmap(unsigned vmid, uint64_t va, uint64_t bytes)
{
	if (vmid == 0 || vmid >= 16 || !si_vm_range_ok(va, bytes))
		return;
	IOLockLock(fDMALock);
	nvCut(vmid, va, bytes);
	for (uint64_t done = 0; done < bytes; done += kNVPage) {
		volatile uint64_t *d = ((va + done) & (kLargePage - 1)) == 0 && bytes - done >= kLargePage ?
		    nvDirectoryEntry(vmid, va + done, false) : NULL;
		if (d != NULL && (*d & NV_PDE_PTE) != 0) {
			*d = 0;
			done += kLargePage - kNVPage;
			continue;
		}
		volatile uint64_t *entry = nvEntry(vmid, va + done, false);
		if (entry != NULL)
			*entry = 0;
	}
	(void)flushContext(fNV, vmid);
	IOLockUnlock(fDMALock);
}
