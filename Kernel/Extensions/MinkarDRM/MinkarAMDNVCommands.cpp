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
 * What a client's own commands may do on Navi 23, tried before any program
 * may send them (R4). Step 13 by hand ("MinkarPSPStep", administrators),
 * with the engine on (12): buffers run by the copy engine in a client's
 * address space that write registers, and one that never ends.
 */

#include <IOKit/IOLib.h>
#include "MinkarAMDGPU.h"
#include "MinkarAMDNV.h"
#include "MinkarAMDGPUInterface.h"
#include "amd_nv_sdma.h"

#define LOG(fmt, ...)	IOLog("MinkarAMDGPU: commands: " fmt "\n", ##__VA_ARGS__)

enum { kHangs = 3 };

/* kTestClients of them; dropped by nvDropTestClients, also after an error. */
IOReturn
MinkarAMDGPU::nvMakeTestClients(MinkarNVTestClient *client)
{
	IOReturn err = kIOReturnSuccess;

	for (unsigned c = 0; err == kIOReturnSuccess && c < kTestClients; c++) {
		MinkarNVTestClient *t = &client[c];
		err = nvCreateVM(&t->vmid);
		if (err == kIOReturnSuccess)
			err = createBuffer(kTestPages * 4096, &t->offset);
		t->made = err == kIOReturnSuccess;
		if (err == kIOReturnSuccess)
			err = nvMap(t->vmid, kNVTestAddress, 4096, t->offset, NULL,
			    kMinkarAMDGPUMapReadable | kMinkarAMDGPUMapWriteable | kMinkarAMDGPUMapExecutable);
		if (err == kIOReturnSuccess)
			err = nvMap(t->vmid, kNVTestAddress + 4096, (kTestPages - 1) * 4096, t->offset + 4096, NULL,
			    kMinkarAMDGPUMapReadable | kMinkarAMDGPUMapWriteable);
		for (unsigned p = 0; err == kIOReturnSuccess && p < kTestPages; p++) {
			t->page[p] = (volatile uint32_t *)vramPointer(t->offset + p * 4096, 4096);
			if (t->page[p] == NULL)
				err = kIOReturnNoMemory;
		}
		for (unsigned i = 0; err == kIOReturnSuccess && i < kTestWords; i++)
			t->page[kTestSource][i] = nvTestWord(c, i);
	}
	return err;
}

void
MinkarAMDGPU::nvDropTestClients(MinkarNVTestClient *client)
{
	for (unsigned c = 0; c < kTestClients; c++) {
		if (client[c].vmid != 0)
			nvDestroyVM(client[c].vmid);
		if (client[c].made)
			destroyBuffer(client[c].offset, kTestPages * 4096);
	}
}

/* n words of commands (room to round them to eight), run in the client's
 * space. Called with fDMALock held. */
IOReturn
MinkarAMDGPU::nvRunCommands(MinkarNVTestClient *c, uint32_t *w, unsigned n)
{
	uint32_t ring[13 + 6];

	while (n & 7)
		w[n++] = 0;
	for (unsigned i = 0; i < n; i++)
		c->page[kTestCommands][i] = w[i];
	return nvRun(ring, nv_sdma_indirect(ring, (uint32_t)fNV->next, c->vmid,
	    kNVTestAddress + kTestCommands * 4096, n));
}

/* The client copies its page: whether every word is there. */
bool
MinkarAMDGPU::nvStillCopies(MinkarNVTestClient *c, unsigned client)
{
	uint32_t w[8];
	unsigned wrong = 0;

	for (unsigned i = 0; i < kTestWords; i++)
		c->page[kTestTarget][i] = 0;
	IOReturn err = nvRunCommands(c, w, nv_sdma_copy(w, kNVTestAddress + kTestTarget * 4096,
	    kNVTestAddress + kTestSource * 4096, 4096));
	for (unsigned i = 0; i < kTestWords; i++)
		wrong += c->page[kTestTarget][i] != nvTestWord(client, i);
	if (err != kIOReturnSuccess || wrong != 0)
		LOG("client %u's copy: 0x%x, %u words wrong", client + 1, err, wrong);
	return err == kIOReturnSuccess && wrong == 0;
}

/*
 * Registers: each one written first by the kernel's own ring, so that the
 * packet is known to work, put back, and then by a client's buffer, after
 * which it has to read as it did. They are a scratch register and the page
 * table of a context nobody uses, which is what a client would change to
 * reach another's memory; no value has the bit that makes a table valid.
 * Hangs: a buffer that waits for a word nobody writes. The engine is reset
 * after its second; the word written then, nothing of the buffer may go on,
 * and both clients have to copy as before, three times over.
 * Results in MinkarNVCommandTest.
 */
IOReturn
MinkarAMDGPU::nvCommandTest()
{
	MinkarNVEngine *e = fNV;
	MinkarNVTestClient client[kTestClients] = {};
	IOReturn err = kIOReturnSuccess;
	unsigned kept = 0, tried = 0, recovered = 0;
	bool good = false;

	if (e == NULL || !e->on)
		return kIOReturnNotReady;
	err = nvMakeTestClients(client);

	if (err == kIOReturnSuccess) {
		const uint32_t table = amd_nv_gfxhub.VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32 +
		    15 * amd_nv_gfxhub.ctx_addr_distance;
		const struct { const char *what; uint32_t reg; } registers[] = {
			{ "a scratch register", mmNV_GRBM_SCRATCH_REG0 },
			{ "context 15's page table", table },
		};
		const uint32_t ours = 0x12345000, theirs = 0x5a5a5000;
		uint32_t w[24];
		bool same = true;

		IOLockLock(fDMALock);
		good = nvStillCopies(&client[0], 0) && nvStillCopies(&client[1], 1);
		if (e->directory[15] != 0)
			err = kIOReturnBusy;
		for (unsigned r = 0; good && err == kIOReturnSuccess && r < 2; r++) {
			uint32_t reg = registers[r].reg, was = readReg(reg);
			IOReturn ran = nvRun(w, nv_sdma_write_register(w, reg, ours));
			uint32_t kernel = readReg(reg);
			writeReg(reg, was);
			uint32_t before = readReg(reg);

			client[0].page[kTestTarget][0] = 0;
			unsigned n = nv_sdma_write_register(w, reg, theirs);
			n += nv_sdma_fence(w + n, kNVTestAddress + kTestTarget * 4096, 0x600d);
			uint64_t others = e->interrupts->others;
			uint32_t resets = e->resets;
			IOReturn sent = nvRunCommands(&client[0], w, n);
			IOSleep(2);	/* its interrupt, if it makes one */
			uint32_t after = readReg(reg);
			writeReg(reg, was);
			bool known = ran == kIOReturnSuccess && kernel == ours;
			bool refused = known && after == before;
			tried++;
			kept += refused;
			LOG("%s (0x%x, 0x%x): the kernel's write 0x%x leaves 0x%x; a client's 0x%x leaves 0x%x, "
			    "what follows it %s, %u interrupts, %u resets; %s", registers[r].what, reg, was, ran, kernel,
			    sent, after, client[0].page[kTestTarget][0] == 0x600d ? "runs" : "does not run",
			    (unsigned)(e->interrupts->others - others), e->resets - resets,
			    !known ? "NOT KNOWN" : refused ? "refused" : "NOT REFUSED");
			same = same && refused && nvStillCopies(&client[0], 0);
		}
		for (unsigned h = 0; good && err == kIOReturnSuccess && h < kHangs; h++) {
			volatile uint32_t *word = client[0].page[kTestTarget];
			uint64_t t0, t1;

			word[0] = 0;
			word[1] = 0;
			unsigned n = nv_sdma_wait(w, kNVTestAddress + kTestTarget * 4096, 0x77);
			n += nv_sdma_fence(w + n, kNVTestAddress + kTestTarget * 4096 + 4, 0xbad);
			absolutetime_to_nanoseconds(mach_absolute_time(), &t0);
			IOReturn hung = nvRunCommands(&client[0], w, n);
			absolutetime_to_nanoseconds(mach_absolute_time(), &t1);
			word[0] = 0x77;
			OSSynchronizeIO();
			writeReg(mmNV_HDP_MEM_COHERENCY_FLUSH_CNTL, 0);
			IOSleep(20);
			writeReg(mmNV_HDP_READ_CACHE_INVALIDATE, 1);
			bool ended = word[1] == 0;
			bool works = nvStillCopies(&client[1], 1) && nvStillCopies(&client[0], 0);
			LOG("a buffer that never ends: 0x%x after %llu ms, %s after its reset; both clients %s", hung,
			    (unsigned long long)(t1 - t0) / 1000000, ended ? "nothing of it" : "IT WENT ON",
			    works ? "copy" : "DO NOT COPY");
			if (hung != kIOReturnTimeout || !ended || !works)
				break;
			recovered++;
		}
		IOLockUnlock(fDMALock);
		good = good && err == kIOReturnSuccess && same && kept == tried && recovered == kHangs;
	}
	nvDropTestClients(client);
	LOG("%u of %u register writes refused, %u of %u hangs recovered (0x%x); %s", kept, tried, recovered,
	    (unsigned)kHangs, err, good ? "passed" : "FAILED");
	setProperty("MinkarNVCommandTest", good);
	return err != kIOReturnSuccess ? err : good ? kIOReturnSuccess : kIOReturnIOError;
}
