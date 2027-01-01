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
 * and smu_v11_0.c (MIT) ask for them. At start with the graphics engine
 * (graphicsStartWhole), or by steps by hand ("MinkarPSPStep",
 * administrators), the graphics engine on (14): what the SMU measures and
 * the clocks it allows (17), the protections (18), and with them the
 * engine's clock (19) and the memory's (20) let go with the load, and the
 * fan in the SMU's hands (21). A thread watches the sensor and the fan. No
 * clock is raised unless the SMU says a temperature and a power of its own:
 * without them nothing holds the card within its limits.
 */

#include <IOKit/IOLib.h>
#include <libkern/c++/OSNumber.h>
#include "MinkarAMDGPU.h"
#include "MinkarAMDNV.h"
#include "amd_psp.h"
#include "amd_nv_gfx.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: clocks: " fmt "\n", ##__VA_ARGS__)

enum {
	kSMUEnableSmuFeaturesLow = 0x8, kSMUEnableSmuFeaturesHigh = 0x9,
	kSMUDisableSmuFeaturesLow = 0xA, kSMUDisableSmuFeaturesHigh = 0xB,
	kSMUGetRunningSmuFeaturesLow = 0xC, kSMUGetRunningSmuFeaturesHigh = 0xD,
	kSMUSetSoftMinByFreq = 0x19, kSMUSetHardMinByFreq = 0x1B,
	kSMUTransferTableSmu2Dram = 0x12, kSMUGetMinDpmFreq = 0x1D, kSMUGetMaxDpmFreq = 0x1E,
	kTableMetrics = 5,
	/* THM's: CG_MULT_THERMAL_STATUS (CTF_TEMP, bits 9 to 17), CG_FDO_CTRL0
	 * (FDO_STATIC_DUTY, 0 to 7), 1 (FMAX_DUTY100, 0 to 7) and 2 (TMIN, 0 to
	 * 7; FDO_PWM_MODE, 11 to 13: 1 static) and CG_TACH_STATUS (0 with the
	 * fan still). */
	kThermalStatus = 0x16600 + 0x5f, kFanControl0 = 0x16600 + 0x67, kFanControl1 = 0x16600 + 0x68,
	kFanControl2 = 0x16600 + 0x69, kFanTachometer = 0x16600 + 0x6b,
	kFanNeeded = 60, kTooHot = 85,	/* degrees */
	/* SmuMetrics_V2_t (firmware 0x3B2300 and later), in bytes. */
	kMetricsBytes = 256, kMetricsClocks = 0, kMetricsActivity = 64, kMetricsPower = 72, kMetricsEdge = 74,
	kMetricsHotspot = 76, kMetricsMemory = 78, kMetricsFanPercent = 121, kMetricsFanSpeed = 122,
	kMetricsV2Firmware = 0x3B2300,
	kHotLimit = 90		/* no clock is let go from here, in degrees */
};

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
	/* Copies: w read through a uint16_t pointer is undefined, and the
	 * compiler took every temperature as 0. */
	uint8_t b[kMetricsBytes];
	uint16_t h[kMetricsBytes / 2];
	volatile uint32_t *table = pspWords(AMD_PSP_SMU_TABLE_OFFSET);

	fSMUMeasures = false;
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
	memcpy(b, w, sizeof(b));
	memcpy(h, w, sizeof(h));
	if (w[0] == ~0U) {
		LOG("the measurements did not arrive");
		return kIOReturnIOError;
	}
	const uint32_t *clock = w + kMetricsClocks;
	/* The sensor itself too: the SMU's table had no temperatures with
	 * the engine's clock still the firmware's. */
	uint32_t sensor = readReg(kThermalStatus) >> 9 & 0x1ff, hot = sensor;
	if (hot < h[kMetricsHotspot / 2])
		hot = h[kMetricsHotspot / 2];
	if (hot < h[kMetricsMemory / 2])
		hot = h[kMetricsMemory / 2];
	/* The card draws some watts with nothing to do. */
	fSMUMeasures = h[kMetricsEdge / 2] != 0 && h[kMetricsHotspot / 2] != 0 && h[kMetricsPower / 2] != 0;
	LOG("engine %u MHz, memory %u, SOC %u, fabric %u; busy %u%%, %u W; sensor %u C, edge %u C, "
	    "hottest %u C, memory %u C; "
	    "fan %u%%, %u rpm", clock[0], clock[2], clock[1], clock[3], h[kMetricsActivity / 2], h[kMetricsPower / 2],
	    sensor, h[kMetricsEdge / 2], h[kMetricsHotspot / 2], h[kMetricsMemory / 2], b[kMetricsFanPercent],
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
	IOReturn err = smuMeasure(NULL);
	/* The table as it came, its words that are not zero. */
	volatile uint32_t *table = pspWords(AMD_PSP_SMU_TABLE_OFFSET);
	for (unsigned i = 0; err == kIOReturnSuccess && i < kMetricsBytes / 4; i++)
		if (table[i] != 0 && table[i] != ~0U)
			LOG("table word %u: 0x%08x", i, table[i]);
	return err;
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

/* Step 18: the protections on. */
IOReturn
MinkarAMDGPU::smuProtect()
{
	uint32_t hottest = 0;

	if (fPSPMap == NULL || !coolingStart())
		return kIOReturnNotReady;
	if (!smuEnable(MINKAR_SMU_PROTECTIONS, "the protections"))
		return kIOReturnIOError;
	IOSleep(500);	/* its averages */
	IOReturn err = smuMeasure(&hottest);
	return err != kIOReturnSuccess ? err : hottest != 0 ? kIOReturnSuccess : kIOReturnNotReady;
}

/* Whether clocks may be raised: every protection running, a fan that
 * turns and is watched, a temperature, and not a high one. */
bool
MinkarAMDGPU::smuSafe(const char *what)
{
	uint32_t hottest = 0;
	uint64_t on = 0;

	if (fPSPMap == NULL || fNV == NULL || !fNV->gfxOn || smuMeasure(&hottest) != kIOReturnSuccess)
		return false;
	if (!fSMUMeasures) {
		LOG("the SMU says no temperature or no power: %s stay", what);
		return false;
	}
	if (smuRunning(&on) && (on & MINKAR_SMU_PROTECTIONS) == MINKAR_SMU_PROTECTIONS && hottest != 0 &&
	    hottest < kHotLimit && fCoolingWatched && readReg(kFanTachometer) != 0)
		return true;
	LOG("features running 0x%llx, %u C, tachometer 0x%x: %s stay", (unsigned long long)on, hottest,
	    readReg(kFanTachometer), what);
	return false;
}

/*
 * Steps 19 and 20: a clock with the load. Only with every protection
 * running and a temperature measured, and not a high one; taken back if
 * the engine does not work with it. The memory's clock changes with the
 * display on in the time the firmware's watermarks give it
 * (DCHUBBUB_ARB_ALLOW_DRAM_CLK_CHANGE_WATERMARK).
 */
IOReturn
MinkarAMDGPU::smuFreeClock(uint64_t features, const char *what)
{
	if (!smuSafe(what))
		return kIOReturnNotReady;
	/* Untrained, the memory works at its starting clock only. */
	if ((features & MINKAR_SMU_MEMORY_CLOCK) != 0 && !fMemoryTrained) {
		LOG("the memory is not trained: %s stay", what);
		return kIOReturnNotReady;
	}
	/* Untold, the SMU changes it in the middle of a picture. */
	if ((features & MINKAR_SMU_MEMORY_CLOCK) != 0 && fSMUWhole && !fDisplayTold) {
		LOG("the SMU is not told of the display: %s stay", what);
		return kIOReturnNotReady;
	}
	/* Set up in amdgpu's order, the clocks were not allowed until now. */
	uint64_t on = 0;
	bool good = !fSMUWhole || (smuRunning(&on) && smuAllow((MINKAR_SMU_FAN_CONTROL | MINKAR_SMU_ENGINE_CLOCK |
	    MINKAR_SMU_MEMORY_CLOCK) & ~(on | features)));
	good = good && smuEnable(features, what);
	IOSleep(100);
	(void)smuShow();
	IOReturn err = good ? nvGraphicsTest() : kIOReturnIOError;
	if (err != kIOReturnSuccess) {
		(void)smuSend(kSMUDisableSmuFeaturesLow, (uint32_t)features, NULL, "DisableSmuFeaturesLow");
		if ((features >> 32) != 0)
			(void)smuSend(kSMUDisableSmuFeaturesHigh, (uint32_t)(features >> 32), NULL,
			    "DisableSmuFeaturesHigh");
		LOG("the engine does not work with it (0x%x): %s taken back", err, what);
	}
	(void)smuMeasure(NULL);
	return err;
}

/* The least the engine's clock may be, a wish, and the memory's, an order,
 * in MHz: back to the least the card has, when it is too hot. */
IOReturn
MinkarAMDGPU::smuLeast(uint32_t engine, uint32_t memory)
{
	bool good = smuSend(kSMUSetSoftMinByFreq, 0U << 16 | engine, NULL, "SetSoftMinByFreq") &&
	    smuSend(kSMUSetHardMinByFreq, 2U << 16 | memory, NULL, "SetHardMinByFreq");
	IOSleep(100);
	(void)smuMeasure(NULL);
	return good ? kIOReturnSuccess : kIOReturnIOError;
}

/* The fan at a part of its speed, out of the SMU's hands
 * (smu_v11_0_set_fan_speed_pwm). */
void
MinkarAMDGPU::fanStatic(uint32_t percent)
{
	uint32_t most = readReg(kFanControl1) & 0xff;

	if (most == 0)
		most = 0xff;
	/* Before the message, for an SMU that does not answer, and after it. */
	for (int i = 0; i < 2; i++) {
		writeReg(kFanControl0, (readReg(kFanControl0) & ~0xffU) | most * percent / 100);
		writeReg(kFanControl2, readReg(kFanControl2) & ~0xffU);
		writeReg(kFanControl2, (readReg(kFanControl2) & ~0x3800U) | 1U << 11);
		if (i == 0)
			(void)smuSend(kSMUDisableSmuFeaturesHigh, (uint32_t)(MINKAR_SMU_FAN_CONTROL >> 32), NULL,
			    "DisableSmuFeaturesHigh");
	}
	LOG("the fan at %u%% by hand", percent);
}

/* Step 21: the fan by the SMU, which must have a temperature to do it. */
IOReturn
MinkarAMDGPU::smuFanControl()
{
	uint32_t hottest = 0;

	if (fPSPMap == NULL || !fCoolingWatched)
		return kIOReturnNotReady;
	IOReturn err = smuMeasure(&hottest);
	if (err != kIOReturnSuccess)
		return err;
	if (!fSMUMeasures) {
		LOG("the SMU has no temperature: the fan stays as it is");
		return kIOReturnNotReady;
	}
	uint64_t running = 0;
	bool on = !fSMUWhole || (smuRunning(&running) && smuAllow((MINKAR_SMU_ENGINE_CLOCK |
	    MINKAR_SMU_MEMORY_CLOCK) & ~running));
	on = on && smuEnable(MINKAR_SMU_FAN_CONTROL, "the fan's control");
	if (on && fSMUWhole) {	/* it must turn now, whatever the temperature (smuGiveTable) */
		for (int i = 0; i < 100 && readReg(kFanTachometer) == 0; i++)
			IOSleep(100);
		if (readReg(kFanTachometer) == 0) {
			LOG("the SMU does not move the fan");
			on = false;
		}
	}
	if (!on)
		fanStatic(50);
	(void)smuMeasure(NULL);
	return on ? kIOReturnSuccess : kIOReturnIOError;
}

bool
MinkarAMDGPU::coolingStart()
{
	thread_t thread;

	if (fCoolingWatched)
		return true;
	retain();
	if (kernel_thread_start(&MinkarAMDGPU::coolingThread, this, &thread) != KERN_SUCCESS) {
		release();
		return false;
	}
	thread_deallocate(thread);
	return fCoolingWatched = true;
}

/*
 * The sensor and the fan twice a second, whatever the SMU does: a fan
 * still in a warm card turns again, by hand; and too hot, it goes as fast
 * as it can and the clocks go back.
 */
void
MinkarAMDGPU::coolingThread(void *gpu, wait_result_t)
{
	MinkarAMDGPU *self = (MinkarAMDGPU *)gpu;
	uint32_t still = 0;
	bool hot = false;

	while (!self->isInactive()) {
		uint32_t degrees = self->readReg(kThermalStatus) >> 9 & 0x1ff;
		still = degrees >= kFanNeeded && self->readReg(kFanTachometer) == 0 ? still + 1 : 0;
		if (degrees >= kTooHot && !hot) {
			hot = true;
			LOG("%u C: the clocks go back", degrees);
			self->fanStatic(100);
			(void)self->smuLeast(500, 96);
			(void)self->smuSend(kSMUDisableSmuFeaturesLow, (uint32_t)(MINKAR_SMU_ENGINE_CLOCK |
			    MINKAR_SMU_MEMORY_CLOCK), NULL, "DisableSmuFeaturesLow");
		} else if (still == 20) {	/* ten seconds: it may be starting */
			LOG("%u C and the fan is still", degrees);
			self->fanStatic(50);
		}
		if (degrees < kFanNeeded)
			hot = false;
		IOSleep(500);
	}
	self->release();
}
