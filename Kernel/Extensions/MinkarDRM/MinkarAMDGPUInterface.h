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
 * MinkarAMDGPU's user client (ADR 0002, G2): what a program asks of an AMD
 * GPU through IOServiceOpen and IOConnectCall*. Shared by the driver and
 * its tools; the selectors and their scalars are the interface. Any
 * program opens it and works in its own buffers and GPU address space;
 * the selectors that reach past them say who may use them: administrators,
 * or programs signed with the org.minkar.gpu-client entitlement
 * (restricted: in the trust cache only), the window server.
 *
 *   Info		out: VRAM, free VRAM, the CPU's window on it (bytes)
 *   CreateBuffer	in: size; out: buffer (1 and up), its GPU address
 *			A buffer in VRAM the CPU can reach, its size rounded up
 *			to whole pages (as clients map it): IOConnectMapMemory64
 *			with the buffer as the memory type maps it.
 *   DestroyBuffer	in: buffer
 *   Copy		in: destination buffer and offset, source buffer and
 *			offset, bytes; out: nanoseconds from the submission
 *			to the fence. The DMA engine copies; the call returns
 *			once the fence has signalled.
 *   CreateSystemBuffer	in: size; out: buffer, its GPU address. A buffer in
 *			system memory (whole pages) the GPU reaches through the GART (when
 *			the driver turned it on: minkaramd_gart); mapped the
 *			same way, cached.
 *   ImportMemory	in: address, size (page-aligned, the caller's own
 *			memory, an IOSurface's for one); out: buffer, its GPU
 *			address. The pages are wired and put in the GART while
 *			the buffer lives; DestroyBuffer gives them back. It is
 *			not mapped again (the caller has it).
 *   CopyToScanout	in: source buffer and offset, offset into the
 *			framebuffer the display shows, bytes; out: nanoseconds.
 *			The DMA engine copies into the scanout (the window
 *			server's present); the range must lie in it. With
 *			the gpu-client entitlement (or as an administrator).
 *   CreateSharedBuffer	in: size; out: buffer, its GPU address, its name.
 *			A VRAM buffer other clients may hold too: its VRAM is
 *			freed when the last holder lets it go (IOSurfaces in
 *			VRAM: iosurfaced holds one for each). The name is 64
 *			random bits: a client holds the buffer only if its
 *			maker gave it the name (no one can guess it).
 *   RetainSharedBuffer	in: name; out: buffer, its GPU address, size.
 *   AUXTransaction	in: AUX channel, HPD (0-5), request, address, size;
 *			out: bytes or a negative errno, the reply byte, the
 *			interpreter's result, the data length, the first 8
 *			and next 8 bytes read. For bring-up (administrators).
 *			The structure output, if given, gets the registers the
 *			table read and wrote: pairs of (reg | write << 31, value).
 *   I2CRead		in: DDC line, slave (7-bit), offset, count (<= 16);
 *			out: 0 or a negative errno, the first 8 and next 8
 *			bytes. Writes the offset, then reads. For bring-up
 *			(administrators).
 *   ModeSet		in: stage (0 dividers, 1 PLL, 2 timing, 3 all; 4
 *			what a plug does: the EDID read again, the mode in use
 *			set again), the EDID mode's index (of the current
 *			size); out: result, dividers, the PLL's three
 *			registers, the refresh rate (mHz). Bring-up,
 *			administrators only.
 *   SubmitGFX		in: buffer, offset, dwords; out: nanoseconds from the
 *			submission to the fence. The graphics command processor
 *			runs the PM4 indirect buffer at that offset of the
 *			buffer (dword aligned, inside it), then the call
 *			returns once its fence has signalled. Administrators
 *			only: the buffer runs in the kernel's GPU address
 *			space and may write any register, until clients have
 *			address spaces of their own.
 *   MapBuffer		in: buffer, address, offset, bytes. That part of a
 *			buffer (VRAM, system or imported memory; bytes 0: all
 *			of it from offset; page aligned) at that address of
 *			the client's own GPU address space (64 GB, made at the
 *			first mapping; with the GART on); mappings do not
 *			overlap. A buffer's mappings go with it.
 *   UnmapBuffer	in: the address a mapping starts at.
 *   SubmitGFXVM	in: address, dwords; out: nanoseconds, the protection
 *			fault status (0: it touched only what the client maps).
 *			The graphics command processor runs the indirect buffer
 *			at that address of the client's address space (inside
 *			one of its mappings) in that space: what it reads and
 *			writes is what the client mapped; anything else faults
 *			to a scratch page.
 *   CreateHiddenBuffer	in: size; out: buffer, its GPU address. A buffer in
 *			VRAM the CPU does not reach (whole pages), anywhere in
 *			VRAM rather than in the CPU's window: it cannot be
 *			mapped for the CPU (Vulkan's device-local memory).
 *   Flip		in: buffer, or 0; out: nanoseconds waited. The
 *			display shows the buffer (VRAM, at least the current
 *			mode's rows of the framebuffer's pitch) from its next
 *			vertical blank, and the call returns once it does: the
 *			window server's page flip. 0 shows the framebuffer
 *			again, as does closing the client. With the gpu-client
 *			entitlement (or as an administrator).
 *   ReadRegister	in: dword index; out: its value. For bring-up
 *			(administrators): the register window only, reading
 *			only (no indexed registers, which take two writes).
 *
 * A client's buffers are freed when it closes or exits.
 */

#ifndef _MINKARAMDGPUINTERFACE_H
#define _MINKARAMDGPUINTERFACE_H

enum {
	kMinkarAMDGPUInfo,
	kMinkarAMDGPUCreateBuffer,
	kMinkarAMDGPUDestroyBuffer,
	kMinkarAMDGPUCopy,
	kMinkarAMDGPUReadRegister,
	kMinkarAMDGPUCreateSystemBuffer,
	kMinkarAMDGPUImportMemory,
	kMinkarAMDGPUCopyToScanout,
	kMinkarAMDGPUCreateSharedBuffer,
	kMinkarAMDGPURetainSharedBuffer,
	kMinkarAMDGPUAUXTransaction,
	kMinkarAMDGPUI2CRead,
	kMinkarAMDGPUModeSet,
	kMinkarAMDGPUSubmitGFX,
	kMinkarAMDGPUMapBuffer,
	kMinkarAMDGPUUnmapBuffer,
	kMinkarAMDGPUSubmitGFXVM,
	kMinkarAMDGPUCreateHiddenBuffer,
	kMinkarAMDGPUFlip,
	kMinkarAMDGPUMethodCount
};

/* What the GPU may do with a buffer kMinkarAMDGPUMapBuffer maps, its fifth
 * input: amdgpu's AMDGPU_VM_PAGE_* bits. Without it, read and write. The
 * GCN cards' pages allow all three. */
enum {
	kMinkarAMDGPUMapReadable = 1 << 1,
	kMinkarAMDGPUMapWriteable = 1 << 2,
	kMinkarAMDGPUMapExecutable = 1 << 3
};

/* The type IOServiceOpen gives for a GPU still being brought up (Navi 23):
 * administrators and programs with the gpu-client entitlement may open it,
 * and only so. */
#define kMinkarAMDGPUCheckClient	0x4e56

/* The entitlement that lets a program present into the display's
 * framebuffer (CopyToScanout, Flip) without administrator rights. */
#define kMinkarGPUClientEntitlement	"org.minkar.gpu-client"

/* The most buffers a client holds at once (its tables grow up to it). */
#define kMinkarAMDGPUMaxBuffers	16384
/* The most mappings in a client's GPU address space. */
#define kMinkarAMDGPUMaxMappings	32768

#endif
