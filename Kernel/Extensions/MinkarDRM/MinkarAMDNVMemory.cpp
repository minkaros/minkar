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
 * Navi 23's memory hubs (R3): the setup amd_nv_gart.h has, tried on the
 * card and undone. A step by hand ("MinkarPSPStep" 6 and 7,
 * administrators), until the SDMA engine can use what it maps.
 */

#include <IOKit/IOLib.h>
#include <libkern/OSAtomic.h>
#include "MinkarAMDGPU.h"
#include "amd_nv_gart.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: memory: " fmt "\n", ##__VA_ARGS__)

enum {
	/* VRAM in the CPU's window, past the PSP's region. */
	kNVTableOffset = 176 << 20,
	kNVGARTBytes = 512 << 20,
	kNVTableBytes = kNVGARTBytes / 4096 * 8,
	kNVScratchOffset = kNVTableOffset + kNVTableBytes,
	kNVSavedRegisters = 512,	/* the two hubs write some 350 */
};

/* What a register held before it was first written, to put it back. */
struct Recorder {
	struct MinkarAMDRegs *regs;
	unsigned count;
	bool full;
	struct { uint32_t reg, value; } saved[kNVSavedRegisters];
};

static uint32_t
readDirect(void *ctx, uint32_t reg)
{
	return MinkarAMDRead(((Recorder *)ctx)->regs, reg);
}

static void
writeDirect(void *ctx, uint32_t reg, uint32_t value)
{
	MinkarAMDWrite(((Recorder *)ctx)->regs, reg, value);
}

static void
writeSaving(void *ctx, uint32_t reg, uint32_t value)
{
	Recorder *r = (Recorder *)ctx;
	unsigned i;

	for (i = 0; i < r->count && r->saved[i].reg != reg; i++)
		;
	if (i == r->count) {
		if (i == kNVSavedRegisters) {
			r->full = true;	/* not written: it could not be put back */
			return;
		}
		r->saved[i].reg = reg;
		r->saved[i].value = MinkarAMDRead(r->regs, reg);
		r->count++;
	}
	MinkarAMDWrite(r->regs, reg, value);
}

static void
pause(void *, unsigned us)
{
	IODelay(us);
}

/*
 * Turns on the graphics hub, or both, with a table of invalid entries,
 * asks each to drop what it holds, reads whether it met a fault, and puts
 * every register back as it was, the last written first. Results in
 * MinkarNVHubTest.
 */
IOReturn
MinkarAMDGPU::nvHubTest(bool both)
{
	const struct amd_nv_hub *hubs[2] = { &amd_nv_gfxhub, &amd_nv_mmhub };
	static const char *const names[2] = { "gfxhub", "mmhub" };
	struct amd_nv_gart_layout layout;
	bool good = true;

	if (fWindow == NULL || kNVScratchOffset + 4096ULL > fWindow->getLength())
		return kIOReturnNoSpace;
	Recorder *r = (Recorder *)IOMallocZero(sizeof(*r));
	if (r == NULL)
		return kIOReturnNoMemory;
	r->regs = &fRegs;
	const struct amd_nv_io saving = { r, readDirect, writeSaving, pause };
	const struct amd_nv_io direct = { r, readDirect, writeDirect, pause };

	if (!nv_gart_place(&direct, hubs[0], kNVGARTBytes, kNVTableOffset, kNVScratchOffset, &layout)) {
		LOG("no room for the GART: VRAM at 0x%llx-0x%llx", (unsigned long long)layout.vram_start,
		    (unsigned long long)layout.vram_end);
		IOFree(r, sizeof(*r));
		return kIOReturnNoSpace;
	}
	LOG("VRAM at 0x%llx-0x%llx, offset 0x%llx; GART at 0x%llx-0x%llx",
	    (unsigned long long)layout.vram_start, (unsigned long long)layout.vram_end,
	    (unsigned long long)layout.vram_offset, (unsigned long long)layout.start,
	    (unsigned long long)layout.end);
	IODeviceMemory *range = IODeviceMemory::withSubRange(fWindow, kNVTableOffset, kNVTableBytes + 4096);
	IOMemoryMap *map = range != NULL ? range->map(kIOMapWriteCombineCache) : NULL;
	OSSafeReleaseNULL(range);
	if (map == NULL) {
		IOFree(r, sizeof(*r));
		return kIOReturnNoMemory;
	}
	volatile uint64_t *table = (volatile uint64_t *)(uintptr_t)map->getVirtualAddress();
	for (unsigned i = 0; i < (kNVTableBytes + 4096) / 8; i++)
		table[i] = 0;
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);

	OSDictionary *results = OSDictionary::withCapacity(4);
	for (unsigned h = 0; h < (both ? 2u : 1u); h++) {
		nv_hub_enable(&saving, hubs[h], &layout);
		bool answered = !r->full && nv_flush_tlb(&direct, hubs[h], 0, h == 1);
		uint32_t fault = readReg(hubs[h]->VM_L2_PROTECTION_FAULT_STATUS);
		uint32_t context = readReg(hubs[h]->VM_CONTEXT0_CNTL);
		LOG("%s: %s, context 0 0x%x, faults 0x%x, %u registers written%s", names[h],
		    answered ? "answers" : "does not answer", context, fault, r->count,
		    r->full ? " (more than can be put back)" : "");
		good = good && answered && (context & 1) != 0 && fault == 0;
		if (results != NULL)
			results->setObject(names[h], answered ? kOSBooleanTrue : kOSBooleanFalse);
	}
	for (unsigned i = r->count; i-- > 0;)
		writeReg(r->saved[i].reg, r->saved[i].value);
	unsigned kept = 0;
	for (unsigned i = 0; i < r->count; i++)
		if (readReg(r->saved[i].reg) != r->saved[i].value)
			kept++;
	LOG("put back: %u registers, %u read otherwise; %s", r->count, kept, good ? "passed" : "FAILED");
	if (results != NULL) {
		results->setObject("Passed", good ? kOSBooleanTrue : kOSBooleanFalse);
		setProperty("MinkarNVHubTest", results);
		results->release();
	}
	map->release();
	IOFree(r, sizeof(*r));
	return good ? kIOReturnSuccess : kIOReturnIOError;
}
