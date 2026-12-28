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
 * Navi 23's clocks under its SMU (R5), as amdgpu's sienna_cichlid_ppt.c
 * and smu_v11_0.c (MIT) ask for them. Until now the graphics engine ran
 * at the clocks of the firmware. Steps by hand ("MinkarPSPStep",
 * administrators), the graphics engine on (14): what the SMU measures and
 * the clocks it allows (17), and the engine's clock let go with the
 * load (18). The protections go on first, and are seen on: the
 * temperatures' limits, the fan, the power's and the currents'.
 */

#include <IOKit/IOLib.h>
#include <libkern/c++/OSNumber.h>
#include "MinkarAMDGPU.h"
#include "MinkarAMDNV.h"
#include "amd_psp.h"
#include "amd_nv_gfx.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: clocks: " fmt "\n", ##__VA_ARGS__)

enum {
	kSMUSetAllowedFeaturesMaskLow = 0x4, kSMUSetAllowedFeaturesMaskHigh = 0x5,
	kSMUEnableSmuFeaturesLow = 0x8, kSMUEnableSmuFeaturesHigh = 0x9, kSMUDisableSmuFeaturesLow = 0xA,
	kSMUGetRunningSmuFeaturesLow = 0xC, kSMUGetRunningSmuFeaturesHigh = 0xD,
	kSMUTransferTableSmu2Dram = 0x12, kSMUGetMinDpmFreq = 0x1D, kSMUGetMaxDpmFreq = 0x1E,
	kTableMetrics = 5,
	/* SmuMetrics_V2_t (firmware 0x3B2300 and later), in bytes. */
	kMetricsBytes = 256, kMetricsClocks = 0, kMetricsActivity = 64, kMetricsPower = 72, kMetricsEdge = 74,
	kMetricsHotspot = 76, kMetricsMemory = 78, kMetricsFanPercent = 121, kMetricsFanSpeed = 122,
	kMetricsV2Firmware = 0x3B2300,
	kHotLimit = 90		/* no clock is let go from here, in degrees */
};

static const uint64_t kProtections =
    (1ULL << 24) |	/* PPT: the power's limit */
    (1ULL << 25) |	/* TDC: the currents' */
    (1ULL << 31) |	/* FW_CTF: off at the critical temperature */
    (1ULL << 32) |	/* FAN_CONTROL */
    (1ULL << 33);	/* THERMAL */
static const uint64_t kGraphicsClock = 1ULL << 1;	/* DPM_GFXCLK */
/* What smuSetUp allows, with these. */
static const uint64_t kAllowedNow = kProtections | kGraphicsClock |
    (1ULL << 0) | (1ULL << 4) | (1ULL << 5) | (1ULL << 6) | (1ULL << 7) | (1ULL << 8) | (1ULL << 13) |
    (1ULL << 14) | (1ULL << 16) | (1ULL << 42) /* APCC_DFLL: the engine clock's source */ | (1ULL << 44);

static const struct { uint32_t id; const char *name; } kClocks[] = {
	{ 0, "engine" }, { 1, "SOC" }, { 2, "memory" }, { 3, "fabric" }, { 8, "display" },
};

bool
MinkarAMDGPU::smuRunning(uint64_t *features)
{
	uint32_t low = 0, high = 0;

	if (!smuSend(kSMUGetRunningSmuFeaturesLow, 0, &low, "GetRunningSmuFeaturesLow") ||
	    !smuSend(kSMUGetRunningSmuFeaturesHigh, 0, &high, "GetRunningSmuFeaturesHigh"))
		return false;
	*features = (uint64_t)high << 32 | low;
	return true;
}

/* The SMU's measurements, in the log and as MinkarSMUMeasures. The
 * hottest temperature in *hottest. */
IOReturn
MinkarAMDGPU::smuMeasure(uint32_t *hottest)
{
	uint32_t w[kMetricsBytes / 4], version = 0;
	const uint8_t *b = (const uint8_t *)w;
	const uint16_t *h = (const uint16_t *)w;
	volatile uint32_t *table = pspWords(AMD_PSP_SMU_TABLE_OFFSET);

	if (!smuSend(0x2, 0, &version, "GetSmuVersion") || version < kMetricsV2Firmware) {
		LOG("firmware 0x%x: its measurements have another form", version);
		return kIOReturnUnsupported;
	}
	for (unsigned i = 0; i < kMetricsBytes / 4; i++)
		table[i] = ~0U;
	OSSynchronizeIO();
	writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
	(void)readReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL);
	if (!smuSend(kSMUTransferTableSmu2Dram, kTableMetrics, NULL, "TransferTableSmu2Dram"))
		return kIOReturnIOError;
	writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
	(void)readReg(mmNV_HDP_READ_CACHE_INVALIDATE);
	for (unsigned i = 0; i < kMetricsBytes / 4; i++)
		w[i] = table[i];
	if (w[0] == ~0U) {
		LOG("the measurements did not arrive");
		return kIOReturnIOError;
	}
	const uint32_t *clock = w + kMetricsClocks;
	uint32_t hot = h[kMetricsHotspot / 2] > h[kMetricsMemory / 2] ? h[kMetricsHotspot / 2] : h[kMetricsMemory / 2];
	LOG("engine %u MHz, memory %u, SOC %u, fabric %u; busy %u%%, %u W; edge %u C, hottest %u C, memory %u C; "
	    "fan %u%%, %u rpm", clock[0], clock[2], clock[1], clock[3], h[kMetricsActivity / 2], h[kMetricsPower / 2],
	    h[kMetricsEdge / 2], h[kMetricsHotspot / 2], h[kMetricsMemory / 2], b[kMetricsFanPercent],
	    h[kMetricsFanSpeed / 2]);
	const struct { const char *key; uint32_t value; } numbers[] = {
		{ "EngineMHz", clock[0] }, { "MemoryMHz", clock[2] }, { "Busy", h[kMetricsActivity / 2] },
		{ "Watts", h[kMetricsPower / 2] }, { "Edge", h[kMetricsEdge / 2] }, { "Hottest", hot },
		{ "FanRPM", h[kMetricsFanSpeed / 2] },
	};
	OSDictionary *d = OSDictionary::withCapacity(sizeof(numbers) / sizeof(numbers[0]));
	for (unsigned i = 0; d != NULL && i < sizeof(numbers) / sizeof(numbers[0]); i++) {
		OSNumber *n = OSNumber::withNumber(numbers[i].value, 32);
		if (n != NULL) {
			d->setObject(numbers[i].key, n);
			n->release();
		}
	}
	if (d != NULL) {
		setProperty("MinkarSMUMeasures", d);
		d->release();
	}
	if (hottest != NULL)
		*hottest = hot;
	return kIOReturnSuccess;
}

/* Step 17: what is on, what is measured, and the clocks' limits. Nothing
 * is changed. */
IOReturn
MinkarAMDGPU::smuShow()
{
	uint64_t on = 0;

	if (fPSPMap == NULL || !smuRunning(&on))
		return kIOReturnNotReady;
	LOG("features running 0x%llx", (unsigned long long)on);
	for (unsigned i = 0; i < sizeof(kClocks) / sizeof(kClocks[0]); i++) {
		uint32_t least = 0, most = 0;
		if (smuSend(kSMUGetMinDpmFreq, kClocks[i].id << 16, &least, "GetMinDpmFreq") &&
		    smuSend(kSMUGetMaxDpmFreq, kClocks[i].id << 16, &most, "GetMaxDpmFreq"))
			LOG("%s: %u to %u MHz", kClocks[i].name, least, most);
	}
	return smuMeasure(NULL);
}

/* One group of features on, and seen running. */
bool
MinkarAMDGPU::smuEnable(uint64_t features, const char *what)
{
	uint64_t on = 0;
	bool sent = ((uint32_t)features == 0 ||
	    smuSend(kSMUEnableSmuFeaturesLow, (uint32_t)features, NULL, "EnableSmuFeaturesLow")) &&
	    ((features >> 32) == 0 ||
	    smuSend(kSMUEnableSmuFeaturesHigh, (uint32_t)(features >> 32), NULL, "EnableSmuFeaturesHigh"));

	bool running = smuRunning(&on) && (on & features) == features;
	LOG("%s: %s, features running 0x%llx", what, sent && running ? "on" : "NOT on", (unsigned long long)on);
	return sent && running;
}

/*
 * Step 18: the engine's clock with the load. The graphics block is
 * calibrated, the protections go on, and only with all of them running
 * the clock is let go; it is taken back if the engine does not work
 * with it.
 */
IOReturn
MinkarAMDGPU::smuGraphicsClock()
{
	uint32_t hottest = 0;

	if (fPSPMap == NULL || fNV == NULL || !fNV->gfxOn)
		return kIOReturnNotReady;
	IOReturn err = smuMeasure(&hottest);
	if (err != kIOReturnSuccess)
		return err;
	if (hottest == 0 || hottest >= kHotLimit) {
		LOG("%u C: the clocks stay", hottest);
		return kIOReturnNotReady;
	}
	IOLockLock(fDMALock);	/* nothing runs meanwhile */
	bool good = smuCalibrateGraphics() &&
	    smuSend(kSMUSetAllowedFeaturesMaskHigh, (uint32_t)(kAllowedNow >> 32), NULL, "SetAllowedFeaturesMaskHigh") &&
	    smuSend(kSMUSetAllowedFeaturesMaskLow, (uint32_t)kAllowedNow, NULL, "SetAllowedFeaturesMaskLow") &&
	    smuEnable(kProtections, "the protections") && smuEnable(kGraphicsClock, "the engine's clock");
	IOLockUnlock(fDMALock);
	if (!good)
		return kIOReturnIOError;
	IOSleep(100);
	(void)smuShow();
	err = nvGraphicsTest();
	if (err != kIOReturnSuccess) {
		(void)smuSend(kSMUDisableSmuFeaturesLow, (uint32_t)kGraphicsClock, NULL, "DisableSmuFeaturesLow");
		LOG("the engine does not work with it (0x%x): its clock is taken back", err);
	}
	(void)smuMeasure(NULL);
	return err;
}
