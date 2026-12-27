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
 * minkar-gputest -n: a GPU still being brought up (Navi 23, once
 * MinkarPSPStep 12 has turned its engine on), as programs use it: who may
 * open it, buffers that never show what another program left, copies
 * checked in full, what is refused, address spaces for fifteen clients at
 * once, clients that die, and several copying at the same time.
 */

#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>
#include "MinkarAMDGPUInterface.h"

#define kCheckClient	0x4e56	/* kMinkarNVCheckClient (MinkarAMDNV.h) */
#define MB		(1ull << 20)

static int bad;

static void
say(int good, const char *what, const char *detail)
{
	printf("%s: %s%s%s\n", good ? "ok" : "FAIL", what, detail[0] != 0 ? ": " : "", detail);
	fflush(stdout);
	bad += !good;
}

/* In a child: ports are not inherited, so it is looked for again. */
static io_service_t
again(void)
{
	io_service_t s = IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("MinkarAMDGPU"));

	if (s == IO_OBJECT_NULL)
		_exit(3);
	return s;
}

static io_connect_t
openAs(io_service_t gpu, uint32_t type)
{
	io_connect_t c = IO_OBJECT_NULL;

	return IOServiceOpen(gpu, mach_task_self(), type, &c) == KERN_SUCCESS ? c : IO_OBJECT_NULL;
}

static kern_return_t
call(io_connect_t c, uint32_t method, uint64_t *out, unsigned outs, unsigned ins, uint64_t a, uint64_t b,
    uint64_t d, uint64_t e, uint64_t f)
{
	uint64_t in[5] = { a, b, d, e, f };
	uint32_t n = outs;

	return IOConnectCallScalarMethod(c, method, in, ins, out, &n);
}

static uint64_t
make(io_connect_t c, uint32_t method, uint64_t bytes)
{
	uint64_t out[2] = { 0, 0 };

	return call(c, method, out, 2, 1, bytes, 0, 0, 0, 0) == KERN_SUCCESS ? out[0] : 0;
}

static kern_return_t
copy(io_connect_t c, uint64_t to, uint64_t toAt, uint64_t from, uint64_t fromAt, uint64_t bytes, uint64_t *ns)
{
	uint64_t t = 0;
	kern_return_t r = call(c, kMinkarAMDGPUCopy, &t, 1, 5, to, toAt, from, fromAt, bytes);

	if (ns != NULL)
		*ns = t;
	return r;
}

static uint32_t *
map(io_connect_t c, uint64_t buffer)
{
	mach_vm_address_t at = 0;
	mach_vm_size_t size = 0;

	return buffer != 0 && IOConnectMapMemory64(c, (uint32_t)buffer, mach_task_self(), &at, &size,
	    kIOMapAnywhere) == KERN_SUCCESS ? (uint32_t *)(uintptr_t)at : NULL;
}

static uint64_t
freeBytes(io_connect_t c)
{
	uint64_t out[3] = { 0, 0, 0 };
	uint32_t n = 3;

	(void)IOConnectCallScalarMethod(c, kMinkarAMDGPUInfo, NULL, 0, out, &n);
	return out[1];
}

static uint32_t
word(uint32_t seed, uint64_t i)
{
	return (uint32_t)(i * 2654435761u) ^ (seed * 0x9e3779b9u);
}

/* System memory to VRAM the CPU does not reach, on to VRAM it does, and
 * back; the words that came back wrong. */
static uint64_t
roundTrip(io_connect_t c, uint32_t seed, uint64_t bytes, uint64_t ns[3])
{
	uint64_t s = make(c, kMinkarAMDGPUCreateSystemBuffer, bytes), h = make(c, kMinkarAMDGPUCreateHiddenBuffer, bytes);
	uint64_t v = make(c, kMinkarAMDGPUCreateBuffer, bytes), b = make(c, kMinkarAMDGPUCreateSystemBuffer, bytes);
	uint32_t *from = map(c, s), *to = map(c, b);
	uint64_t wrong = 0;

	if (from == NULL || to == NULL || h == 0 || v == 0)
		return ~0ull;
	for (uint64_t i = 0; i < bytes / 4; i++)
		from[i] = word(seed, i);
	if (copy(c, h, 0, s, 0, bytes, &ns[0]) != KERN_SUCCESS || copy(c, v, 0, h, 0, bytes, &ns[1]) != KERN_SUCCESS ||
	    copy(c, b, 0, v, 0, bytes, &ns[2]) != KERN_SUCCESS)
		return ~0ull;
	for (uint64_t i = 0; i < bytes / 4; i++)
		wrong += to[i] != word(seed, i);
	return wrong;
}

int
nvClients(io_service_t gpu)
{
	char d[200];
	uint64_t ns[3], out[3], free0;

	/* Who opens it. */
	io_connect_t c = openAs(gpu, 0);
	say(c == IO_OBJECT_NULL, "a program that is not its check is refused", "");
	pid_t p = fork();
	if (p == 0) {
		gpu = again();
		io_connect_t root = openAs(gpu, kCheckClient);
		if (root == IO_OBJECT_NULL || IOServiceClose(root) != KERN_SUCCESS || setgid(20) != 0 || setuid(501) != 0)
			_exit(2);
		_exit(openAs(gpu, kCheckClient) != IO_OBJECT_NULL ? 1 : 0);
	}
	int status = 0;
	waitpid(p, &status, 0);
	snprintf(d, sizeof(d), "status 0x%x", status);
	say(WIFEXITED(status) && WEXITSTATUS(status) == 0, "a user who is not an administrator is refused", d);
	io_connect_t a = openAs(gpu, kCheckClient), b = openAs(gpu, kCheckClient);
	say(a != IO_OBJECT_NULL && b != IO_OBJECT_NULL, "the check opens it, twice", "");
	if (a == IO_OBJECT_NULL || b == IO_OBJECT_NULL)
		return bad;
	free0 = freeBytes(a);
	snprintf(d, sizeof(d), "%llu MB free", (unsigned long long)(free0 / MB));
	say(free0 > 0, "its VRAM", d);

	/* Nothing of the last owner: the CPU's buffers and the hidden ones. */
	uint64_t left = 0, looked = 0, n[8];
	for (int hidden = 0; hidden < 2; hidden++) {
		uint32_t kind = hidden ? kMinkarAMDGPUCreateHiddenBuffer : kMinkarAMDGPUCreateBuffer;
		uint64_t s = make(a, kMinkarAMDGPUCreateSystemBuffer, 4 * MB), r = make(b, kMinkarAMDGPUCreateSystemBuffer, 4 * MB);
		uint32_t *w = map(a, s), *q = map(b, r);
		if (w == NULL || q == NULL) {
			say(0, "system buffers to look through", "");
			return bad;
		}
		for (uint64_t i = 0; i < MB; i++)
			w[i] = 0xa5a5a5a5;
		for (int i = 0; i < 8; i++) {
			n[i] = make(a, kind, 4 * MB);
			(void)copy(a, n[i], 0, s, 0, 4 * MB, NULL);
		}
		for (int i = 0; i < 8; i++)
			(void)call(a, kMinkarAMDGPUDestroyBuffer, NULL, 0, 1, n[i], 0, 0, 0, 0);
		for (int i = 0; i < 8; i++) {
			n[i] = make(b, kind, 4 * MB);
			if (n[i] == 0 || copy(b, r, 0, n[i], 0, 4 * MB, NULL) != KERN_SUCCESS)
				continue;
			for (uint64_t j = 0; j < MB; j++)
				left += q[j] != 0;
			looked += MB;
		}
		for (int i = 0; i < 8; i++)
			(void)call(b, kMinkarAMDGPUDestroyBuffer, NULL, 0, 1, n[i], 0, 0, 0, 0);
		(void)call(a, kMinkarAMDGPUDestroyBuffer, NULL, 0, 1, s, 0, 0, 0, 0);
		(void)call(b, kMinkarAMDGPUDestroyBuffer, NULL, 0, 1, r, 0, 0, 0, 0);
	}
	snprintf(d, sizeof(d), "%llu of %llu words not zero", (unsigned long long)left, (unsigned long long)looked);
	say(left == 0 && looked == 16 * MB, "a new buffer shows nothing of its last owner", d);
	snprintf(d, sizeof(d), "%lld KB", (long long)(free0 - freeBytes(a)) / 1024);
	say(freeBytes(a) == free0, "and all of it comes back", d);

	/* Copies. */
	uint64_t wrong = roundTrip(a, 1, 16 * MB, ns);
	snprintf(d, sizeof(d), "%llu words wrong; %llu, %llu and %llu MB/s", (unsigned long long)wrong,
	    (unsigned long long)(ns[0] ? 16 * MB * 1000 / ns[0] : 0), (unsigned long long)(ns[1] ? 16 * MB * 1000 / ns[1] : 0),
	    (unsigned long long)(ns[2] ? 16 * MB * 1000 / ns[2] : 0));
	say(wrong == 0, "16 MB: system memory, hidden VRAM, VRAM, system memory", d);
	uint32_t *mine = mmap(NULL, 1 * MB, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
	uint64_t v = make(a, kMinkarAMDGPUCreateBuffer, 1 * MB), im = 0;
	for (uint64_t i = 0; i < MB / 4; i++)
		mine[i] = word(7, i);
	if (call(a, kMinkarAMDGPUImportMemory, out, 2, 2, (uintptr_t)mine, 1 * MB, 0, 0, 0) == KERN_SUCCESS)
		im = out[0];
	kern_return_t r1 = copy(a, v, 0, im, 0, 1 * MB, NULL);
	memset(mine, 0, 1 * MB);
	kern_return_t r2 = copy(a, im, 0, v, 0, 1 * MB, NULL);
	wrong = 0;
	for (uint64_t i = 0; i < MB / 4; i++)
		wrong += mine[i] != word(7, i);
	say(im != 0 && r1 == 0 && r2 == 0 && wrong == 0, "the program's own memory, out and back", "");

	/* What is refused. */
	say(copy(b, v, 0, v, 4096, 4096, NULL) != KERN_SUCCESS, "another client's buffer", "refused");
	say(copy(a, v, 0, v, 1 * MB - 4096, 8192, NULL) != KERN_SUCCESS && copy(a, v, ~0ull - 4095, v, 0, 8192, NULL) != KERN_SUCCESS &&
	    copy(a, v, 4096, v, 0, ~0ull - 4095, NULL) != KERN_SUCCESS, "ranges outside a buffer", "refused");
	say(make(a, kMinkarAMDGPUCreateBuffer, 0) == 0 && make(a, kMinkarAMDGPUCreateBuffer, ~0ull) == 0 &&
	    make(a, kMinkarAMDGPUCreateHiddenBuffer, 1ull << 40) == 0 && make(a, kMinkarAMDGPUCreateSystemBuffer, 1ull << 40) == 0,
	    "sizes there cannot be", "refused");
	say(call(a, kMinkarAMDGPUImportMemory, out, 2, 2, 0xffffff8000000000ull, 4096, 0, 0, 0) != KERN_SUCCESS,
	    "the kernel's memory as the program's", "refused");
	say(call(a, kMinkarAMDGPUSubmitGFX, out, 1, 3, v, 0, 8, 0, 0) != KERN_SUCCESS &&
	    call(a, kMinkarAMDGPUSubmitGFXVM, out, 2, 2, 0x100000, 8, 0, 0, 0) != KERN_SUCCESS &&
	    call(a, kMinkarAMDGPUFlip, out, 1, 1, v, 0, 0, 0, 0) != KERN_SUCCESS, "commands of the program's own", "refused");

	/* Address spaces. */
	kern_return_t m1 = call(a, kMinkarAMDGPUMapBuffer, NULL, 0, 4, v, 0x100000, 0, 0, 0);
	kern_return_t m2 = call(a, kMinkarAMDGPUMapBuffer, NULL, 0, 4, im, 0x180000, 0, 0, 0);
	kern_return_t m3 = call(a, kMinkarAMDGPUMapBuffer, NULL, 0, 4, im, 0x40000000, 0, 0, 0);
	say(m1 == 0 && m2 != 0 && m3 == 0, "buffers at the program's own addresses, none over another", "");
	say(call(a, kMinkarAMDGPUMapBuffer, NULL, 0, 4, v, 0x200800, 0, 0, 0) != 0 &&
	    call(a, kMinkarAMDGPUMapBuffer, NULL, 0, 4, v, 1ull << 47, 0, 0, 0) != 0 &&
	    call(a, kMinkarAMDGPUMapBuffer, NULL, 0, 4, v, 0x800000, 4096, 1 * MB, 0) != 0 &&
	    call(a, kMinkarAMDGPUUnmapBuffer, NULL, 0, 1, 0x101000, 0, 0, 0, 0) != 0, "addresses there cannot be", "refused");
	io_connect_t more[16];
	int spaces = 1, refused = 0;
	for (int i = 0; i < 16; i++) {
		more[i] = openAs(gpu, kCheckClient);
		uint64_t x = make(more[i], kMinkarAMDGPUCreateBuffer, 4096);
		if (call(more[i], kMinkarAMDGPUMapBuffer, NULL, 0, 4, x, 0x100000, 0, 0, 0) == KERN_SUCCESS)
			spaces++;
		else
			refused++;
	}
	for (int i = 0; i < 16; i++)
		IOServiceClose(more[i]);
	snprintf(d, sizeof(d), "%d, and %d refused", spaces, refused);
	say(spaces == 15 && refused == 2, "address spaces for fifteen clients at once", d);
	uint64_t x = make(b, kMinkarAMDGPUCreateBuffer, 4096);
	say(call(b, kMinkarAMDGPUMapBuffer, NULL, 0, 4, x, 0x100000, 0, 0, 0) == KERN_SUCCESS, "and free again once they close", "");
	IOServiceClose(b);
	IOServiceClose(a);

	/* Clients that die with everything held. */
	a = openAs(gpu, kCheckClient);
	uint64_t before = freeBytes(a);
	int held = 0;
	for (int k = 0; k < 20; k++) {
		int fd[2];
		char ready = 0;
		(void)pipe(fd);
		if ((p = fork()) == 0) {
			io_connect_t e = openAs(again(), kCheckClient);
			uint64_t t[3];
			uint64_t h = make(e, kMinkarAMDGPUCreateHiddenBuffer, 32 * MB);
			(void)call(e, kMinkarAMDGPUMapBuffer, NULL, 0, 4, h, 0x10000000, 0, 0, 0);
			(void)write(fd[1], h != 0 ? "x" : "-", 1);
			for (;;)
				(void)roundTrip(e, 3, 1 * MB, t);
		}
		(void)read(fd[0], &ready, 1);
		held += ready == 'x';
		usleep(20000);
		kill(p, SIGKILL);
		waitpid(p, &status, 0);
		close(fd[0]);
		close(fd[1]);
	}
	for (int k = 0; k < 50 && freeBytes(a) != before; k++)
		usleep(20000);
	snprintf(d, sizeof(d), "%d held VRAM, %lld KB lost", held, (long long)(before - freeBytes(a)) / 1024);
	say(held == 20 && freeBytes(a) == before, "20 clients killed while they copy", d);

	/* Four at the same time. */
	pid_t kids[4];
	for (int k = 0; k < 4; k++)
		if ((kids[k] = fork()) == 0) {
			int failed = 0;
			gpu = again();
			for (int i = 0; i < 25 && !failed; i++) {
				io_connect_t e = openAs(gpu, kCheckClient);
				uint64_t t[3];
				failed = e == IO_OBJECT_NULL || roundTrip(e, 100 * (k + 1) + i, 2 * MB, t) != 0;
				IOServiceClose(e);
			}
			_exit(failed);
		}
	int failed = 0;
	for (int k = 0; k < 4; k++) {
		waitpid(kids[k], &status, 0);
		failed += !WIFEXITED(status) || WEXITSTATUS(status) != 0;
	}
	snprintf(d, sizeof(d), "%d of 4 with wrong data", failed);
	say(failed == 0, "four clients copying at the same time, 100 round trips", d);
	for (int k = 0; k < 50 && freeBytes(a) != before; k++)
		usleep(20000);
	say(freeBytes(a) == before, "nothing kept at the end", "");
	IOServiceClose(a);
	return bad;
}
