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
 * Navi 23's security processor (PSP, MP0 11.0.11; Docs/GPU.md), as
 * amdgpu's psp_v11_0.c and amdgpu_psp.c (MIT) start it: the bootloader
 * given, in turn, the key database, the SPL table, the system driver and
 * the secure OS, each copied to the firmware buffer in VRAM; then the
 * secure OS's sign of life. Its region of VRAM: amd_psp.h. Run by hand
 * for now ("MinkarPSPStep", administrators): AMD's files are on the root
 * file system, which the driver starts before.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOUserClient.h>
#include <pexpert/pexpert.h>
#include <libkern/c++/OSNumber.h>
#include "MinkarAMDGPU.h"
#include "MinkarAMDFramebuffer.h"
#include "MinkarAMDFirmware.h"
#include "amd_psp.h"
#include "amd_smu11_layout.h"
#include "amd_nv_hub_regs.h"
#include "amd_dcn302_regs.h"
#include "atom_glue.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: PSP: " fmt "\n", ##__VA_ARGS__)

enum {
	kMP0 = 0x16000,			/* MP0_BASE__INST0_SEG0 */
	kC2PMSG35 = kMP0 + 0x63,	/* the bootloader's command and status */
	kC2PMSG36 = kMP0 + 0x64,	/* the firmware buffer, in MB */
	kC2PMSG64 = kMP0 + 0x80,	/* the ring's control */
	kC2PMSG67 = kMP0 + 0x83,	/* the ring's write pointer, in dwords */
	kC2PMSG69 = kMP0 + 0x85, kC2PMSG70 = kMP0 + 0x86, kC2PMSG71 = kMP0 + 0x87,
	kC2PMSG81 = kMP0 + 0x91,	/* the secure OS's sign of life */
	kBLLoadSysDrv = 0x10000, kBLLoadSOS = 0x20000, kBLLoadKeyDatabase = 0x80000,
	kBLLoadSPL = 0x10000000, kBLTrainMemory = 0x100000,	/* PSP_BL__DRAM_LONG_TRAIN */
	/* amdgpu_psp.h: the PSP's data at the end of VRAM, and what training
	 * writes over at its start. */
	kTrainedFromEnd = 0x8000, kTrainedSign = 0x54534942, kRuntimeFromEnd = 0x100000,
	kRuntimeCookie = 0x0ed5, kRuntimeEntries = 0x40, kRuntimeBootConfig = 5, kTwoStageTraining = 2,
	kTrainingOverwrites = 32 << 20,
	kTwoStageCapability = 0x400,	/* ATOM_FIRMWARE_CAP_ENABLE_2STAGE_BIST_TRAINING */
	kVRAMMegabytes = 0xD20 + 0xC3,	/* RCC_DEV0_EPF0_RCC_CONFIG_MEMSIZE */
	kRingTypeKM = 2,
	kCmdSetupTMR = 0x5, kCmdLoadIPFW = 0x6, kCmdLoadTOC = 0x20,
	kFWTypeSMU = 18,
	/* VRAM for the PSP: past both framebuffers, in the CPU's window. */
	kPSPRegionOffset = 128 << 20,
};

static uint64_t
nowNs(void)
{
	uint64_t ns;

	absolutetime_to_nanoseconds(mach_absolute_time(), &ns);
	return ns;
}

/* A register's bits at a value, polled for up to ms (amdgpu's psp_wait_for). */
bool
MinkarAMDGPU::pspWait(uint32_t reg, uint32_t value, uint32_t mask, unsigned ms)
{
	uint64_t end = nowNs() + (uint64_t)ms * 1000000;

	do {
		if ((readReg(reg) & mask) == value)
			return true;
		IODelay(100);
	} while (nowNs() < end);
	return false;
}

bool
MinkarAMDGPU::pspSOSAlive()
{
	return readReg(kC2PMSG81) != 0;
}

/* One part to the bootloader: once it is ready, the part in the firmware
 * buffer, its address (in MB) and the command; then ready again. */
bool
MinkarAMDGPU::pspLoadPart(const uint8_t *data, uint32_t bytes, uint32_t command, const char *name)
{
	if (pspSOSAlive())
		return true;
	if (!pspWait(kC2PMSG35, 0x80000000, 0x80000000, 1000)) {
		LOG("%s: the bootloader is not ready (0x%08x)", name, readReg(kC2PMSG35));
		return false;
	}
	volatile uint32_t *fw = (volatile uint32_t *)(fPSPMap->getVirtualAddress() + AMD_PSP_FW_OFFSET);
	for (uint32_t i = 0; i < AMD_PSP_FW_BYTES / 4; i++) {
		uint32_t w = 0;
		for (uint32_t k = 0; k < 4 && 4 * i + k < bytes; k++)
			w |= (uint32_t)data[4 * i + k] << (8 * k);
		fw[i] = w;
	}
	OSSynchronizeIO();
	(void)readReg(kC2PMSG35);
	writeReg(kC2PMSG36, (uint32_t)(gpuAddress(fPSPOffset + AMD_PSP_FW_OFFSET) >> 20));
	writeReg(kC2PMSG35, command);
	if (command == kBLLoadSOS) {
		/* The secure OS signs its life (amdgpu: the register changes). */
		IOSleep(30);
		for (int i = 0; i < 2000 && !pspSOSAlive(); i++)
			IOSleep(1);
		LOG("%s: %u bytes; secure OS %s (0x%08x)", name, bytes,
		    pspSOSAlive() ? "alive" : "silent", readReg(kC2PMSG81));
		return pspSOSAlive();
	}
	bool ready = pspWait(kC2PMSG35, 0x80000000, 0x80000000, 1000);
	LOG("%s: %u bytes; bootloader %s (0x%08x)", name, bytes, ready ? "ready" : "busy",
	    readReg(kC2PMSG35));
	return ready;
}

/*
 * The second stage of the GDDR6's training, when the VBIOS asks for it: the
 * VBIOS leaves the memory trained for the clock it starts with, and the
 * PSP's bootloader does the others, before the secure OS
 * (psp_v11_0_memory_training, PSP_MEM_TRAIN_COLD_BOOT). It writes over the
 * start of VRAM, the picture's, which is kept and put back. False when it
 * was needed and failed.
 */
bool
MinkarAMDGPU::pspTrainMemory()
{
	uint16_t size, offset;
	uint8_t frev, crev;
	uint32_t w[4] = {};

	if (fAtom == NULL || !minkar_atom_data_header(fAtom, AMD_ATOM_DATA_FIRMWAREINFO, &size, &frev, &crev, &offset) ||
	    frev != 3 || size < 88) {
		LOG("memory training: the VBIOS does not say");
		return true;
	}
	uint32_t capability, kept = 0;
	memcpy(&capability, minkar_atom_bios(fAtom) + offset + 16, 4);
	if (crev >= 4)
		memcpy(&kept, minkar_atom_bios(fAtom) + offset + 84, 4);	/* KB, v3.4 on */
	bool asked = (capability & kTwoStageCapability) != 0;
	uint64_t vram = (uint64_t)readReg(kVRAMMegabytes) << 20;
	if (vram < 1ULL << 30 || vram > 64ULL << 30 || kept == 0 || kept > 256 << 10) {
		LOG("memory training: VRAM %llu MB, %u KB kept: not done", (unsigned long long)(vram >> 20), kept);
		return true;
	}
	/* The PSP's runtime database, when there is one, has the last word. */
	MinkarAMDVRAMAccess(&fRegs, vram - kRuntimeFromEnd, w, 1, false);
	bool database = (w[0] & 0xffff) == kRuntimeCookie, says = false;
	if (database) {
		uint32_t config = 0, e[2], count = 0;
		MinkarAMDVRAMAccess(&fRegs, vram - kRuntimeFromEnd + 4, &count, 1, false);
		count &= 0xffff;
		for (uint32_t i = 0; i < count && count < kRuntimeEntries; i++) {
			MinkarAMDVRAMAccess(&fRegs, vram - kRuntimeFromEnd + 8 + 8 * i, e, 2, false);
			if (e[0] == kRuntimeBootConfig && (e[1] >> 16) >= 4) {
				MinkarAMDVRAMAccess(&fRegs, vram - kRuntimeFromEnd + (e[1] & 0xfffc), &config, 1, false);
				says = true;
				break;
			}
		}
		if (says)
			asked = asked && (config & kTwoStageTraining) != 0;
		LOG("memory training: the runtime database has %u entries, boot configuration %s 0x%x", count,
		    says ? "said" : "not said", config);
	}
	LOG("memory training: VBIOS capability 0x%08x, database %s: %s", capability, database ? "found" : "none",
	    asked ? "needed" : "not needed");
	if (!asked) {
		fMemoryTrained = true;
		return true;
	}
	if (!pspWait(kC2PMSG35, 0x80000000, 0x80000000, 1000)) {
		LOG("memory training: the bootloader is not ready (0x%08x)", readReg(kC2PMSG35));
		return false;
	}

	/* The display stopped meanwhile, by the one that lights it. */
	IOReturn err = kIOReturnNotFound;
	OSIterator *it = fPCI->getClientIterator();
	OSObject *o;
	while (err == kIOReturnNotFound && it != NULL && (o = it->getNextObject()) != NULL) {
		MinkarAMDFramebuffer *f = OSDynamicCast(MinkarAMDFramebuffer, o);
		if (f != NULL)
			err = f->trainWithDisplayStopped(this, vram, kept);
	}
	OSSafeReleaseNULL(it);
	if (err == kIOReturnNotFound)
		err = pspTrainNow(vram, kept) ? kIOReturnSuccess : kIOReturnIOError;
	setProperty("MinkarMemoryTrained", fMemoryTrained);
	return err != kIOReturnIOError;		/* not done: the memory's clock stays */
}

/* The training itself. What the display shows is kept; vram is VRAM's
 * size, kept what the VBIOS keeps at its end, in KB. */
bool
MinkarAMDGPU::pspTrainNow(uint64_t vram, uint32_t kept)
{
	uint32_t w[4] = {};
	struct { IOMemoryMap *map; uint64_t *copy; IOByteCount bytes; } shown[DCN302_PIPES] = {};
	uint64_t base = (uint64_t)(readReg(dcn302_DCN_VM_FB_LOCATION_BASE) &
	    DCN302_DCN_VM_FB_LOCATION_BASE__FB_BASE_MASK) << 24;
	bool ready = fWindow != NULL;
	uint64_t t0 = nowNs();
	for (unsigned p = 0; p < DCN302_PIPES && ready; p++) {
		uint64_t at = readReg(dcn302_HUBPREQ_DCSURF_PRIMARY_SURFACE_ADDRESS[p]) |
		    (uint64_t)(readReg(dcn302_HUBPREQ_DCSURF_PRIMARY_SURFACE_ADDRESS_HIGH[p]) & 0xFFFF) << 32;
		uint32_t pitch = (readReg(dcn302_HUBPREQ_DCSURF_SURFACE_PITCH[p]) &
		    DCN302_HUBPREQ_DCSURF_SURFACE_PITCH__PITCH_MASK) + 1;
		uint32_t rows = readReg(dcn302_HUBP_DCSURF_PRI_VIEWPORT_DIMENSION[p]) >> 16 & 0x3fff;
		IOByteCount bytes = ((IOByteCount)pitch * 4 * rows + 4095) & ~(IOByteCount)4095;
		if (at >= base && at - base < kTrainingOverwrites && bytes != 0) {
			if (at - base + bytes > fWindow->getLength()) {
				ready = false;
				break;
			}
			IODeviceMemory *range = IODeviceMemory::withSubRange(fWindow, at - base, bytes);
			shown[p].map = range != NULL ? range->map(kIOMapWriteCombineCache) : NULL;
			OSSafeReleaseNULL(range);
			shown[p].copy = (uint64_t *)IOMalloc(bytes);
			shown[p].bytes = bytes;
			ready = shown[p].map != NULL && shown[p].copy != NULL;
			if (!ready)
				break;
			volatile uint64_t *from = (volatile uint64_t *)shown[p].map->getVirtualAddress();
			for (IOByteCount i = 0; i < bytes / 8; i++)
				shown[p].copy[i] = from[i];
		}
	}
	bool good = false;
	if (ready) {
		uint64_t t1 = nowNs();
		/* Where the CPU's data for it would be: under what the VBIOS
		 * keeps, 1 MB aligned (amdgpu_ttm_training_data_block_init). */
		writeReg(kC2PMSG36, (uint32_t)((vram - ((uint64_t)kept << 10) - 1) >> 20));
		writeReg(kC2PMSG35, kBLTrainMemory);
		good = pspWait(kC2PMSG35, 0x80000000, 0x80000000, 3000);
		uint64_t t2 = nowNs();
		for (unsigned p = 0; p < DCN302_PIPES; p++) {
			if (good && shown[p].map != NULL) {
				volatile uint64_t *to = (volatile uint64_t *)shown[p].map->getVirtualAddress();
				for (IOByteCount i = 0; i < shown[p].bytes / 8; i++)
					to[i] = shown[p].copy[i];
				OSSynchronizeIO();
			}
		}
		MinkarAMDVRAMAccess(&fRegs, vram - kTrainedFromEnd, w, 4, false);
		LOG("memory training: %s (0x%08x) in %llu ms, the picture kept in %llu ms and back in %llu ms; "
		    "its data 0x%08x 0x%08x 0x%08x 0x%08x", good ? "done" : "FAILED", readReg(kC2PMSG35),
		    (unsigned long long)(t2 - t1) / 1000000, (unsigned long long)(t1 - t0) / 1000000,
		    (unsigned long long)(nowNs() - t2) / 1000000, w[0], w[1], w[2], w[3]);
	} else
		LOG("memory training: the picture cannot be kept");
	for (unsigned p = 0; p < DCN302_PIPES; p++) {
		if (shown[p].copy != NULL)
			IOFree(shown[p].copy, shown[p].bytes);
		OSSafeReleaseNULL(shown[p].map);
	}
	fMemoryTrained = good && w[0] == kTrainedSign;
	return good;
}

/* Step 1: the secure OS up, from amdgpu/<chip>_sos.bin. */
IOReturn
MinkarAMDGPU::pspStartSOS()
{
	uint8_t *file = NULL;
	size_t bytes = 0;
	struct amd_psp_sos parts;

	if (fPSPMap == NULL)
		return kIOReturnNoResources;
	if (pspSOSAlive()) {
		LOG("the secure OS is already alive (0x%08x)", readReg(kC2PMSG81));
		return kIOReturnSuccess;
	}
	/* With the SMU in amdgpu's order, whose memory clock needs it. */
	if (smuInOrder() && !pspTrainMemory())
		return kIOReturnIOError;
	if (!MinkarAMDReadFirmware("dimgrey_cavefish_sos.bin", &file, &bytes))
		return kIOReturnNotReady;
	IOReturn err = kIOReturnIOError;
	if (amd_psp_parse_sos(file, bytes, &parts) != 0) {
		LOG("the sos file is not one it reads");
		err = kIOReturnUnsupported;
	} else if ((parts.kdb.bytes == 0 || pspLoadPart(file + parts.kdb.offset, parts.kdb.bytes,
	    kBLLoadKeyDatabase, "key database")) &&
	    (parts.spl.bytes == 0 || pspLoadPart(file + parts.spl.offset, parts.spl.bytes,
	    kBLLoadSPL, "SPL table")) &&
	    pspLoadPart(file + parts.sys.offset, parts.sys.bytes, kBLLoadSysDrv, "system driver") &&
	    pspLoadPart(file + parts.sos.offset, parts.sos.bytes, kBLLoadSOS, "secure OS")) {
		err = kIOReturnSuccess;
		LOG("the secure OS is up: version 0x%08x", parts.version);
	}
	setProperty("MinkarPSPSecureOS", readReg(kC2PMSG81), 32);
	MinkarAMDFreeFirmware(file, bytes);
	return err;
}

/* The region's words, by byte offset. */
volatile uint32_t *
MinkarAMDGPU::pspWords(uint32_t offset)
{
	return (volatile uint32_t *)(fPSPMap->getVirtualAddress() + offset);
}

static void
copyWords(volatile uint32_t *to, const uint8_t *data, uint32_t bytes, uint32_t clear)
{
	for (uint32_t i = 0; i < clear / 4; i++) {
		uint32_t w = 0;
		for (uint32_t k = 0; k < 4 && 4 * i + k < bytes; k++)
			w |= (uint32_t)data[4 * i + k] << (8 * k);
		to[i] = w;
	}
}

/* The kernel mode ring (psp_v11_0_ring_create): its address and size,
 * then the command, answered in bit 31 with no error. */
bool
MinkarAMDGPU::pspCreateRing()
{
	if (!pspWait(kC2PMSG64, 0x80000000, 0x80000000, 1000)) {
		LOG("the secure OS is not ready for a ring (0x%08x)", readReg(kC2PMSG64));
		return false;
	}
	volatile uint32_t *ring = pspWords(AMD_PSP_RING_OFFSET);
	for (uint32_t i = 0; i < (AMD_PSP_RING_BYTES + 8192) / 4; i++)	/* ring, fence, command */
		ring[i] = 0;
	uint64_t at = gpuAddress(fPSPOffset + AMD_PSP_RING_OFFSET);
	writeReg(kC2PMSG69, (uint32_t)at);
	writeReg(kC2PMSG70, (uint32_t)(at >> 32));
	writeReg(kC2PMSG71, AMD_PSP_RING_BYTES);
	writeReg(kC2PMSG64, kRingTypeKM << 16);
	IOSleep(20);
	bool ok = pspWait(kC2PMSG64, 0x80000000, 0x8000FFFF, 2000);
	LOG("ring at 0x%llx: %s (0x%08x)", (unsigned long long)at, ok ? "created" : "refused",
	    readReg(kC2PMSG64));
	fPSPFence = 0;
	return ok;
}

/* A command (psp_cmd_submit_buf, psp_ring_cmd_submit): the 1 KB command
 * buffer, a frame at the write pointer, the pointer moved, the fence
 * waited for. Its response's status, or -1 when the fence never came;
 * reply: the response's first five words. */
int64_t
MinkarAMDGPU::pspCommand(uint32_t id, const uint32_t *args, unsigned words, uint32_t reply[5])
{
	volatile uint32_t *cmd = pspWords(AMD_PSP_CMD_OFFSET);
	volatile uint32_t *fence = pspWords(AMD_PSP_FENCE_OFFSET);
	for (uint32_t i = 0; i < AMD_PSP_CMD_BYTES / 4; i++)
		cmd[i] = 0;
	cmd[2] = id;				/* +8 */
	for (unsigned i = 0; i < words; i++)
		cmd[7 + i] = args[i];		/* +28: the command's own words */

	uint32_t wptr = readReg(kC2PMSG67), ringDwords = AMD_PSP_RING_BYTES / 4;
	volatile uint32_t *frame = pspWords(AMD_PSP_RING_OFFSET + (wptr % ringDwords) * 4);
	for (unsigned i = 0; i < 16; i++)
		frame[i] = 0;
	uint64_t cmdAt = gpuAddress(fPSPOffset + AMD_PSP_CMD_OFFSET);
	uint64_t fenceAt = gpuAddress(fPSPOffset + AMD_PSP_FENCE_OFFSET);
	uint32_t value = ++fPSPFence;
	frame[0] = (uint32_t)cmdAt;
	frame[1] = (uint32_t)(cmdAt >> 32);
	frame[3] = (uint32_t)fenceAt;
	frame[4] = (uint32_t)(fenceAt >> 32);
	frame[5] = value;
	OSSynchronizeIO();
	(void)readReg(kC2PMSG67);
	writeReg(kC2PMSG67, (wptr + 16) % ringDwords);

	for (int i = 0; i < 20000 && *fence != value; i++)
		IODelay(100);
	if (*fence != value) {
		LOG("command 0x%x: no fence (0x%x), write pointer %u", id, *fence, readReg(kC2PMSG67));
		return -1;
	}
	for (unsigned i = 0; reply != NULL && i < 5; i++)
		reply[i] = cmd[216 + i];	/* +864: the response */
	return cmd[216];
}

/* Step 2: the ring, then the trusted memory region at the size the TOC
 * asks (psp_tmr_init, psp_tmr_load). */
IOReturn
MinkarAMDGPU::pspStartRing()
{
	uint8_t *file = NULL;
	size_t bytes = 0;
	struct amd_psp_sos parts;
	uint32_t reply[5], tmrBytes = 4 << 20;

	if (!pspSOSAlive())
		return kIOReturnNotReady;
	if (!pspCreateRing())
		return kIOReturnIOError;
	if (MinkarAMDReadFirmware("dimgrey_cavefish_sos.bin", &file, &bytes) &&
	    amd_psp_parse_sos(file, bytes, &parts) == 0 && parts.toc.bytes != 0) {
		copyWords(pspWords(AMD_PSP_FW_OFFSET), file + parts.toc.offset, parts.toc.bytes,
		    AMD_PSP_FW_BYTES);
		uint64_t at = gpuAddress(fPSPOffset + AMD_PSP_FW_OFFSET);
		uint32_t args[3] = { (uint32_t)at, (uint32_t)(at >> 32), parts.toc.bytes };
		int64_t status = pspCommand(kCmdLoadTOC, args, 3, reply);
		LOG("LOAD_TOC: status 0x%llx, TMR %u bytes", (long long)status, reply[4]);
		if (status == 0 && reply[4] != 0)
			tmrBytes = reply[4];
	}
	MinkarAMDFreeFirmware(file, bytes);
	if (tmrBytes > AMD_PSP_TMR_BYTES) {
		LOG("the TMR wants %u bytes, more than the region's", tmrBytes);
		return kIOReturnNoSpace;
	}
	uint64_t tmr = gpuAddress(fPSPOffset + AMD_PSP_TMR_OFFSET);
	uint64_t physical = fPSPOffset + AMD_PSP_TMR_OFFSET;	/* its offset in VRAM */
	uint32_t args[6] = { (uint32_t)tmr, (uint32_t)(tmr >> 32), tmrBytes, 0x2 /* virt_phy_addr */,
	    (uint32_t)physical, (uint32_t)(physical >> 32) };
	int64_t status = pspCommand(kCmdSetupTMR, args, 6, reply);
	LOG("SETUP_TMR at 0x%llx, %u bytes: status 0x%llx", (unsigned long long)tmr, tmrBytes,
	    (long long)status);
	setProperty("MinkarPSPTMRBytes", tmrBytes, 32);
	return status == 0 ? kIOReturnSuccess : kIOReturnIOError;
}

/* Step 3: the SMU's firmware loaded (psp_load_smu_fw): its code, from
 * amdgpu/<chip>_smc.bin, in VRAM, and LOAD_IP_FW of type SMU. */
IOReturn
MinkarAMDGPU::pspLoadSMU()
{
	uint8_t *file = NULL;
	size_t bytes = 0;
	uint32_t reply[5];

	if (!MinkarAMDReadFirmware("dimgrey_cavefish_smc.bin", &file, &bytes))
		return kIOReturnNotReady;
	/* common_firmware_header: ucode_size_bytes at +20, its offset at +24. */
	uint32_t size = bytes >= 32 ? (uint32_t)(file[20] | file[21] << 8 | file[22] << 16 | (uint32_t)file[23] << 24) : 0;
	uint32_t offset = bytes >= 32 ? (uint32_t)(file[24] | file[25] << 8 | file[26] << 16 | (uint32_t)file[27] << 24) : 0;
	IOReturn err = kIOReturnUnsupported;
	if (size != 0 && (uint64_t)offset + size <= bytes && size <= AMD_PSP_IP_FW_BYTES) {
		copyWords(pspWords(AMD_PSP_IP_FW_OFFSET), file + offset, size, (size + 4095) & ~4095U);
		uint64_t at = gpuAddress(fPSPOffset + AMD_PSP_IP_FW_OFFSET);
		uint32_t args[4] = { (uint32_t)at, (uint32_t)(at >> 32), size, kFWTypeSMU };
		int64_t status = pspCommand(kCmdLoadIPFW, args, 4, reply);
		LOG("LOAD_IP_FW SMU: %u bytes, status 0x%llx, at 0x%x%08x in the TMR", size,
		    (long long)status, reply[3], reply[2]);
		err = status == 0 ? kIOReturnSuccess : kIOReturnIOError;
	}
	MinkarAMDFreeFirmware(file, bytes);
	return err;
}

/* A message to the SMU on one of its mailboxes (smu_cmn.c): the last
 * one answered, the response cleared, the argument and the message
 * written, the response waited for. The response (1 OK; 0 no answer);
 * the argument read back. */
uint32_t
MinkarAMDGPU::smuMessage(uint32_t box, uint32_t message, uint32_t argument, uint32_t *reply)
{
	static const struct { uint32_t msg, arg, resp; } boxes[2] = {
		{ 0x16282, 0x16292, 0x1629a },	/* MP1 C2PMSG_66/82/90: the driver's */
		{ 0x1628a, 0x16273, 0x16274 },	/* C2PMSG_74/51/52: the display's (DAL) */
	};
	const auto &b = boxes[box & 1];
	if (fSMULock == NULL)
		return 0;
	IOLockLock(fSMULock);
	/* The last message done (up to 2 s, amdgpu's wait), then this one
	 * (up to 5 s: the DC calibration takes its time). */
	for (int i = 0; i < 2000 && readReg(b.resp) == 0; i++)
		IODelay(1000);
	writeReg(b.resp, 0);
	writeReg(b.arg, argument);
	writeReg(b.msg, message);
	uint32_t result = 0;
	for (int i = 0; i < 5000 && (result = readReg(b.resp)) == 0; i++)
		IODelay(1000);
	if (reply != NULL)
		*reply = readReg(b.arg);
	IOLockUnlock(fSMULock);
	return result;
}

/* Step 4: whether the SMU answers, on each mailbox (GetSmuVersion, 0x2). */
IOReturn
MinkarAMDGPU::smuProbe()
{
	uint32_t version = 0, dal = 0;
	uint32_t r = smuMessage(0, 0x2, 0, &version);
	LOG("SMU: GetSmuVersion: response 0x%x, version 0x%08x", r, version);
	uint32_t rd = smuMessage(1, 0x2, 0, &dal);
	LOG("SMU (display mailbox): GetSmuVersion: response 0x%x, version 0x%08x", rd, dal);
	setProperty("MinkarSMUVersion", version, 32);
	return r == 1 ? kIOReturnSuccess : kIOReturnNotResponding;
}

/*
 * Step 5: the SMU set up as amdgpu's smu_smc_hw_setup does for SMU 11.0.7
 * (sienna_cichlid_ppt.c, smu_v11_0.c): the driver table's place in VRAM,
 * the power play table (the VBIOS's powerplayinfo, its board part from
 * smc_dpm_info) passed through it, the features allowed, and all of
 * them enabled. The features: amdgpu's that need no
 * other block, and the SOC and display clocks' DPM; the protections and
 * the engine's and memory's clocks are allowed, and left off for
 * MinkarAMDNVClocks.cpp, as EnableAllSmuFeatures never answers with them
 * and no RLC firmware. Not GFXOFF, the D-states, BACO or power gating.
 */
enum {
	kSMUGetDriverIfVersion = 0x3, kSMUSetAllowedFeaturesMaskLow = 0x4,
	kSMUSetAllowedFeaturesMaskHigh = 0x5, kSMUEnableAllSmuFeatures = 0x6,
	kSMUSetDriverDramAddrHigh = 0xE, kSMUSetDriverDramAddrLow = 0xF,
	kSMUTransferTableDram2Smu = 0x13, kSMUSetWorkloadMask = 0x22, kSMURunDcBtc = 0x36,
	kSMUEnableSmuFeaturesLow = 0x8, kSMUGetRunningSmuFeaturesLow = 0xC,
	kSMUGetRunningSmuFeaturesHigh = 0xD,
	kSMUEnabledNow = (1U << 5) | (1U << 8),	/* DPM_SOCCLK, DPM_DCEFCLK */
	kTablePPTable = 0, kTableWatermarks = 1,
};

static const uint64_t kSMUFeatures =
    (1ULL << 0) |	/* DPM_PREFETCHER */
    (1ULL << 4) |	/* DPM_FCLK */
    (1ULL << 5) |	/* DPM_SOCCLK */
    (1ULL << 6) |	/* DPM_MP0CLK */
    (1ULL << 7) |	/* DPM_LINK */
    (1ULL << 8) |	/* DPM_DCEFCLK: the display's clocks */
    (1ULL << 13) |	/* DS_SOCCLK */
    (1ULL << 14) |	/* DS_FCLK */
    (1ULL << 16) |	/* DS_DCEFCLK */
    (1ULL << 31) |	/* FW_CTF */
    (1ULL << 32) |	/* FAN_CONTROL */
    (1ULL << 33) |	/* THERMAL */
    (1ULL << 44) |	/* RSMU_SMN_CG */
    MINKAR_SMU_PROTECTIONS | MINKAR_SMU_FAN_CONTROL | MINKAR_SMU_ENGINE_CLOCK | MINKAR_SMU_MEMORY_CLOCK;	/* off until their steps */

bool
MinkarAMDGPU::smuSend(uint32_t message, uint32_t argument, uint32_t *reply, const char *name)
{
	uint32_t r = smuMessage(0, message, argument, reply);
	if (r != 1)
		LOG("SMU: %s (0x%08x): response 0x%x", name, argument, r);
	return r == 1;
}

/* The features the SMU may turn on: all of ours but those of without. */
bool
MinkarAMDGPU::smuAllow(uint64_t without)
{
	uint64_t mask = kSMUFeatures & ~without;

	return smuSend(kSMUSetAllowedFeaturesMaskLow, (uint32_t)mask, NULL, "SetAllowedFeaturesMaskLow") &&
	    smuSend(kSMUSetAllowedFeaturesMaskHigh, (uint32_t)(mask >> 32), NULL, "SetAllowedFeaturesMaskHigh");
}

/* The card's power play table, from its VBIOS, given to the SMU. */
IOReturn
MinkarAMDGPU::smuGiveTable()
{
	uint32_t version = 0;
	uint16_t size, offset, dpmSize, dpmOffset;
	uint8_t frev, crev;

	if (fAtom == NULL)
		return kIOReturnNotReady;
	if (!smuSend(kSMUGetDriverIfVersion, 0, &version, "GetDriverIfVersion"))
		return kIOReturnNotResponding;
	LOG("SMU: driver interface version 0x%x (amdgpu's 0x%x)", version, AMD_SMU11_DRIVER_IF_VERSION);

	/* The power play table from the VBIOS. */
	if (!minkar_atom_data_header(fAtom, AMD_ATOM_DATA_POWERPLAYINFO, &size, &frev, &crev, &offset) ||
	    size < AMD_SMU11_PPTABLE_IN_POWERPLAY + AMD_SMU11_PPTABLE_BYTES ||
	    !minkar_atom_data_header(fAtom, AMD_ATOM_DATA_SMC_DPM_INFO, &dpmSize, &frev, &crev, &dpmOffset) ||
	    dpmSize < AMD_SMU11_DPM_INFO_BOARD_OFFSET + AMD_SMU11_BOARD_BYTES) {
		LOG("SMU: no power play table in the VBIOS (%u bytes)", size);
		return kIOReturnUnsupported;
	}
	const uint8_t *bios = minkar_atom_bios(fAtom);
	uint8_t table[AMD_SMU11_PPTABLE_BYTES];
	bcopy(bios + offset + AMD_SMU11_PPTABLE_IN_POWERPLAY, table, sizeof(table));
	bcopy(bios + dpmOffset + AMD_SMU11_DPM_INFO_BOARD_OFFSET, table + AMD_SMU11_BOARD_OFFSET,
	    AMD_SMU11_BOARD_BYTES);
	memcpy(&fLeastMemoryMHz, table + AMD_SMU11_UCLK_TABLE_OFFSET, sizeof(fLeastMemoryMHz));
	/* PPTable_t's fan: FanStopTemp, FanStartTemp, FanPwmMin, FanMaximumRpm,
	 * FanZeroRpmEnable. */
	uint16_t fan[4];
	memcpy(&fan[0], table + 988, 4);
	memcpy(&fan[2], table + 1012, 2);
	memcpy(&fan[3], table + 1018, 2);
	LOG("SMU: the table's fan: still under %u C, on from %u C, least %u%%, most %u rpm, still at rest: %u",
	    fan[0], fan[1], fan[2], fan[3], table[1030]);
	/* A fan that never stops: that the SMU moves it is seen before any
	 * clock is raised, not in a hot card. */
	if (smuInOrder())
		table[1030] = 0;
	copyWords(pspWords(AMD_PSP_SMU_TABLE_OFFSET), table, sizeof(table), AMD_PSP_SMU_TABLE_BYTES);
	OSSynchronizeIO();

	uint64_t at = gpuAddress(fPSPOffset + AMD_PSP_SMU_TABLE_OFFSET);
	if (!smuSend(kSMUSetDriverDramAddrHigh, (uint32_t)(at >> 32), NULL, "SetDriverDramAddrHigh") ||
	    !smuSend(kSMUSetDriverDramAddrLow, (uint32_t)at, NULL, "SetDriverDramAddrLow") ||
	    !smuSend(kSMUTransferTableDram2Smu, kTablePPTable, NULL, "TransferTableDram2Smu"))
		return kIOReturnIOError;
	LOG("SMU: power play table given (%u bytes, VBIOS table %u bytes)", (unsigned)sizeof(table), size);
	return kIOReturnSuccess;
}

IOReturn
MinkarAMDGPU::smuSetUp()
{
	IOReturn err = smuGiveTable();

	if (err != kIOReturnSuccess)
		return err;
	/* RunDcBtc, the graphics block's calibration, waits for that block
	 * (smuCalibrateGraphics): without the RLC's firmware it never answers. */
	if (!smuAllow(0))
		return kIOReturnIOError;
	uint32_t running = 0;
	smuSend(kSMUGetRunningSmuFeaturesLow, 0, &running, "GetRunningSmuFeaturesLow");
	LOG("SMU: features running 0x%08x", running);
	/* Enabled one by one, the SOC's and the display's clocks: with every
	 * allowed feature, EnableAllSmuFeatures never answers while the
	 * graphics block has no firmware (smuSetUpWhole). */
	if (!smuSend(kSMUEnableSmuFeaturesLow, kSMUEnabledNow, NULL, "EnableSmuFeaturesLow"))
		return kIOReturnIOError;
	smuSend(kSMUGetRunningSmuFeaturesLow, 0, &running, "GetRunningSmuFeaturesLow");
	LOG("SMU: features running 0x%08x", running);
	setProperty("MinkarSMUFeatures", running, 32);
	return (running & kSMUEnabledNow) == kSMUEnabledNow ? kIOReturnSuccess : kIOReturnIOError;
}

/* The graphics block's voltage calibrated (sienna_cichlid_run_btc), once the
 * RLC has its firmware. Up to five seconds. */
bool
MinkarAMDGPU::smuCalibrateGraphics()
{
	bool done = smuSend(kSMURunDcBtc, 0, NULL, "RunDcBtc");
	LOG("SMU: the graphics block %s", done ? "calibrated" : "NOT calibrated");
	return done;
}

/*
 * Step 25, and at start with the graphics engine: the SMU set up in
 * amdgpu's order (smu_smc_hw_setup): the graphics block has its firmware,
 * the table is given, the block calibrated, the features allowed, and all
 * of them enabled in one message, the first that enables any. The engine's
 * and the memory's clocks and the fan's control are not allowed yet: they wait for
 * the SMU to say a temperature and a power of its own (smuFreeClock,
 * smuFanControl), which it does not with smuSetUp's order.
 */
IOReturn
MinkarAMDGPU::smuSetUpWhole()
{
	uint32_t low = 0, high = 0;

	if (!smuInOrder() || fSMUWhole || fNV != NULL || !coolingStart())
		return kIOReturnNotReady;
	IOReturn err = nvLoadGFXFirmware();
	if (err == kIOReturnSuccess)
		err = smuGiveTable();
	if (err != kIOReturnSuccess)
		return err;
	fSMUWhole = true;	/* once: an SMU that stopped halfway is not asked again */
	if (!smuCalibrateGraphics() ||
	    !smuAllow(MINKAR_SMU_ENGINE_CLOCK | MINKAR_SMU_MEMORY_CLOCK | MINKAR_SMU_FAN_CONTROL) ||
	    !smuSend(kSMUEnableAllSmuFeatures, 0, NULL, "EnableAllSmuFeatures"))
		return kIOReturnIOError;
	(void)smuSend(kSMUGetRunningSmuFeaturesLow, 0, &low, "GetRunningSmuFeaturesLow");
	(void)smuSend(kSMUGetRunningSmuFeaturesHigh, 0, &high, "GetRunningSmuFeaturesHigh");
	LOG("SMU: set up in amdgpu's order, features running 0x%08x%08x", high, low);
	setProperty("MinkarSMUFeatures", low, 32);
	IOSleep(1000);	/* its averages */
	err = smuMeasure(NULL);
	if (err != kIOReturnSuccess)
		return err;
	LOG("SMU: it %s a temperature and a power of its own", fSMUMeasures ? "has" : "does NOT have");
	return fSMUMeasures ? kIOReturnSuccess : kIOReturnNotReady;
}

/*
 * Step 26: the SMU told of the display, as amdgpu does (dcn3_init_clocks,
 * dcn3_update_clocks): which watermarks go with which clocks, that one
 * display is on, and the least clock its hub works with. Until then it
 * changes the memory's clock without waiting for a moment the picture can
 * spare, and the first lines after it are black. The least memory clock is
 * the table's: the SMU does not say it before that clock is let go.
 */
IOReturn
MinkarAMDGPU::smuTellDisplay()
{
	uint32_t w[AMD_SMU11_WATERMARK_WORDS];

	if (fPSPMap == NULL || !fSMUWhole || fLeastMemoryMHz == 0)
		return kIOReturnNotReady;
	amd_smu11_watermarks(w, fLeastMemoryMHz);
	volatile uint32_t *table = pspWords(AMD_PSP_SMU_TABLE_OFFSET);
	for (unsigned i = 0; i < AMD_SMU11_WATERMARK_WORDS; i++)
		table[i] = w[i];
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	if (!smuSend(kSMUTransferTableDram2Smu, kTableWatermarks, NULL, "TransferTableDram2Smu (watermarks)"))
		return kIOReturnIOError;
	LOG("SMU: the display's watermarks given, the memory's clock from %u MHz", fLeastMemoryMHz);
	IOReturn err = kIOReturnNotFound;
	OSIterator *it = fPCI->getClientIterator();
	OSObject *o;
	while (err == kIOReturnNotFound && it != NULL && (o = it->getNextObject()) != NULL) {
		MinkarAMDFramebuffer *f = OSDynamicCast(MinkarAMDFramebuffer, o);
		if (f != NULL)
			err = f->tellSMU();
	}
	OSSafeReleaseNULL(it);
	fDisplayTold = err == kIOReturnSuccess;
	return err;
}

/* "minkaramd_smu=2": the SMU waits for the steps by hand, 25 first. */
bool
MinkarAMDGPU::smuByHand()
{
	UInt32 order = 1;

	return PE_parse_boot_argn("minkaramd_smu", &order, sizeof(order)) && order == 2;
}

/* Whether the SMU is set up in amdgpu's order, which needs the graphics
 * block's firmware: by hand, or with the graphics engine on at start. If
 * not, smuSetUp, for the display alone. */
bool
MinkarAMDGPU::smuInOrder()
{
	return smuByHand() || graphicsAtStart();
}

/*
 * The steps by hand, at start and in their order: the SMU, the display it
 * must spare, the fan, the graphics engine, and then the engine's clock and
 * the memory's with the load. A clock that is not let go leaves the engine
 * on at the firmware's.
 */
IOReturn
MinkarAMDGPU::graphicsStartWhole()
{
	IOReturn err = smuSetUpWhole();

	setProperty("MinkarSMUReady", err == kIOReturnSuccess);
	if (err != kIOReturnSuccess)
		return err;
	IOReturn told = smuTellDisplay();
	if (told != kIOReturnSuccess)
		LOG("SMU: not told of a display (0x%x): the memory's clock stays", told);
	displaysReady();
	IOReturn fan = smuFanControl();
	err = nvEngineStart();
	if (err == kIOReturnSuccess)
		err = nvGraphicsStart();
	if (err != kIOReturnSuccess || fan != kIOReturnSuccess)
		return err;
	IOReturn gating = nvGating(true);	/* without it all works the same, hotter */
	if (gating != kIOReturnSuccess)
		LOG("the idle parts' clocks stay on (0x%x)", gating);
	IOReturn engine = smuFreeClock(MINKAR_SMU_ENGINE_CLOCK, "the engine's clock");
	IOReturn memory = engine != kIOReturnSuccess ? engine :
	    smuFreeClock(MINKAR_SMU_MEMORY_CLOCK, "the memory's and the fabric's clocks");
	LOG("the clocks with the load: the engine's 0x%x, the memory's 0x%x", engine, memory);
	/* amdgpu's own choice of how they follow it: the profile of the whole
	 * screen's 3D (smu_sw_init, WORKLOAD_PPLIB_FULL_SCREEN_3D_BIT). Without
	 * it short and broken work finds the clocks low. */
	if (engine == kIOReturnSuccess && memory == kIOReturnSuccess)
		LOG("the clocks' profile, 3D: %s", smuSend(kSMUSetWorkloadMask, 1U << 1, NULL, "SetWorkloadMask") ?
		    "set" : "NOT set");
	return kIOReturnSuccess;
}

/* The display drivers told that the SMU sets their clocks. */
void
MinkarAMDGPU::displaysReady()
{
	OSIterator *it = fPCI->getClientIterator();
	OSObject *o;

	while (it != NULL && (o = it->getNextObject()) != NULL) {
		MinkarAMDFramebuffer *f = OSDynamicCast(MinkarAMDFramebuffer, o);
		if (f != NULL)
			f->displayClocksReady();
	}
	OSSafeReleaseNULL(it);
}

/* The PSP's region of VRAM, mapped. */
bool
MinkarAMDGPU::pspMap()
{
	if (fWindow == NULL)
		fWindow = MinkarAMDBARRange(fPCI, kIOPCIConfigBaseAddress0);
	if (fSMULock == NULL)
		fSMULock = IOLockAlloc();
	if (fSMULock == NULL || fWindow == NULL || kPSPRegionOffset + AMD_PSP_REGION_BYTES > fWindow->getLength())
		return false;
	fPSPOffset = kPSPRegionOffset;
	IODeviceMemory *range = IODeviceMemory::withSubRange(fWindow, fPSPOffset, AMD_PSP_REGION_BYTES);
	fPSPMap = range != NULL ? range->map(kIOMapInhibitCache) : NULL;
	OSSafeReleaseNULL(range);
	return fPSPMap != NULL;
}

/*
 * At start: once AMD's files can be read (the root file system up), the
 * PSP started, the SMU's firmware loaded and set up, and the display
 * driver told, which may then offer modes faster clocks carry. On a
 * thread of its own; a failure leaves the display as the firmware set
 * it. "minkaramd_psp=0" leaves the PSP alone.
 */
void
MinkarAMDGPU::pspStart()
{
	UInt32 enabled = 1;
	thread_t thread;

	PE_parse_boot_argn("minkaramd_psp", &enabled, sizeof(enabled));
	if (enabled == 0 || fPSPMap == NULL)
		return;
	retain();
	if (kernel_thread_start(&MinkarAMDGPU::pspThread, this, &thread) != KERN_SUCCESS) {
		release();
		return;
	}
	thread_deallocate(thread);
}

void
MinkarAMDGPU::pspThread(void *gpu, wait_result_t)
{
	MinkarAMDGPU *self = (MinkarAMDGPU *)gpu;
	uint8_t *file = NULL;
	size_t bytes = 0;
	int tries = 0;

	/* The root file system: up to two minutes. */
	while (!MinkarAMDReadFirmware("dimgrey_cavefish_sos.bin", &file, &bytes) && ++tries < 120)
		IOSleep(1000);
	if (file == NULL) {
		LOG("AMD's files cannot be read: the PSP is left alone");
		self->acceleratorStarted();
		self->release();
		return;
	}
	MinkarAMDFreeFirmware(file, bytes);
	IOReturn err = self->pspStartSOS();
	if (err == kIOReturnSuccess)
		err = self->pspStartRing();
	if (err == kIOReturnSuccess)
		err = self->pspLoadSMU();
	if (err == kIOReturnSuccess)
		err = self->smuProbe();
	if (err == kIOReturnSuccess && smuByHand()) {
		LOG("the SMU waits for step 25");
		self->setProperty("MinkarSMUReady", false);
	} else if (err == kIOReturnSuccess && graphicsAtStart()) {
		err = self->graphicsStartWhole();
		LOG("the graphics engine is %s at start (0x%x)", err == kIOReturnSuccess ? "on" : "not on", err);
	} else {
		if (err == kIOReturnSuccess)
			err = self->smuSetUp();
		self->setProperty("MinkarSMUReady", err == kIOReturnSuccess);
		LOG("%s (0x%x)", err == kIOReturnSuccess ? "the SMU is set up" : "the SMU is not set up", err);
		if (err == kIOReturnSuccess)
			self->displaysReady();
	}
	self->acceleratorStarted();
	self->release();
}

/* "minkaramd_gfx=1": the graphics engine on at start, without the steps
 * by hand (8, 12 and 14). Off until programs may use it. */
bool
MinkarAMDGPU::graphicsAtStart()
{
	UInt32 graphics = 0;

	return PE_parse_boot_argn("minkaramd_gfx", &graphics, sizeof(graphics)) && graphics != 0;
}

/* On or not, the window server waits for the engine no more. */
void
MinkarAMDGPU::acceleratorStarted()
{
	OSIterator *it = fPCI->getClientIterator();
	OSObject *o;

	while (it != NULL && (o = it->getNextObject()) != NULL) {
		MinkarAMDFramebuffer *f = OSDynamicCast(MinkarAMDFramebuffer, o);
		if (f != NULL)
			f->setProperty("MinkarAcceleratorStarting", false);
	}
	OSSafeReleaseNULL(it);
}

IOReturn
MinkarAMDGPU::setProperties(OSObject *properties)
{
	OSDictionary *d = OSDynamicCast(OSDictionary, properties);
	OSNumber *step = d != NULL ? OSDynamicCast(OSNumber, d->getObject("MinkarPSPStep")) : NULL;
	OSNumber *features = d != NULL ? OSDynamicCast(OSNumber, d->getObject("MinkarSMUEnable")) : NULL;

	OSBoolean *sensor = d != NULL ? OSDynamicCast(OSBoolean, d->getObject("MinkarReadSensor")) : NULL;

	if (step == NULL && features == NULL && sensor == NULL)
		return IOService::setProperties(properties);
	if (IOUserClient::clientHasPrivilege(current_task(), kIOClientPrivilegeAdministrator) != kIOReturnSuccess)
		return kIOReturnNotPrivileged;
	/* THM's CG_MULT_THERMAL_STATUS (high) and CG_TACH_STATUS (low), read,
	 * with a display or without one. */
	if (sensor != NULL) {
		if (!fNavi23)
			return kIOReturnUnsupported;
		setProperty("MinkarSensor", (uint64_t)readReg(0x16600 + 0x5f) << 32 | readReg(0x16600 + 0x6b), 64);
		return kIOReturnSuccess;
	}
	if (!fNavi23)
		return kIOReturnUnsupported;
	/* Other features of the SMU's allowed ones, to try them, with the
	 * clocks' conditions. */
	if (step == NULL)
		return smuFreeClock(features->unsigned64BitValue() & kSMUFeatures & ~MINKAR_SMU_FAN_CONTROL,
		    "the features asked for");
	switch (step->unsigned32BitValue()) {
	case 1:
		return pspStartSOS();
	case 2:
		return pspStartRing();
	case 3:
		return pspLoadSMU();
	case 4:
		return smuProbe();
	case 5:
		return smuInOrder() ? kIOReturnNotReady : smuSetUp();
	case 6:
		return nvHubTest(false);
	case 7:
		return nvHubTest(true);
	case 8:
		return nvLoadGFXFirmware();
	case 9:
		return nvCopyTest(false, false);
	case 10:
		return nvCopyTest(true, false);
	case 11:
		return nvCopyTest(false, true);
	case 12:
		return nvEngineStart();
	case 13:
		return nvCommandTest();
	case 14:
		return nvGraphicsTest();
	case 15:
		return nvGraphicsIsolationTest();
	case 16:
		return nvGraphicsHangTest();
	case 17:
		return smuShow();
	case 18:
		return smuProtect();
	case 19:
		return smuFreeClock(MINKAR_SMU_ENGINE_CLOCK, "the engine's clock");
	case 20:
		return smuFreeClock(MINKAR_SMU_MEMORY_CLOCK, "the memory's and the fabric's clocks");
	case 21:
		return smuFanControl();
	case 25:
		return smuSetUpWhole();
	case 26:
		return smuTellDisplay();
	default:
		return kIOReturnBadArgument;
	}
}
