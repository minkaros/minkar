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
 * MinkarAMDGPU (ADR 0002, G1): AMD GPUs, first by watching. It does not
 * drive the display (IOGOPFramebuffer still does, in another match
 * category): it maps the register window, reads the VBIOS from the card's
 * expansion ROM, parses it with amdgpu's AtomBIOS interpreter, and
 * publishes what it found, for minkar-hwcheck and for the mode setting
 * that comes next.
 */

#ifndef _MINKARAMDGPU_H
#define _MINKARAMDGPU_H

#include <IOKit/IOService.h>
#include <IOKit/IOWorkLoop.h>
#include <IOKit/IOFilterInterruptEventSource.h>
#include <IOKit/IOMemoryDescriptor.h>
#include <IOKit/pci/IOPCIDevice.h>
#include "MinkarAMDDevice.h"
#include "minkar_vram.h"
#include "MinkarAMDDMA.h"
#include "MinkarAMDGFX.h"
#include "MinkarAMDGART.h"

struct minkar_atom;
struct MinkarNVInterrupts;
struct CopyRing;
struct MinkarNVEngine;
struct MinkarNVTestClient;
struct amd_nv_gart_layout;

/* The SMU's features, by amdgpu's smu11_driver_if_sienna_cichlid.h: the
 * limits of power (PPT) and current (TDC), VR0HOT, FW_CTF (off at the
 * critical temperature) and THERMAL, without FAN_CONTROL, which stops the
 * fan while the SMU has no temperature; the engine's clock with
 * the load (DPM_GFXCLK, with GFX_SS and APCC_DFLL); the memory's
 * (DPM_UCLK, MEM_VDDCI and MEM_MVDD) and the fabric's (DPM_FCLK). */
#define MINKAR_SMU_PROTECTIONS	(1ULL << 24 | 1ULL << 25 | 1ULL << 29 | 1ULL << 31 | 1ULL << 33)
#define MINKAR_SMU_FAN_CONTROL	(1ULL << 32)
#define MINKAR_SMU_ENGINE_CLOCK	(1ULL << 1 | 1ULL << 37 | 1ULL << 42)
#define MINKAR_SMU_MEMORY_CLOCK	(1ULL << 3 | 1ULL << 4 | 1ULL << 10 | 1ULL << 11)

class MinkarAMDGPU : public IOService
{
	OSDeclareDefaultStructors(MinkarAMDGPU);

public:
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void free() APPLE_KEXT_OVERRIDE;
	virtual IOReturn setProperties(OSObject *properties) APPLE_KEXT_OVERRIDE;

	/* Registers by dword index, through the window or MM_INDEX/MM_DATA. */
	uint32_t readReg(uint32_t reg);
	void writeReg(uint32_t reg, uint32_t value);

	/* For the user client (MinkarAMDGPUInterface.h). Buffers are VRAM
	 * offsets the CPU's window reaches. */
	IOReturn vramInfo(uint64_t *total, uint64_t *available, uint64_t *window);
	/* cpuVisible: in the CPU's window on VRAM; else anywhere, from the top. */
	IOReturn createBuffer(uint64_t size, uint64_t *offset, bool cpuVisible = true);
	void destroyBuffer(uint64_t offset, uint64_t size);
	IODeviceMemory *bufferMemory(uint64_t offset, uint64_t size);
	uint64_t gpuAddress(uint64_t offset) { return fVRAMStart + offset; }
	/* Between two GPU addresses (VRAM or the GART). */
	IOReturn copy(uint64_t dst, uint64_t src, uint64_t bytes, uint64_t *ns);
	/* System memory through the GART: pages from the GART's allocator. */
	IOReturn createSystemBuffer(uint64_t size, IOBufferMemoryDescriptor **memory,
	    uint64_t *gpuAddress);
	void destroySystemBuffer(IOBufferMemoryDescriptor *memory, uint64_t gpuAddress);
	/* Prepared (wired) memory into the GART, and out. */
	IOReturn mapSystemMemory(IOMemoryDescriptor *memory, uint64_t *gpuAddress);
	void unmapSystemMemory(uint64_t gpuAddress, uint64_t size);
	IOReturn readWindowRegister(uint32_t reg, uint32_t *value);
	IOReturn i2cRead(const uint64_t *in, uint64_t *out);
	IOReturn modeSet(const uint64_t *in, uint64_t *out);
	/* One AUX transaction through this GPU's VBIOS, for bring-up. */
	IOReturn auxTransaction(const uint64_t *in, uint64_t *out, uint32_t *trace,
	    uint32_t *traceBytes);
	/* Shared VRAM buffers, by global ID, freed with their last holder. */
	IOReturn createShared(uint64_t size, uint64_t *name, uint64_t *offset, uint64_t *rounded);
	IOReturn retainShared(uint64_t name, uint64_t *offset, uint64_t *size);
	void releaseShared(uint64_t name);
	/* An indirect buffer of the graphics command processor at a GPU
	 * address, run and its fence waited for. */
	IOReturn runGFX(uint64_t address, uint32_t dwords, unsigned vmid, uint64_t *ns,
	    uint32_t *fault = NULL);
	/* Clients' GPU address spaces (VM contexts 1-15; with the GART on):
	 * one made, VRAM mapped into it and out, and gone. */
	IOReturn createVM(unsigned *vmid);
	void destroyVM(unsigned vmid);
	/* access: kMinkarAMDGPUMap*. */
	IOReturn vmMapVRAM(unsigned vmid, uint64_t va, uint64_t offset, uint64_t bytes, uint32_t access);
	IOReturn vmMapSystem(unsigned vmid, uint64_t va, IOMemoryDescriptor *memory, uint64_t offset,
	    uint64_t bytes, uint32_t access);
	void vmUnmap(unsigned vmid, uint64_t va, uint64_t bytes);
	/* Into the framebuffer the display shows, at offset. */
	IOReturn copyToScanout(uint64_t src, uint64_t offset, uint64_t bytes, uint64_t *ns);
	/* The display shows bytes of VRAM at offset from its next vertical
	 * blank (0, 0: its framebuffer again); ns: how long it took. */
	IOReturn flip(uint64_t offset, uint64_t bytes, uint64_t *ns);
	/* Navi 23's clients, for now: administrators and the window server,
	 * who open it with kMinkarAMDGPUCheckClient. */
	bool checksOnly() { return fNavi23; }
	/* Whether the graphics engine is turned on at start (minkaramd_gfx). */
	static bool graphicsAtStart();

private:
	void makeNode();
	void dmaSelfTest();
	/* Navi 23: what each display pipe shows, read only (MinkarAMDDCN.cpp). */
	void describeDisplayDCN302();
	void startGFXTest(const char *family);
	static void gfxTestThread(void *gpu, wait_result_t);
	void gfxSelfTest();
	/* pfp, me, ce, rlc */
	bool readMicrocode(uint8_t *file[4], size_t bytes[4], struct amd_ucode code[4]);
	void freeMicrocode(uint8_t *file[4], size_t bytes[4]);
	bool startGFX();
	void resetGFX();
	void initEngine(bool dryRun);
	volatile uint64_t *vramPointer(uint64_t offset, uint64_t bytes);
	void vmFlush(unsigned vmid);
	IOReturn vmMap(unsigned vmid, uint64_t va, uint64_t bytes, uint64_t offset,
	    IOMemoryDescriptor *memory, uint32_t access);
	void gartSelfTest(struct MinkarAMDDMA *dma, IODeviceMemory *window, uint64_t region,
	    uint64_t vramStart);
	void setUpVRAM(uint32_t megabytes);
	bool startDMA();
	void startGART(bool display);
	void startInterrupts(bool display);
	void stopInterrupts();
	bool interruptFilter(IOFilterInterruptEventSource *source);
	void interruptHandler(IOInterruptEventSource *source, int count);
	static void sleepForTrap(void *gpu);
	bool lightsDisplay();

	enum { kVRAMRanges = 16384, kGARTRanges = 16384, kSharedBuffers = 512 };
	struct Shared {
		uint64_t name;		/* random: whoever holds it was given it */
		uint32_t holders;	/* 0: the slot is empty */
		uint64_t offset, size;
	};

	/* Navi 23's security processor (MinkarAMDPSP.cpp). */
	bool pspMap();
	bool pspWait(uint32_t reg, uint32_t value, uint32_t mask, unsigned ms);
	bool pspSOSAlive();
	bool pspLoadPart(const uint8_t *data, uint32_t bytes, uint32_t command, const char *name);
	bool pspTrainMemory();
public:
	bool pspTrainNow(uint64_t vram, uint32_t kept);	/* by the framebuffer, its display stopped */
private:
	uint16_t fLeastMemoryMHz = 0;	/* in the power play table */
	bool fDisplayTold = false;	/* the SMU, of the display that is on */
	bool fMemoryTrained = false;	/* or the VBIOS asks for no training */
	IOReturn pspStartSOS();
	volatile uint32_t *pspWords(uint32_t offset);
	bool pspCreateRing();
	int64_t pspCommand(uint32_t id, const uint32_t *args, unsigned words, uint32_t reply[5]);
	IOReturn pspStartRing();
	IOReturn pspLoadSMU();
	uint32_t smuMessage(uint32_t box, uint32_t message, uint32_t argument, uint32_t *reply);
	IOReturn smuProbe();
	bool smuCalibrateGraphics();
	bool smuSend(uint32_t message, uint32_t argument, uint32_t *reply, const char *name);
	bool smuAllow(uint64_t without);
	IOReturn smuGiveTable();
	IOReturn smuSetUp();
	static bool smuInOrder();
	static bool smuByHand();
	IOReturn graphicsStartWhole();
	void displaysReady();
	IOReturn smuSetUpWhole();
	/* MinkarAMDNVClocks.cpp */
	bool smuRunning(uint64_t *features);
	bool smuEnable(uint64_t features, const char *what);
	IOReturn smuMeasure(uint32_t *hottest);
	IOReturn smuShow();
	IOReturn smuProtect();
	IOReturn smuFreeClock(uint64_t features, const char *what);
	IOReturn smuFanControl();
	IOReturn smuTellDisplay();
	bool smuSafe(const char *what);
	IOReturn smuLeast(uint32_t engine, uint32_t memory);
	void fanStatic(uint32_t percent);
	bool coolingStart();
	static void coolingThread(void *gpu, wait_result_t);
	void pspStart();
	IOReturn nvHubTest(bool both);	/* MinkarAMDNVMemory.cpp */
	IOReturn nvLoadGFXFirmware();
	void acceleratorStarted();
	IOReturn nvCopyTest(bool interrupts, bool clients);
	bool nvIsolationTest(struct CopyRing *r, const struct amd_nv_gart_layout *layout, volatile uint8_t *vram);
	/* Its clients (MinkarAMDNVEngine.cpp). */
	IOReturn nvEngineStart();
	IOReturn nvCommandTest();	/* MinkarAMDNVCommands.cpp */
	IOReturn nvMakeTestClients(struct MinkarNVTestClient *client);
	void nvDropTestClients(struct MinkarNVTestClient *client);
	IOReturn nvRunCommands(struct MinkarNVTestClient *client, uint32_t *w, unsigned n);
	bool nvStillCopies(struct MinkarNVTestClient *client, unsigned number);
	void nvEngineStop();
	/* The graphics engine (MinkarAMDNVGraphics.cpp). */
	IOReturn nvGraphicsStart();
	bool nvGraphicsRing(bool calibrate);
	bool nvGraphicsDescribe();
	IOReturn nvGraphicsSubmit(uint32_t *w, unsigned n);
	IOReturn nvRunClient(unsigned vmid, uint64_t at, uint32_t words, uint64_t *ns, uint32_t *fault);
	IOReturn nvGraphicsRun(unsigned vmid, uint64_t at, uint32_t words, uint64_t *ns);
	void nvGraphicsRecover(uint32_t contexts);
	void nvGraphicsTakeFault();
	bool nvStillWrites(struct MinkarNVTestClient *client, unsigned number);
	IOReturn nvGraphicsTest();
	IOReturn nvGating(bool on);
	IOReturn nvGraphicsIsolationTest();
	IOReturn nvGraphicsHangTest();
	IOReturn nvRun(uint32_t *w, unsigned n);
	void nvRecover();
	IOReturn nvCopy(uint64_t dst, uint64_t src, uint64_t bytes, uint64_t *ns);
	bool nvGARTMap(uint32_t first, IOMemoryDescriptor *memory, uint64_t *gpuAddress);
	void nvGARTUnmap(uint32_t first, uint32_t count);
	uint64_t nvGARTStart();
	uint64_t nvNewTable();
	void nvFreeTables(uint64_t table, unsigned level);
	volatile uint64_t *nvDirectoryEntry(unsigned vmid, uint64_t va, bool make);
	volatile uint64_t *nvEntry(unsigned vmid, uint64_t va, bool make);
	void nvCut(unsigned vmid, uint64_t va, uint64_t bytes);
	IOReturn nvCreateVM(unsigned *vmid);
	void nvDestroyVM(unsigned vmid);
	IOReturn nvMap(unsigned vmid, uint64_t va, uint64_t bytes, uint64_t offset, IOMemoryDescriptor *memory,
	    uint32_t access);
	void nvUnmap(unsigned vmid, uint64_t va, uint64_t bytes);
	bool gartOn() { return fGART.on || fNV != NULL; }
	bool nvInterruptsOn(struct MinkarNVInterrupts *in);
	void nvInterruptsOff();
	bool nvInterruptFilter(IOFilterInterruptEventSource *source);
	void nvInterruptHandler(IOInterruptEventSource *source, int count);
	static void pspThread(void *gpu, wait_result_t);
	uint32_t		fPSPFence;
	bool			fNavi23;
	struct MinkarNVEngine *	fNV;		/* on for clients, or NULL */
	IOMemoryMap *		fPSPMap;	/* its region of VRAM */
	IOLock *		fSMULock;	/* one message at a time */
	bool			fCoolingWatched;
	bool			fSMUWhole;	/* set up in amdgpu's order (step 25) */
	bool			fSMUMeasures;	/* the SMU says a temperature and a power */
	uint64_t		fPSPOffset;

	IOPCIDevice *		fPCI;
	struct MinkarAMDRegs	fRegs;
	uint8_t *		fBIOS;
	IOByteCount		fBIOSSize;
	struct minkar_atom *	fAtom;
	IODeviceMemory *	fWindow;	/* VRAM through BAR 0 */
	uint64_t		fVRAMStart;	/* VRAM in the GPU's space */
	IOLock *		fDMALock;	/* one submission at a time */
	char			fMicrocodePrefix[16];	/* "tahiti", for its files */
	const char *		fFamily;		/* "Tahiti" */
	struct MinkarAMDGFX	fGFX;		/* started at the first submission */
	bool			fGFXStarted;
	IOMemoryMap *		fGFXMap;	/* its ring and write-back */
	uint64_t		fGFXOffset;
	uint32_t		fGFXResets;
	uint32_t		fRasterConfig;	/* for the RLC's clear state */
	/* Clients' address spaces: each context's page directory in VRAM
	 * (0: the context is free); written through all of the VRAM window,
	 * mapped once. */
	uint64_t		fVMDirectory[16];
	IOMemoryMap *		fWindowMap;
	void *			fNode;		/* its DRM render node (devfs) */
	struct MinkarAMDDMA	fDMA;
	bool			fDMAStarted;
	IOMemoryMap *		fDMAMap;	/* its ring and write-back */
	uint64_t		fDMAOffset;
	struct MinkarAMDGART	fGART;		/* on while the driver runs */
	uint64_t		fGARTTable, fGARTScratch;	/* its VRAM */
	struct minkar_vram	fGARTPages;	/* what is free of it, by offset */
	struct minkar_vram_range *fGARTRanges;	/* kGARTRanges of them */
	IOLock *		fVRAMLock;	/* the VRAM's and the GART's allocators */
	Shared			fShared[kSharedBuffers];	/* under fVRAMLock */

	/* Interrupts: the IH ring and its write-back in system memory. */
	IOWorkLoop *		fWorkLoop;
	IOFilterInterruptEventSource *fInterrupt;
	struct MinkarNVInterrupts *fNVInterrupts;	/* the RX 6600's, while it is checked */
	IOBufferMemoryDescriptor *fIHMemory;
	uint64_t		fIHGPU;
	uint32_t		fIHRptr;
	bool			fIHOn;
	IOLock *		fTrapLock;	/* traps, and waits for them */
	uint64_t		fInterrupts, fDMATraps, fIHOverflows;
	struct minkar_vram	fVRAM;		/* what is free of VRAM */
	struct minkar_vram_range *fVRAMRanges;	/* kVRAMRanges of them */
};

#endif
