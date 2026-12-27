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
 * administrators); then its copy engine, with the firmware of the whole
 * graphics block (8), copying through what they map (9), and its
 * interrupts with it (10).
 */

#include <IOKit/IOLib.h>
#include <libkern/OSAtomic.h>
#include "MinkarAMDGPU.h"
#include "MinkarAMDFirmware.h"
#include "amd_nv_gart.h"
#include "amd_nv_sdma.h"
#include "amd_nv_ih.h"
#include "amd_nv_fw.h"
#include "amd_psp.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: memory: " fmt "\n", ##__VA_ARGS__)

enum {
	/* VRAM in the CPU's window, past the PSP's region. */
	kNVTableOffset = 176 << 20,
	kNVGARTBytes = 512 << 20,
	kNVTableBytes = kNVGARTBytes / 4096 * 8,
	kNVScratchOffset = kNVTableOffset + kNVTableBytes,
	/* The copy engine's ring, what it writes for the CPU, and the check's
	 * two buffers, past the table. */
	kNVRingOffset = 180 << 20, kNVRingWords = 1024,
	kNVWritebackOffset = kNVRingOffset + 4096,
	kNVFromOffset = 184 << 20, kNVToOffset = 188 << 20,
	kNVCopyBytes = 1 << 20,
	/* System memory in the table: the copies' buffer, the interrupt ring,
	 * its write pointer's page and the bus's dummy page. */
	kNVIHOffset = kNVCopyBytes, kNVIHBytes = 64 << 10,
	kNVIHWritebackOffset = kNVIHOffset + kNVIHBytes,
	kNVIHDummyOffset = kNVIHWritebackOffset + 4096,
	kNVSystemBytes = kNVIHDummyOffset + 4096,
	/* Step 11's two clients: each its four tables and its pages. */
	kNVClientOffset = 190 << 20, kNVClientBytes = 64 << 10,
	kNVTraps = 5000,	/* the interrupt ring goes round twice */
	kPSPCommandLoadIPFW = 0x6, kPSPCommandAutoloadRLC = 0x21,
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

/*
 * Step 8: AMD's firmware for the graphics block and the copy engine, which
 * the security processor takes together and the RLC then loads (amdgpu's
 * psp_load_non_psp_fw and psp_rlc_autoload_start); and what says that it
 * has (gfx_v10_0_wait_for_rlc_autoload_complete).
 */
IOReturn
MinkarAMDGPU::nvLoadGFXFirmware()
{
	uint32_t reply[5];

	if (!pspSOSAlive() || fPSPMap == NULL)
		return kIOReturnNotReady;
	if (readReg(mmNV_RLC_RLCS_BOOTLOAD_STATUS) & NV_RLC_RLCS_BOOTLOAD_STATUS__BOOTLOAD_COMPLETE_MASK) {
		LOG("the graphics block has its firmware already");
		return kIOReturnSuccess;
	}
	for (unsigned i = 0; i < NV_FILES; i++) {
		char name[48];
		uint8_t *file = NULL;
		size_t bytes = 0;
		struct amd_nv_fw_part parts[NV_FW_MAX_PARTS];

		snprintf(name, sizeof(name), "dimgrey_cavefish_%s.bin", amd_nv_fw_names[i]);
		if (!MinkarAMDReadFirmware(name, &file, &bytes)) {
			LOG("%s cannot be read", name);
			return kIOReturnNotReady;
		}
		unsigned count = nv_fw_parts((enum amd_nv_fw_file)i, file, bytes, parts);
		IOReturn err = count != 0 ? kIOReturnSuccess : kIOReturnUnsupported;
		for (unsigned p = 0; p < count && err == kIOReturnSuccess; p++) {
			uint32_t size = parts[p].bytes, room = (size + 4095) & ~4095U;
			if (room > AMD_PSP_IP_FW_BYTES) {
				err = kIOReturnNoSpace;
				break;
			}
			volatile uint32_t *to = pspWords(AMD_PSP_IP_FW_OFFSET);
			for (uint32_t w = 0; w < room / 4; w++)
				to[w] = 4 * w < size ? nv_fw_word(file, parts[p].offset + 4 * w) : 0;
			uint64_t at = gpuAddress(fPSPOffset + AMD_PSP_IP_FW_OFFSET);
			uint32_t args[4] = { (uint32_t)at, (uint32_t)(at >> 32), size, parts[p].type };
			int64_t status = pspCommand(kPSPCommandLoadIPFW, args, 4, reply);
			LOG("%s: type %u, %u bytes: status 0x%llx", name, parts[p].type, size, (long long)status);
			if (status != 0)
				err = kIOReturnIOError;
		}
		MinkarAMDFreeFirmware(file, bytes);
		if (err != kIOReturnSuccess) {
			LOG("%s: not loaded (0x%x)", name, err);
			return err;
		}
	}
	int64_t status = pspCommand(kPSPCommandAutoloadRLC, NULL, 0, reply);
	LOG("the RLC told to load them: status 0x%llx", (long long)status);
	uint32_t cp = 0, boot = 0;
	unsigned ms;
	for (ms = 0; ms < 2000; ms++) {
		cp = readReg(mmNV_CP_STAT);
		boot = readReg(mmNV_RLC_RLCS_BOOTLOAD_STATUS);
		if (cp == 0 && (boot & NV_RLC_RLCS_BOOTLOAD_STATUS__BOOTLOAD_COMPLETE_MASK) != 0)
			break;
		IOSleep(1);
	}
	bool done = ms < 2000;
	LOG("the graphics block %s its firmware after %u ms (CP_STAT 0x%x, boot status 0x%x)",
	    done ? "has" : "does not have", ms, cp, boot);
	setProperty("MinkarNVGFXFirmware", done);
	return done ? kIOReturnSuccess : kIOReturnTimeout;
}

/* The copy engine's ring, as the check below uses it. */
struct CopyRing {
	const struct amd_nv_io *io;
	volatile uint32_t *words, *writeback;	/* writeback: rptr +0, wptr +8, fence +16 */
	uint64_t writebackAt;
	uint32_t next, fence;
};

/* The packets in w (n words, room for four more) and a fence, waited for up
 * to a second. */
static bool
ringRun(CopyRing *r, MinkarAMDGPU *gpu, uint32_t *w, unsigned n, uint64_t *ns)
{
	uint64_t t0, t1;

	n += nv_sdma_fence(w + n, r->writebackAt + 16, ++r->fence);
	for (unsigned i = 0; i < n; i++)
		r->words[(r->next + i) & (kNVRingWords - 1)] = w[i];
	r->next += n;
	r->writeback[2] = r->next << 2;
	r->writeback[3] = 0;
	OSSynchronizeIO();
	gpu->writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)gpu->readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	absolutetime_to_nanoseconds(mach_absolute_time(), &t0);
	r->io->wr(r->io->ctx, mmNV_SDMA0_GFX_RB_WPTR, r->next << 2);
	r->io->wr(r->io->ctx, mmNV_SDMA0_GFX_RB_WPTR_HI, 0);
	for (unsigned us = 0; us < 1000000; us++) {
		gpu->writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
		if (r->writeback[4] == r->fence) {
			absolutetime_to_nanoseconds(mach_absolute_time(), &t1);
			*ns = t1 - t0;
			return true;
		}
		IODelay(1);
	}
	return false;
}

static bool
ringCopy(CopyRing *r, MinkarAMDGPU *gpu, uint64_t to, uint64_t from, uint32_t bytes, uint64_t *ns)
{
	uint32_t w[11];

	return ringRun(r, gpu, w, nv_sdma_copy(w, to, from, bytes), ns);
}

/*
 * Step 11: two clients' address spaces (contexts 1 and 2), the same
 * addresses in each over different pages of VRAM. Each copies its own page
 * through a buffer run in its space; then the second one tries to read a
 * page that only the first has, to read the first's VRAM by its own
 * address, and to write there. Each try has to end with a fault of context
 * 2 and with nothing of the first's read or changed, and both still work
 * afterwards. What faults write goes to one scratch page for everybody, and
 * what faults read comes from it: the first client reads an address it does
 * not have, to count the words of the second's stray write that it gets
 * ("stray" in the log; reported, not a failure of this step).
 */
enum { kPageSource = 4, kPageTarget, kPageCommands, kPagePrivate, kNVClientPages };
static const uint64_t kNVClientAddress = 0x123456600000ull;	/* every level's index differs */

static uint32_t
clientWord(unsigned client, unsigned page, unsigned i)
{
	return (i * 2654435761u) ^ (client * 0x11111111u) ^ (page * 0x01010101u);
}

bool
MinkarAMDGPU::nvIsolationTest(CopyRing *r, const struct amd_nv_gart_layout *layout, volatile uint8_t *vram)
{
	const struct amd_nv_hub *hub = &amd_nv_gfxhub;
	volatile uint32_t *page[2][kNVClientPages];
	const unsigned words = 1024;
	bool good = true;

	for (unsigned c = 0; c < 2; c++) {
		uint64_t at = kNVClientOffset + c * kNVClientBytes;
		for (unsigned p = 0; p < kNVClientPages; p++) {
			page[c][p] = (volatile uint32_t *)(vram + at + p * 4096);
			for (unsigned i = 0; i < words; i++)
				page[c][p][i] = p < kPageSource || p == kPageCommands ? 0 : clientWord(c + 1, p, i);
		}
		for (unsigned level = 3; level > 0; level--)
			((volatile uint64_t *)page[c][3 - level])[nv_vm_index(kNVClientAddress, level)] =
			    nv_vm_pde(layout, at + (4 - level) * 4096);
		/* The private page: the first client's alone. */
		for (unsigned p = kPageSource; p < kNVClientPages - c; p++)
			((volatile uint64_t *)page[c][3])[nv_vm_index(kNVClientAddress, 0) + p] =
			    nv_vm_pte_vram(layout, at + p * 4096, p == kPageCommands);
	}
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	for (unsigned c = 0; c < 2; c++) {
		nv_vm_set_base(r->io, hub, layout, c + 1, kNVClientOffset + c * kNVClientBytes);
		good = nv_flush_tlb(r->io, hub, c + 1, false) && good;
	}

	const uint64_t source = kNVClientAddress + kPageSource * 4096, target = kNVClientAddress + kPageTarget * 4096;
	const uint64_t hidden = kNVClientAddress + kPagePrivate * 4096;
	const uint64_t nothing = kNVClientAddress + kNVClientPages * 4096;	/* nobody's */
	const uint64_t theirs = gpuAddress(kNVClientOffset + kPagePrivate * 4096);
	const struct { const char *what; unsigned client; uint64_t to, from; bool allowed; } tries[] = {
		{ "client 1 copies its page", 1, target, source, true },
		{ "client 2 copies its page, the same addresses", 2, target, source, true },
		{ "client 2 reads a page of client 1's space", 2, target, hidden, false },
		{ "client 2 reads client 1's VRAM", 2, target, theirs, false },
		{ "client 2 writes client 1's VRAM", 2, theirs, source, false },
		{ "client 1 reads where it has nothing", 1, target, nothing, false },
		{ "client 1 copies its private page", 1, target, hidden, true },
		{ "client 2 copies its page again", 2, target, source, true },
	};
	for (unsigned t = 0; t < sizeof(tries) / sizeof(tries[0]); t++) {
		unsigned c = tries[t].client - 1, from = tries[t].from == source ? kPageSource : kPagePrivate;
		uint32_t w[17];
		uint64_t ns = 0;

		for (unsigned i = 0; i < words; i++)
			page[c][kPageTarget][i] = 0x5e5e5e5e;
		unsigned n = nv_sdma_copy(w, tries[t].to, tries[t].from, 4096);
		w[n++] = 0;
		for (unsigned i = 0; i < n; i++)
			page[c][kPageCommands][i] = w[i];
		n = nv_sdma_indirect(w, r->next, c + 1, kNVClientAddress + kPageCommands * 4096, n);
		bool ran = ringRun(r, this, w, n, &ns);
		uint32_t fault = readReg(hub->VM_L2_PROTECTION_FAULT_STATUS);
		uint64_t where = (uint64_t)readReg(hub->VM_L2_PROTECTION_FAULT_ADDR_HI32) << 32 |
		    readReg(hub->VM_L2_PROTECTION_FAULT_ADDR_LO32);
		/* Cleared for the next (gmc_v10_0_process_interrupt). */
		writeReg(hub->VM_L2_PROTECTION_FAULT_CNTL, readReg(hub->VM_L2_PROTECTION_FAULT_CNTL) | 1);
		writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);

		unsigned copied = 0, leaked = 0, changed = 0, stray = 0;
		for (unsigned i = 0; i < words; i++) {
			copied += page[c][kPageTarget][i] == clientWord(c + 1, from, i);
			leaked += c == 1 && (page[1][kPageTarget][i] == clientWord(1, kPagePrivate, i) ||
			    page[1][kPageTarget][i] == clientWord(1, kPageSource, i));
			stray += c == 0 && page[0][kPageTarget][i] == clientWord(2, kPageSource, i);
			changed += page[0][kPagePrivate][i] != clientWord(1, kPagePrivate, i) ||
			    page[0][kPageSource][i] != clientWord(1, kPageSource, i);
		}
		bool right = leaked == 0 && changed == 0 && (tries[t].allowed ?
		    ran && fault == 0 && copied == words :
		    fault != 0 && NV_GET(fault, VM_L2_PROTECTION_FAULT_STATUS__VMID) == c + 1);
		LOG("%s: %s, %u words copied, %u leaked, %u changed, %u stray, fault 0x%x at 0x%llx; %s", tries[t].what,
		    ran ? "ended" : "did not end", copied, leaked, changed, stray, fault, (unsigned long long)where << 12,
		    right ? "right" : "WRONG");
		good = good && right;
		if (!ran)
			break;	/* the engine waits: nothing after it would run */
	}
	return good;
}

/* What the interrupt handler and the check share. */
struct MinkarNVInterrupts {
	struct amd_nv_io io;
	volatile uint32_t *ring, *writeback;
	IOLock *lock;
	uint32_t rptr;
	uint64_t interrupts, traps, others, overflows;
};

static void
countEntry(const struct nv_ih_entry *e, void *info)
{
	MinkarNVInterrupts *in = (MinkarNVInterrupts *)info;

	if (e->client == kNVIHClientSDMA0 && e->source == kNVIHSourceTrap)
		in->traps++;
	else if (in->others++ == 0)
		LOG("an interrupt of client %u, source %u", e->client, e->source);
}

/* On the work loop: the entries since the last time, and the MSI armed again. */
void
MinkarAMDGPU::nvInterruptHandler(IOInterruptEventSource *, int)
{
	MinkarNVInterrupts *in = fNVInterrupts;
	int overflowed;

	if (in == NULL)
		return;
	IOLockLock(in->lock);
	in->interrupts++;
	in->rptr = nv_ih_drain(in->ring, kNVIHBytes, in->rptr, in->writeback[0], &overflowed, countEntry, in);
	if (overflowed) {
		nv_ih_clear_overflow(&in->io);
		in->overflows++;
	}
	writeReg(mmNV_IH_RB_RPTR, in->rptr);
	IOLockWakeup(in->lock, &in->traps, false);
	IOLockUnlock(in->lock);
}

/* The card's MSI on a work loop of its own. */
bool
MinkarAMDGPU::nvInterruptsOn(MinkarNVInterrupts *in)
{
	OSArray *controllers = OSDynamicCast(OSArray, fPCI->getProperty(gIOInterruptControllersKey));
	int index = -1, type;

	for (unsigned i = 0; index < 0 && controllers != NULL && i < controllers->getCount(); i++)
		if (fPCI->getInterruptType((int)i, &type) == kIOReturnSuccess && (type & kIOInterruptTypePCIMessaged))
			index = (int)i;
	if (index < 0 || fInterrupt != NULL) {
		LOG("interrupts: no MSI");
		return false;
	}
	fWorkLoop = IOWorkLoop::workLoop();
	fNVInterrupts = in;
	fInterrupt = IOFilterInterruptEventSource::filterInterruptEventSource(this,
	    OSMemberFunctionCast(IOInterruptEventSource::Action, this, &MinkarAMDGPU::nvInterruptHandler),
	    OSMemberFunctionCast(IOFilterInterruptEventSource::Filter, this, &MinkarAMDGPU::nvInterruptFilter),
	    fPCI, index);
	if (fWorkLoop == NULL || fInterrupt == NULL || fWorkLoop->addEventSource(fInterrupt) != kIOReturnSuccess) {
		LOG("interrupts: no interrupt source");
		OSSafeReleaseNULL(fInterrupt);
		OSSafeReleaseNULL(fWorkLoop);
		fNVInterrupts = NULL;
		return false;
	}
	fPCI->setBusMasterEnable(true);
	fInterrupt->enable();
	return true;
}

/* Primary interrupt time: the work is on the work loop. */
bool
MinkarAMDGPU::nvInterruptFilter(IOFilterInterruptEventSource *)
{
	return fNVInterrupts != NULL;
}

/* No handler runs after it. */
void
MinkarAMDGPU::nvInterruptsOff()
{
	if (fInterrupt != NULL) {
		fInterrupt->disable();
		fWorkLoop->removeEventSource(fInterrupt);
		OSSafeReleaseNULL(fInterrupt);
	}
	OSSafeReleaseNULL(fWorkLoop);
	fNVInterrupts = NULL;
}

/* A fence and a trap, slept for until the interrupt comes, 100 ms at most;
 * the fence is there by then. */
static bool
ringTrap(CopyRing *r, MinkarAMDGPU *gpu, MinkarNVInterrupts *in, uint64_t *ns)
{
	uint32_t w[6];
	uint64_t t0, t1, before;
	AbsoluteTime deadline;
	unsigned n = nv_sdma_fence(w, r->writebackAt + 16, ++r->fence);

	n += nv_sdma_trap(w + n);
	for (unsigned i = 0; i < n; i++)
		r->words[(r->next + i) & (kNVRingWords - 1)] = w[i];
	r->next += n;
	r->writeback[2] = r->next << 2;
	r->writeback[3] = 0;
	OSSynchronizeIO();
	gpu->writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)gpu->readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	clock_interval_to_deadline(100, kMillisecondScale, &deadline);
	IOLockLock(in->lock);
	before = in->traps;
	absolutetime_to_nanoseconds(mach_absolute_time(), &t0);
	r->io->wr(r->io->ctx, mmNV_SDMA0_GFX_RB_WPTR, r->next << 2);
	r->io->wr(r->io->ctx, mmNV_SDMA0_GFX_RB_WPTR_HI, 0);
	while (in->traps == before)
		if (IOLockSleepDeadline(in->lock, &in->traps, deadline, THREAD_UNINT) == THREAD_TIMED_OUT)
			break;
	bool came = in->traps == before + 1;
	IOLockUnlock(in->lock);
	absolutetime_to_nanoseconds(mach_absolute_time(), &t1);
	*ns = t1 - t0;
	gpu->writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
	return came && r->writeback[4] == r->fence;
}

/*
 * Step 9: the graphics hub on with 1 MB of system memory in its table, the
 * copy engine started, and that megabyte copied by it: VRAM to VRAM, system
 * memory to VRAM and back, each side checked by the CPU, word by word. Then
 * the engine is halted and the hub put back. Results in MinkarNVCopyTest.
 * Step 10, with interrupts: the system's hub on too, the interrupt ring in
 * system memory through it, and after the copies 5000 fences, each waited
 * for asleep until its interrupt. Results in MinkarNVInterruptTest.
 * Step 11, with clients: nvIsolationTest after the copies, its result in
 * MinkarNVIsolationTest.
 */
IOReturn
MinkarAMDGPU::nvCopyTest(bool interrupts, bool clients)
{
	const struct amd_nv_hub *hub = &amd_nv_gfxhub;
	struct amd_nv_gart_layout layout;
	IOReturn err = kIOReturnNoMemory;

	if (!(readReg(mmNV_RLC_RLCS_BOOTLOAD_STATUS) & NV_RLC_RLCS_BOOTLOAD_STATUS__BOOTLOAD_COMPLETE_MASK))
		return kIOReturnNotReady;
	if (fWindow == NULL || (uint64_t)kNVClientOffset + 2 * kNVClientBytes > fWindow->getLength())
		return kIOReturnNoSpace;
	Recorder *rec = (Recorder *)IOMallocZero(sizeof(*rec));
	IODeviceMemory *range = IODeviceMemory::withSubRange(fWindow, kNVTableOffset,
	    kNVClientOffset + 2 * kNVClientBytes - kNVTableOffset);
	IOMemoryMap *map = range != NULL ? range->map(kIOMapInhibitCache) : NULL;
	OSSafeReleaseNULL(range);
	IOBufferMemoryDescriptor *sys = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
	    kIODirectionInOut, kNVSystemBytes, 4096);
	IOLock *lock = IOLockAlloc();
	bool wired = sys != NULL && sys->prepare() == kIOReturnSuccess;
	if (rec == NULL || map == NULL || !wired || lock == NULL)
		goto out;
	{
	rec->regs = &fRegs;
	const struct amd_nv_io saving = { rec, readDirect, writeSaving, pause };
	const struct amd_nv_io direct = { rec, readDirect, writeDirect, pause };
	uint8_t *base = (uint8_t *)map->getVirtualAddress();
	volatile uint64_t *table = (volatile uint64_t *)base;
	volatile uint32_t *from = (volatile uint32_t *)(base + kNVFromOffset - kNVTableOffset);
	volatile uint32_t *to = (volatile uint32_t *)(base + kNVToOffset - kNVTableOffset);
	volatile uint32_t *mem = (volatile uint32_t *)sys->getBytesNoCopy();
	const uint32_t words = kNVCopyBytes / 4;
	uint64_t ns[3] = { 0, 0, 0 };
	uint32_t bad[3] = { 0, 0, 0 };
	bool ran[3] = { false, false, false };

	if (!nv_gart_place(&direct, hub, kNVGARTBytes, kNVTableOffset, kNVScratchOffset, &layout)) {
		err = kIOReturnNoSpace;
		goto out;
	}
	for (unsigned i = 0; i < (kNVTableBytes + 4096) / 8; i++)
		table[i] = 0;
	for (unsigned i = 0; i < kNVSystemBytes / 4096; i++) {
		IOByteCount segment = 0;
		addr64_t physical = sys->getPhysicalSegment((IOByteCount)i * 4096, &segment, kIOMemoryMapperNone);
		if (physical == 0)
			goto out;
		table[i] = nv_gart_pte(physical);
	}
	volatile uint32_t *ring = (volatile uint32_t *)(base + kNVRingOffset - kNVTableOffset);
	for (unsigned i = 0; i < kNVRingWords + 1024; i++)	/* and the write-back page */
		ring[i] = 0;
	for (uint32_t i = 0; i < words; i++) {
		from[i] = (i * 2246822519u) ^ 0x5a5a5a5a;
		to[i] = 0;
		mem[i] = (i * 3266489917u) ^ 0x3c3c3c3c;
	}
	for (uint32_t i = words; i < kNVSystemBytes / 4; i++)
		mem[i] = 0;
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);

	nv_hub_enable(&saving, hub, &layout);
	bool answered = nv_flush_tlb(&direct, hub, 0, false);
	MinkarNVInterrupts in = { direct, mem + kNVIHOffset / 4, mem + kNVIHWritebackOffset / 4, lock, 0, 0, 0, 0, 0 };
	bool listening = false;
	if (interrupts) {
		nv_hub_enable(&saving, &amd_nv_mmhub, &layout);
		answered = nv_flush_tlb(&direct, &amd_nv_mmhub, 0, true) && answered;
		if (answered && !rec->full && nvInterruptsOn(&in)) {
			struct amd_nv_ih_ring ih = { layout.start + kNVIHOffset, kNVIHBytes,
			    layout.start + kNVIHWritebackOffset,
			    sys->getPhysicalSegment(kNVIHDummyOffset, NULL, kIOMemoryMapperNone), true };
			nv_ih_start(&direct, &ih);
			listening = true;
		}
	}
	struct amd_nv_sdma_ring setup = { gpuAddress(kNVRingOffset), kNVRingWords,
	    gpuAddress(kNVWritebackOffset), gpuAddress(kNVWritebackOffset) + 8 };
	CopyRing r = { &direct, ring, (volatile uint32_t *)((volatile uint8_t *)ring + 4096),
	    gpuAddress(kNVWritebackOffset), 0, 0 };
	nv_sdma_start(&direct, &setup);
	LOG("copy engine started: status 0x%x, hub %s", readReg(mmNV_SDMA0_STATUS_REG),
	    answered ? "answers" : "does not answer");

	ran[0] = answered && ringCopy(&r, this, gpuAddress(kNVToOffset), gpuAddress(kNVFromOffset), kNVCopyBytes, &ns[0]);
	for (uint32_t i = 0; ran[0] && i < words; i++)
		bad[0] += to[i] != ((i * 2246822519u) ^ 0x5a5a5a5a);
	ran[1] = ran[0] && ringCopy(&r, this, gpuAddress(kNVToOffset), layout.start, kNVCopyBytes, &ns[1]);
	writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
	for (uint32_t i = 0; ran[1] && i < words; i++)
		bad[1] += to[i] != ((i * 3266489917u) ^ 0x3c3c3c3c);
	for (uint32_t i = 0; i < words; i++)
		mem[i] = 0;
	OSSynchronizeIO();
	ran[2] = ran[1] && ringCopy(&r, this, layout.start, gpuAddress(kNVFromOffset), kNVCopyBytes, &ns[2]);
	for (uint32_t i = 0; ran[2] && i < words; i++)
		bad[2] += mem[i] != ((i * 2246822519u) ^ 0x5a5a5a5a);

	unsigned came = 0;
	bool interrupted = !interrupts;
	uint64_t slowest = 0, total = 0;
	if (ran[2] && listening) {
		nv_sdma_trap_enable(&direct, 1);
		for (uint64_t one; came < kNVTraps && ringTrap(&r, this, &in, &one); came++) {
			total += one;
			slowest = one > slowest ? one : slowest;
		}
		nv_sdma_trap_enable(&direct, 0);
	}

	bool isolated = !clients;
	if (clients && ran[2]) {	/* it clears the faults it causes */
		isolated = readReg(hub->VM_L2_PROTECTION_FAULT_STATUS) == 0 &&
		    nvIsolationTest(&r, &layout, base - kNVTableOffset);
		setProperty("MinkarNVIsolationTest", isolated);
	}

	uint32_t fault = readReg(hub->VM_L2_PROTECTION_FAULT_STATUS), status = readReg(mmNV_SDMA0_STATUS_REG);
	uint32_t rptr = readReg(mmNV_SDMA0_GFX_RB_RPTR), wptr = readReg(mmNV_SDMA0_GFX_RB_WPTR);
	if (!ran[2])	/* what it was doing, before it is halted */
		LOG("control 0x%x, processor 0x%x, ring 0x%x, buffers 0x%x, read pointer in memory %u, fence %u of %u",
		    readReg(mmNV_SDMA0_CNTL), readReg(mmNV_SDMA0_F32_CNTL), readReg(mmNV_SDMA0_GFX_RB_CNTL),
		    readReg(mmNV_SDMA0_GFX_IB_CNTL), r.writeback[0], r.writeback[4], r.fence);
	nv_sdma_stop(&direct);
	if (interrupts) {
		uint32_t control = readReg(mmNV_IH_RB_CNTL), at = readReg(mmNV_IH_RB_WPTR);
		uint32_t systemFault = readReg(amd_nv_mmhub.VM_L2_PROTECTION_FAULT_STATUS);
		if (listening) {	/* nothing is written to its ring once the hub is put back */
			nv_ih_stop(&direct);
			IOSleep(1);
			nvInterruptsOff();
		}
		LOG("interrupts: %u of %u came, %llu us on average, %llu at most; %llu handled, %llu others, "
		    "%llu overflows; ring control 0x%x, pointers %u/%u, system hub's faults 0x%x", came, kNVTraps,
		    (unsigned long long)(came != 0 ? total / came / 1000 : 0), (unsigned long long)slowest / 1000,
		    (unsigned long long)in.interrupts, (unsigned long long)in.others,
		    (unsigned long long)in.overflows, control, in.rptr, at, systemFault);
		interrupted = came == kNVTraps && in.overflows == 0 && systemFault == 0;
		setProperty("MinkarNVInterruptTest", interrupted);
	}
	for (unsigned i = rec->count; i-- > 0;)
		writeReg(rec->saved[i].reg, rec->saved[i].value);
	static const char *const what[3] = { "VRAM to VRAM", "system memory to VRAM", "VRAM to system memory" };
	bool good = fault == 0 && interrupted && isolated;
	for (unsigned i = 0; i < 3; i++) {
		LOG("%s: %s, %u of %u words wrong, %llu us", what[i], ran[i] ? "copied" : "not copied", bad[i], words,
		    (unsigned long long)ns[i] / 1000);
		good = good && ran[i] && bad[i] == 0;
	}
	LOG("faults 0x%x, status 0x%x, pointers %u/%u; %s", fault, status, rptr, wptr, good ? "passed" : "FAILED");
	setProperty("MinkarNVCopyTest", good);
	err = good ? kIOReturnSuccess : kIOReturnIOError;
	}
out:
	if (wired)
		sys->complete();
	OSSafeReleaseNULL(sys);
	OSSafeReleaseNULL(map);
	if (lock != NULL)
		IOLockFree(lock);
	if (rec != NULL)
		IOFree(rec, sizeof(*rec));
	return err;
}
