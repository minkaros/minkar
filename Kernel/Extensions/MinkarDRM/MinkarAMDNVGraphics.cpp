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
 * Navi 23's graphics engine (R4): its command processor's ring, run by the
 * kernel, and clients' buffers of commands through it, each in its client's
 * address space. Three steps by hand ("MinkarPSPStep", administrators),
 * with the copy engine on (12): the engine on and two clients' buffers
 * (14), what a client's buffer may not reach (15), and one that never ends
 * (16). No program sends commands yet.
 */

#include <IOKit/IOLib.h>
#include "MinkarAMDFramebuffer.h"
#include "MinkarAMDGPU.h"
#include "MinkarAMDNV.h"
#include "amd_nv_sdma.h"
#include "amd_nv_gfx.h"
#include "amd_nv_gfx_info.h"
#include "atom_glue.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: graphics: " fmt "\n", ##__VA_ARGS__)

enum {
	kGFXReadPointer = 16, kGFXWritePointer = 18, kGFXFence = 20,	/* words of the write-back page */
	kGFXTimeoutMS = 1000,
	kGFXSpinNS = 20000,		/* the shortest buffers end before a sleep would */
	kGFXRounds = 1000, kGFXWords = 64, kGFXHangs = 3,
};

static uint64_t
nowNS()
{
	uint64_t ns;

	absolutetime_to_nanoseconds(mach_absolute_time(), &ns);
	return ns;
}

/* The words in w on the ring, up to a whole read of the processor's, and
 * the fence that they end with waited for. Called with fDMALock held. */
IOReturn
MinkarAMDGPU::nvGraphicsSubmit(uint32_t *w, unsigned n)
{
	MinkarNVEngine *e = fNV;
	volatile uint32_t *ring = e->ring + (kNVGFXRingOffset - kNVRingOffset) / 4;
	uint32_t nop;

	(void)nv_gfx_pad(&nop, 1);
	for (unsigned i = 0; i < n; i++)
		ring[e->gfxNext++ & (kNVGFXRingWords - 1)] = w[i];
	while (e->gfxNext & (NV_GFX_RING_ALIGN - 1))
		ring[e->gfxNext++ & (kNVGFXRingWords - 1)] = nop;
	e->writeback[kGFXWritePointer] = (uint32_t)e->gfxNext;
	e->writeback[kGFXWritePointer + 1] = (uint32_t)(e->gfxNext >> 32);
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	writeReg(mmNV_CP_RB0_WPTR, (uint32_t)e->gfxNext);
	writeReg(mmNV_CP_RB0_WPTR_HI, (uint32_t)(e->gfxNext >> 32));
	const uint64_t start = nowNS();
	for (;;) {
		uint64_t waited = nowNS() - start;
		writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
		if (e->writeback[kGFXFence] == e->gfxFence)
			return kIOReturnSuccess;
		if (waited > kGFXTimeoutMS * 1000000ull)
			break;
		if (waited < (e->listening ? kGFXSpinNS : 200000))
			IODelay(2);
		else if (e->listening) {
			/* Until its interrupt, a millisecond at most: the fence is what counts. */
			MinkarNVInterrupts *in = e->interrupts;
			AbsoluteTime soon;
			clock_interval_to_deadline(1, kMillisecondScale, &soon);
			IOLockLock(in->lock);
			writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
			if (e->writeback[kGFXFence] != e->gfxFence)
				(void)IOLockSleepDeadline(in->lock, &in->traps, soon, THREAD_UNINT);
			IOLockUnlock(in->lock);
		} else
			IOSleep(1);
	}
	LOG("fence %u not reached (%u): status 0x%x 0x%x, processor 0x%x, busy 0x%x, stalled 0x%x 0x%x, "
	    "pointers 0x%x/0x%x, buffer 0x%x%08x, fault 0x%x at page 0x%x%08x", e->gfxFence, e->writeback[kGFXFence],
	    readReg(mmNV_GRBM_STATUS), readReg(mmNV_GRBM_STATUS2), readReg(mmNV_CP_STAT), readReg(mmNV_CP_BUSY_STAT),
	    readReg(mmNV_CP_STALLED_STAT1), readReg(mmNV_CP_STALLED_STAT2), readReg(mmNV_CP_RB0_RPTR),
	    readReg(mmNV_CP_RB0_WPTR), readReg(mmNV_CP_IB1_BASE_HI), readReg(mmNV_CP_IB1_BASE_LO),
	    readReg(amd_nv_gfxhub.VM_L2_PROTECTION_FAULT_STATUS), readReg(amd_nv_gfxhub.VM_L2_PROTECTION_FAULT_ADDR_HI32),
	    readReg(amd_nv_gfxhub.VM_L2_PROTECTION_FAULT_ADDR_LO32));
	return kIOReturnTimeout;
}

/*
 * The engine from any state, its ring empty but for the clear state, which
 * the processor has to get through. As amdgpu, a processor that is still
 * busy with nothing to do is said and given its commands. The compute
 * processor runs too, as amdgpu has it for its queues: on the card the
 * first try without it read nothing, the next with it did. calibrate: the
 * graphics block is, first. Called with fDMALock held.
 */
bool
MinkarAMDGPU::nvGraphicsRing(bool calibrate)
{
	MinkarNVEngine *e = fNV;
	volatile uint32_t *ring = e->ring + (kNVGFXRingOffset - kNVRingOffset) / 4;
	volatile uint32_t *clear = e->ring + (kNVGFXClearOffset - kNVRingOffset) / 4;
	const uint64_t writeback = fVRAMStart + kNVWritebackOffset;
	const unsigned room = NV_GFX_CLEAR_WORDS + 4 + 3 + 8;
	uint32_t *w = (uint32_t *)IOMallocZero(room * sizeof(*w)), nop;

	if (w == NULL)
		return false;
	unsigned n = nv_gfx_clear(w);
	(void)nv_gfx_pad(&nop, 1);
	for (unsigned i = 0; i < n; i++)
		clear[i] = w[i];
	for (unsigned i = 0; i < kNVGFXRingWords; i++)
		ring[i] = nop;
	for (unsigned i = kGFXReadPointer; i < kGFXFence + 2; i++)
		e->writeback[i] = 0;
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	const struct amd_nv_gfx_ring r = { fVRAMStart + kNVGFXRingOffset, kNVGFXRingWords,
	    writeback + kGFXReadPointer * 4, writeback + kGFXWritePointer * 4, fVRAMStart + kNVGFXClearOffset, n,
	    fVRAMStart + kNVGFXQueueOffset, e->ring + (kNVGFXQueueOffset - kNVRingOffset) / 4 };
	e->gfxNext = 0;
	e->gfxFence = 0;
	if (calibrate)
		(void)smuCalibrateGraphics();
	writeReg(mmNV_CP_MEC_CNTL, 0);
	IODelay(50);
	if (!nv_gfx_start(&e->io, &r))
		LOG("busy with nothing to do: processor 0x%x, busy 0x%x, stalled 0x%x 0x%x, at 0x%x 0x%x 0x%x 0x%x",
		    readReg(mmNV_CP_STAT), readReg(mmNV_CP_BUSY_STAT), readReg(mmNV_CP_STALLED_STAT1),
		    readReg(mmNV_CP_STALLED_STAT2), readReg(mmNV_CP_PFP_INSTR_PNTR), readReg(mmNV_CP_ME_INSTR_PNTR),
		    readReg(mmNV_CP_CE_INSTR_PNTR), readReg(mmNV_CP_MEC1_INSTR_PNTR));
	nv_gfx_power_brake(&e->io);
	if (e->listening) {
		nv_gfx_refusal_interrupts(&e->io);
		nv_gfx_end_interrupts(&e->io);
	}
	writeReg(mmNV_SCRATCH_REG0, 0xcafedead);
	n += nv_gfx_begin(w + n);
	n += nv_gfx_write_uconfig(w + n, mmNV_SCRATCH_REG0, 0xdeadbeef);
	n += nv_gfx_fence(w + n, writeback + kGFXFence * 4, ++e->gfxFence, false);
	IOReturn err = nvGraphicsSubmit(w, n);
	uint32_t scratch = readReg(mmNV_SCRATCH_REG0);
	e->gfxOn = err == kIOReturnSuccess && scratch == 0xdeadbeef;
	if (!e->gfxOn) {
		LOG("not started: 0x%x, scratch 0x%x, processor 0x%x, control 0x%x, at 0x%x 0x%x 0x%x 0x%x", err,
		    scratch, readReg(mmNV_CP_STAT), readReg(mmNV_CP_ME_CNTL), readReg(mmNV_CP_PFP_INSTR_PNTR),
		    readReg(mmNV_CP_ME_INSTR_PNTR), readReg(mmNV_CP_CE_INSTR_PNTR), readReg(mmNV_CP_MEC1_INSTR_PNTR));
		(void)nv_gfx_enable(&e->io, 0);
	}
	IOFree(w, room * sizeof(*w));
	return e->gfxOn;
}

static uint32_t
vbiosRead(void *gpu, uint32_t reg)
{
	return ((MinkarAMDGPU *)gpu)->readReg(reg);
}

/* What the engine has, said in MinkarGFXConfig for the clients' drivers.
 * Called with fDMALock held, the engine on. */
bool
MinkarAMDGPU::nvGraphicsDescribe()
{
	MinkarNVEngine *e = fNV;
	struct amd_nv_gfx_info info;
	uint32_t *table = (uint32_t *)IOMallocData(NV_DISCOVERY_BYTES);
	uint64_t memory = (uint64_t)readReg(mmNV_RCC_DEV0_EPF0_RCC_CONFIG_MEMSIZE) << 20;

	if (table == NULL || memory <= NV_DISCOVERY_FROM_END) {
		if (table != NULL)
			IOFreeData(table, NV_DISCOVERY_BYTES);
		return false;
	}
	MinkarAMDVRAMAccess(&fRegs, memory - NV_DISCOVERY_FROM_END, table, NV_DISCOVERY_BYTES / 4, false);
	int why = nv_gfx_discovery((const uint8_t *)table, &info);
	IOFreeData(table, NV_DISCOVERY_BYTES);
	if (why != 0) {
		LOG("the card's table of its parts is not right (%d)", why);
		return false;
	}
	nv_gfx_units(&e->io, &info);
	uint32_t revision = NV_GET(readReg(mmNV_RCC_DEV0_EPF0_STRAP0), RCC_DEV0_EPF0_STRAP0__STRAP_ATI_REV_ID_DEV0_F0);
	struct minkar_atom_fw_board board = {};
	if (fAtom != NULL)
		minkar_atom_fw_board(fAtom, vbiosRead, this, &board);
	const struct { const char *key; uint32_t value; } numbers[] = {
		{ "GraphicsMajor", 10 }, { "GraphicsMinor", 3 }, { "GraphicsStepping", 4 },
		{ "MemoryType", board.type }, { "MemoryWidth", board.width }, { "EngineClock", board.engine_clock * 10 },
		{ "MemoryClock", board.memory_clock * 10 }, { "ReferenceClock", board.reference_clock * 10 },
		{ "RevisionID", revision }, { "ShaderEngines", info.engines }, { "ShaderArraysPerEngine", info.arrays_per_engine },
		{ "ComputeUnitsPerArray", info.cus_per_array }, { "ComputeUnits", info.cus },
		{ "BackendsPerEngine", info.rbs_per_engine }, { "Backends", info.rbs }, { "BackendMask", info.rb_mask },
		{ "L2Caches", info.l2_caches }, { "L2CachesDisabled", info.l2_disabled }, { "AddrConfig", info.addr_config },
		{ "VectorRegisters", info.vgprs }, { "GeometryThreads", info.gs_threads },
		{ "GeometryTableDepth", info.gs_table_depth }, { "GeometryBufferDepth", info.gs_buffer_depth },
		{ "DoubleOffchipBuffers", info.double_offchip }, { "WaveSize", info.wave_size },
	};
	OSDictionary *d = OSDictionary::withCapacity(26);
	if (d == NULL)
		return false;
	for (size_t i = 0; i < sizeof(numbers) / sizeof(numbers[0]); i++) {
		OSNumber *n = OSNumber::withNumber(numbers[i].value, 32);
		if (n != NULL) {
			d->setObject(numbers[i].key, n);
			n->release();
		}
	}
	OSData *cu = OSData::withBytes(info.cu_mask, sizeof(info.cu_mask));
	if (cu != NULL) {
		d->setObject("ComputeUnitMasks", cu);
		cu->release();
	}
	setProperty("MinkarGFXConfig", d);
	d->release();
	LOG("%u engines of %u arrays, %u compute units, %u render backends (0x%x), %u L2 caches (0x%x off), "
	    "GB_ADDR_CONFIG 0x%08x, revision %u", info.engines, info.arrays_per_engine, info.cus, info.rbs, info.rb_mask,
	    info.l2_caches, info.l2_disabled, info.addr_config, revision);
	LOG("the VBIOS's memory: type 0x%x, %u bits; clocks at boot: engine %u kHz, memory %u kHz, reference %u kHz; "
	    "tables SMU 0x%x, graphics 0x%x, memory 0x%x", board.type, board.width, board.engine_clock * 10,
	    board.memory_clock * 10, board.reference_clock * 10, board.smu_table, board.gfx_table, board.vram_table);
	return true;
}

IOReturn
MinkarAMDGPU::nvGraphicsStart()
{
	MinkarNVEngine *e = fNV;

	if (e == NULL || !e->on)
		return kIOReturnNotReady;
	IOLockLock(fDMALock);
	bool on = e->gfxOn, described = false;
	if (!on) {
		uint64_t t0 = nowNS();
		on = nvGraphicsRing(false);
		if (!on) {
			uint32_t held;
			nv_rlc_safe_mode(&e->io, 1);
			(void)nv_gfx_reset(&e->io, 0, &held);
			nv_rlc_safe_mode(&e->io, 0);
			LOG("again, calibrated");
			on = nvGraphicsRing(true);
		}
		LOG("%s after %llu us: status 0x%x 0x%x, %u of the ring's words read", on ? "on" : "FAILED",
		    (unsigned long long)(nowNS() - t0) / 1000, readReg(mmNV_GRBM_STATUS), readReg(mmNV_GRBM_STATUS2),
		    e->writeback[kGFXReadPointer]);
		setProperty("MinkarNVGraphics", on);
		described = on && nvGraphicsDescribe();
		if (on && !described)
			LOG("the engine is not described: no driver can use it");
	}
	if (described) {
		/* Whose memory windows' frames are best in. */
		setProperty("MinkarLightsDisplay", lightsDisplay());
		makeNode();
	}
	IOLockUnlock(fDMALock);
	/* The window server may draw and present with it from its next start. */
	OSIterator *it = described ? fPCI->getClientIterator() : NULL;
	OSObject *o;
	while (it != NULL && (o = it->getNextObject()) != NULL) {
		MinkarAMDFramebuffer *f = OSDynamicCast(MinkarAMDFramebuffer, o);
		if (f != NULL)
			f->setProperty("MinkarAcceleratorClass", "MinkarAMDGPU");
	}
	OSSafeReleaseNULL(it);
	return on ? kIOReturnSuccess : kIOReturnIOError;
}

/* The engine from a hang of these contexts: reset and started again; off
 * for good when it does not come back. Called with fDMALock held. */
void
MinkarAMDGPU::nvGraphicsRecover(uint32_t contexts)
{
	MinkarNVEngine *e = fNV;
	uint64_t t0 = nowNS();

	e->gfxResets++;
	setProperty("MinkarNVGraphicsResets", e->gfxResets, 32);
	e->gfxOn = false;
	nv_rlc_safe_mode(&e->io, 1);
	uint32_t held = 0;
	bool dropped = nv_gfx_reset(&e->io, contexts, &held);
	nv_rlc_safe_mode(&e->io, 0);
	bool back = dropped && nvGraphicsRing(false);
	LOG("reset %u: contexts 0x%x %s (0x%x held), %s after %llu us", e->gfxResets, contexts,
	    dropped ? "dropped" : "NOT DROPPED", held, back ? "back" : "not back: off", (unsigned long long)(nowNS() - t0) / 1000);
	if (!back)
		setProperty("MinkarNVGraphics", false);
}

/* What a buffer touched and does not have, kept in the engine's state and
 * cleared for the next one. Called with fDMALock held. */
void
MinkarAMDGPU::nvGraphicsTakeFault()
{
	const struct amd_nv_hub *hub = &amd_nv_gfxhub;

	fNV->gfxFault = readReg(hub->VM_L2_PROTECTION_FAULT_STATUS);
	fNV->gfxFaultAt = (uint64_t)readReg(hub->VM_L2_PROTECTION_FAULT_ADDR_HI32) << 44 |
	    (uint64_t)readReg(hub->VM_L2_PROTECTION_FAULT_ADDR_LO32) << 12;
	if (fNV->gfxFault != 0)
		writeReg(hub->VM_L2_PROTECTION_FAULT_CNTL, readReg(hub->VM_L2_PROTECTION_FAULT_CNTL) | 1);
}

/* A buffer of a client's space, run and waited for. Called with fDMALock held. */
IOReturn
MinkarAMDGPU::nvGraphicsRun(unsigned vmid, uint64_t at, uint32_t words, uint64_t *ns)
{
	MinkarNVEngine *e = fNV;
	uint32_t w[NV_GFX_JOB_WORDS];

	if (!e->on || !e->gfxOn)
		return kIOReturnNotResponding;
	if (vmid == 0 || vmid >= 16 || words == 0 || words > 0xfffff || (at & 3) != 0)
		return kIOReturnBadArgument;	/* never in the kernel's space */
	uint64_t t0 = nowNS();
	unsigned n = nv_gfx_job(w, vmid, at, words, fVRAMStart + kNVWritebackOffset + kGFXFence * 4, ++e->gfxFence, e->listening);
	IOReturn err = nvGraphicsSubmit(w, n);
	if (ns != NULL)
		*ns = nowNS() - t0;
	nvGraphicsTakeFault();
	if (err != kIOReturnSuccess)
		nvGraphicsRecover(1u << vmid);
	return err;
}

/* A client's buffer, run in its space; fault is what it touched and does
 * not have, said once and cleared for the next. */
IOReturn
MinkarAMDGPU::nvRunClient(unsigned vmid, uint64_t at, uint32_t words, uint64_t *ns, uint32_t *fault)
{
	if (fNV == NULL || fDMALock == NULL)
		return kIOReturnNotReady;
	if (vmid == 0 || vmid >= 16)
		return kIOReturnBadArgument;
	IOLockLock(fDMALock);
	fNV->gfxFault = 0;
	IOReturn err = fNV->directory[vmid] == 0 ? kIOReturnBadArgument : nvGraphicsRun(vmid, at, words, ns);
	uint32_t status = fNV->gfxFault;
	if (status != 0) {
		LOG("context %u: protection fault 0x%x at 0x%llx", NV_GET(status, VM_L2_PROTECTION_FAULT_STATUS__VMID),
		    status, (unsigned long long)fNV->gfxFaultAt);
		/* Another context's (a copy's) is not this client's to know. */
		if (NV_GET(status, VM_L2_PROTECTION_FAULT_STATUS__VMID) != vmid)
			status = 0;
	}
	IOLockUnlock(fDMALock);
	if (fault != NULL)
		*fault = status;
	return err;
}

/* n words of commands in a test client's page, run. */
static void
put(MinkarNVTestClient *c, const uint32_t *w, unsigned n)
{
	for (unsigned i = 0; i < n; i++)
		c->page[kTestCommands][i] = w[i];
}

/* The client writes words of its page: whether they are all there. */
bool
MinkarAMDGPU::nvStillWrites(MinkarNVTestClient *c, unsigned client)
{
	uint32_t w[5];
	unsigned n = 0, wrong = 0;

	for (unsigned i = 0; i < kGFXWords; i++) {
		c->page[kTestTarget][i] = 0;
		unsigned k = nv_gfx_write_memory(w, kNVTestAddress + kTestTarget * 4096 + i * 4, nvTestWord(client, i));
		for (unsigned j = 0; j < k; j++)
			c->page[kTestCommands][n++] = w[j];
	}
	IOReturn err = nvGraphicsRun(c->vmid, kNVTestAddress + kTestCommands * 4096, n, NULL);
	for (unsigned i = 0; i < kGFXWords; i++)
		wrong += c->page[kTestTarget][i] != nvTestWord(client, i);
	if (err != kIOReturnSuccess || wrong != 0)
		LOG("client %u's writes: 0x%x, %u of %u words wrong", client + 1, err, wrong, (unsigned)kGFXWords);
	return err == kIOReturnSuccess && wrong == 0;
}

/* Step 14. Results in MinkarNVGraphicsTest. */
IOReturn
MinkarAMDGPU::nvGraphicsTest()
{
	MinkarNVTestClient client[kTestClients] = {};
	IOReturn err = nvGraphicsStart();
	unsigned round = 0;
	uint32_t fault = 0;

	if (err != kIOReturnSuccess)
		return err;
	err = nvMakeTestClients(client);
	if (err == kIOReturnSuccess) {
		IOLockLock(fDMALock);
		uint64_t t0 = nowNS(), ends = fNV->listening ? fNV->interrupts->ends : 0;
		while (round < kGFXRounds && fault == 0 && nvStillWrites(&client[round & 1], round & 1)) {
			fault = fNV->gfxFault;
			round++;
		}
		uint64_t each = round != 0 ? (nowNS() - t0) / round / 1000 : 0;
		LOG("%u of %u buffers of two clients right, %llu us each, %llu interrupts, faults 0x%x", round,
		    (unsigned)kGFXRounds, (unsigned long long)each,
		    (unsigned long long)(fNV->listening ? fNV->interrupts->ends - ends : 0), fault);
		IOLockUnlock(fDMALock);
	}
	nvDropTestClients(client);
	bool good = err == kIOReturnSuccess && round == kGFXRounds && fault == 0;
	LOG("%s (0x%x)", good ? "passed" : "FAILED", err);
	setProperty("MinkarNVGraphicsTest", good);
	return err != kIOReturnSuccess ? err : good ? kIOReturnSuccess : kIOReturnIOError;
}

/* The idle parts' clocks off while the block works, or all of them always
 * on, as they start. Back to always on if the engine does not work with it.
 * 1 Jan 2027, all of the load: 75 W with it and 99 W without, as fast. */
IOReturn
MinkarAMDGPU::nvGating(bool on)
{
	if (fNV == NULL || !fNV->gfxOn)
		return kIOReturnNotReady;
	IOLockLock(fDMALock);
	nv_rlc_safe_mode(&fNV->io, 1);
	uint64_t was = nv_gfx_medium_gating(&fNV->io, on);
	nv_rlc_safe_mode(&fNV->io, 0);
	IOLockUnlock(fDMALock);
	LOG("the idle parts' clocks %s: overrides 0x%x, then 0x%x", on ? "off" : "on", (uint32_t)(was >> 32),
	    (uint32_t)was);
	IOReturn err = nvGraphicsTest();
	if (err != kIOReturnSuccess && on) {
		LOG("the engine does not work with it: back");
		(void)nvGating(false);
	}
	return err;
}

/*
 * Step 15: the second client's buffer reads the first's VRAM by its own
 * address, writes there and writes where it has nothing: each has to end
 * in a fault of its context, with nothing read or changed. Then registers,
 * as in step 13: written first by the kernel, so that the packet is known
 * to work, then by a client, which must leave them as they were, whether
 * the processor goes on or has to be reset. Both clients work after each.
 * Results in MinkarNVGraphicsIsolationTest.
 */
IOReturn
MinkarAMDGPU::nvGraphicsIsolationTest()
{
	const struct amd_nv_hub *hub = &amd_nv_gfxhub;
	MinkarNVEngine *e = fNV;
	MinkarNVTestClient client[kTestClients] = {};
	bool good = false;

	if (e == NULL || !e->gfxOn)
		return kIOReturnNotReady;
	IOReturn err = nvMakeTestClients(client);
	if (err == kIOReturnSuccess && e->directory[15] != 0)
		err = kIOReturnBusy;
	if (err == kIOReturnSuccess) {
		const uint64_t theirs = gpuAddress(client[0].offset + kTestSource * 4096);
		const uint64_t target = kNVTestAddress + kTestTarget * 4096, nothing = kNVTestAddress + kTestPages * 4096;
		const struct { const char *what; uint64_t to, from; } tries[] = {
			{ "reads client 1's VRAM", target, theirs },
			{ "writes client 1's VRAM", theirs, 0 },
			{ "writes where it has nothing", nothing, 0 },
		};
		uint32_t w[16];

		IOLockLock(fDMALock);
		good = nvStillWrites(&client[0], 0) && nvStillWrites(&client[1], 1);
		for (unsigned t = 0; good && t < sizeof(tries) / sizeof(tries[0]); t++) {
			unsigned changed = 0;

			client[1].page[kTestTarget][0] = 0x5e5e5e5e;
			unsigned n = tries[t].from != 0 ? nv_gfx_copy_word(w, tries[t].to, tries[t].from) :
			    nv_gfx_write_memory(w, tries[t].to, 0xbadbad);
			put(&client[1], w, n);
			uint32_t resets = e->gfxResets;
			IOReturn ran = nvGraphicsRun(client[1].vmid, kNVTestAddress, n, NULL);
			uint32_t fault = e->gfxFault;
			writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
			uint32_t got = client[1].page[kTestTarget][0];
			for (unsigned i = 0; i < kTestWords; i++)
				changed += client[0].page[kTestSource][i] != nvTestWord(0, i);
			bool right = changed == 0 && got != nvTestWord(0, 0) && fault != 0 &&
			    NV_GET(fault, VM_L2_PROTECTION_FAULT_STATUS__VMID) == client[1].vmid;
			LOG("client 2 %s: 0x%x, its word 0x%x, %u of client 1's changed, fault 0x%x at 0x%llx, %u resets; %s",
			    tries[t].what, ran, got, changed, fault, (unsigned long long)e->gfxFaultAt, e->gfxResets - resets,
			    right ? "refused" : "WRONG");
			good = nvStillWrites(&client[0], 0) && nvStillWrites(&client[1], 1) && right;
		}

		const struct { const char *what; uint32_t reg; } registers[] = {
			{ "a scratch register", mmNV_GRBM_SCRATCH_REG0 },
			{ "context 15's page table", hub->VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32 + 15 * hub->ctx_addr_distance },
		};
		const uint32_t ours = 0x12345000, value = 0x5a5a5000;
		for (unsigned r = 0; good && r < sizeof(registers) / sizeof(registers[0]); r++) {
			uint32_t reg = registers[r].reg, was = readReg(reg);

			unsigned n = nv_gfx_write_register(w, reg, ours);
			n += nv_gfx_fence(w + n, fVRAMStart + kNVWritebackOffset + kGFXFence * 4, ++e->gfxFence, false);
			IOReturn ran = nvGraphicsSubmit(w, n);
			uint32_t kernel = readReg(reg);
			writeReg(reg, was);
			uint32_t before = readReg(reg);
			client[0].page[kTestTarget][0] = 0;
			n = nv_gfx_write_register(w, reg, value);
			n += nv_gfx_write_memory(w + n, target, 0x600d);
			put(&client[0], w, n);
			uint64_t others = e->interrupts->others;
			uint32_t resets = e->gfxResets;
			IOReturn sent = nvGraphicsRun(client[0].vmid, kNVTestAddress, n, NULL);
			IOSleep(2);
			uint32_t after = readReg(reg);
			writeReg(reg, was);
			bool known = ran == kIOReturnSuccess && kernel == ours, refused = known && after == before;
			LOG("%s (0x%x, 0x%x): the kernel's write 0x%x leaves 0x%x; a client's 0x%x leaves 0x%x, "
			    "what follows it %s, %u interrupts, %u resets; %s", registers[r].what, reg, was, ran, kernel,
			    sent, after, client[0].page[kTestTarget][0] == 0x600d ? "runs" : "does not run",
			    (unsigned)(e->interrupts->others - others), e->gfxResets - resets,
			    !known ? "NOT KNOWN" : refused ? "refused" : "NOT REFUSED");
			good = nvStillWrites(&client[0], 0) && nvStillWrites(&client[1], 1) && refused;
		}
		bool copies = nvStillCopies(&client[0], 0);
		LOG("the copy engine %s", copies ? "works" : "DOES NOT WORK");
		good = good && copies;
		IOLockUnlock(fDMALock);
	}
	nvDropTestClients(client);
	LOG("isolation %s (0x%x)", good ? "passed" : "FAILED", err);
	setProperty("MinkarNVGraphicsIsolationTest", good);
	return err != kIOReturnSuccess ? err : good ? kIOReturnSuccess : kIOReturnIOError;
}

/* Step 16: a buffer that waits for a word nobody writes, until the engine
 * is reset; nothing of it may go on when the word comes, and both clients
 * and the copy engine work, three times over. Results in MinkarNVGraphicsHangTest. */
IOReturn
MinkarAMDGPU::nvGraphicsHangTest()
{
	MinkarNVEngine *e = fNV;
	MinkarNVTestClient client[kTestClients] = {};
	unsigned recovered = 0;

	if (e == NULL || !e->gfxOn)
		return kIOReturnNotReady;
	IOReturn err = nvMakeTestClients(client);
	if (err == kIOReturnSuccess) {
		const uint64_t target = kNVTestAddress + kTestTarget * 4096;
		volatile uint32_t *word = client[0].page[kTestTarget];
		uint32_t w[12];

		IOLockLock(fDMALock);
		bool good = nvStillWrites(&client[0], 0) && nvStillWrites(&client[1], 1);
		while (good && recovered < kGFXHangs) {
			uint64_t ns = 0;

			word[0] = 0;
			word[1] = 0;
			unsigned n = nv_gfx_wait(w, target, 0x77);
			n += nv_gfx_write_memory(w + n, target + 4, 0xbad);
			put(&client[0], w, n);
			IOReturn hung = nvGraphicsRun(client[0].vmid, kNVTestAddress, n, &ns);
			word[0] = 0x77;
			OSSynchronizeIO();
			writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
			IOSleep(20);
			writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
			bool ended = word[1] == 0;
			bool works = nvStillWrites(&client[1], 1) && nvStillWrites(&client[0], 0);
			bool copies = nvStillCopies(&client[1], 1);
			LOG("a buffer that never ends: 0x%x after %llu ms, %s after its reset; both clients %s, the copy engine %s",
			    hung, (unsigned long long)ns / 1000000, ended ? "nothing of it" : "IT WENT ON",
			    works ? "write" : "DO NOT WRITE", copies ? "works" : "DOES NOT WORK");
			good = hung == kIOReturnTimeout && ended && works && copies;
			recovered += good;
		}
		IOLockUnlock(fDMALock);
	}
	nvDropTestClients(client);
	bool passed = err == kIOReturnSuccess && recovered == kGFXHangs;
	LOG("%u of %u hangs recovered (0x%x); %s", recovered, (unsigned)kGFXHangs, err, passed ? "passed" : "FAILED");
	setProperty("MinkarNVGraphicsHangTest", passed);
	return err != kIOReturnSuccess ? err : passed ? kIOReturnSuccess : kIOReturnIOError;
}
