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
 * Navi 23's copy engine and address spaces, on for the driver's life (R3,
 * MinkarAMDNVEngine.cpp), and what the checks by hand (MinkarAMDNVMemory.cpp)
 * share with them.
 */

#ifndef _MINKARAMDNV_H
#define _MINKARAMDNV_H

#include <IOKit/IOBufferMemoryDescriptor.h>
#include "MinkarAMDDevice.h"
#include "amd_nv_gart.h"

enum {
	/* VRAM in the CPU's window, past the PSP's region. */
	kNVTableOffset = 176 << 20,
	kNVGARTBytes = 512 << 20,
	kNVTableBytes = kNVGARTBytes / 4096 * 8,
	kNVScratchOffset = kNVTableOffset + kNVTableBytes,
	/* The copy engine's ring, and what it writes for the CPU. */
	kNVRingOffset = 180 << 20, kNVRingWords = 1024,
	kNVWritebackOffset = kNVRingOffset + 4096,
	kNVEngineEnd = kNVWritebackOffset + 4096,
	kNVIHBytes = 64 << 10,
};

/* What the interrupt handler and those who wait share. */
struct MinkarNVInterrupts {
	struct amd_nv_io io;
	volatile uint32_t *ring, *writeback;
	IOLock *lock;
	uint32_t rptr;
	uint64_t interrupts, traps, others, overflows;
};

struct MinkarNVEngine {
	struct MinkarAMDRegs *	regs;
	struct amd_nv_io	io;
	struct amd_nv_gart_layout layout;
	IOMemoryMap *		map;		/* the table to the write-back page */
	volatile uint64_t *	table;		/* the GART's, one entry a page */
	volatile uint32_t *	ring;
	volatile uint32_t *	writeback;	/* read pointer +0, write pointer +8, fence +16 */
	IOBufferMemoryDescriptor *system;	/* the interrupt ring, its write pointer, the bus's page */
	struct MinkarNVInterrupts *interrupts;
	IOLock *		flushLock;	/* the hubs' invalidations, one at a time */
	uint64_t		next;		/* words written to the ring since it started */
	uint32_t		fence;
	uint32_t		resets;
	uint64_t		directory[16];	/* each context's top table in VRAM; 0: free */
	bool			listening;	/* its interrupts come */
	bool			on;
};

/* The type a program opens the user client with while only administrators'
 * checks may use it (MinkarAMDUserClient::start). */
#define kMinkarNVCheckClient	0x4e56

#endif
