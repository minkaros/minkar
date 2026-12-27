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
 * AMD's firmware files for the graphics block of Navi 23 (GC 10.3) and its
 * copy engine: the parts of each and their type for the security processor,
 * in the order amdgpu gives them (amdgpu_ucode.h, amdgpu_rlc.c,
 * amdgpu_psp.c; MIT). The RLC's own comes last: with it the processor has
 * them all, and may start. Plain C, for the driver and its host test; a
 * part is within its file, or the file is refused.
 */

#ifndef _MINKAR_AMD_NV_FW_H
#define _MINKAR_AMD_NV_FW_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* psp_gfx_if.h, enum psp_gfx_fw_type. */
enum {
	NV_FW_CP_ME = 1, NV_FW_CP_PFP = 2, NV_FW_CP_CE = 3, NV_FW_CP_MEC = 4, NV_FW_RLC_V = 7, NV_FW_RLC_G = 8,
	NV_FW_SDMA0 = 9, NV_FW_RLC_LIST_GPM = 20, NV_FW_RLC_LIST_SRM = 21, NV_FW_RLC_LIST_CNTL = 22,
	NV_FW_RLC_P = 25, NV_FW_RLC_IRAM = 26, NV_FW_GLOBAL_TAP_DELAYS = 27, NV_FW_SE0_TAP_DELAYS = 28,
	NV_FW_SE1_TAP_DELAYS = 29, NV_FW_RLC_DRAM_BOOT = 48, NV_FW_SE2_TAP_DELAYS = 65, NV_FW_SE3_TAP_DELAYS = 66,
};

enum amd_nv_fw_file { NV_FILE_SDMA, NV_FILE_CE, NV_FILE_PFP, NV_FILE_ME, NV_FILE_MEC, NV_FILE_MEC2, NV_FILE_RLC, NV_FILES };
static const char *const amd_nv_fw_names[NV_FILES] = { "sdma", "ce", "pfp", "me", "mec", "mec2", "rlc" };

struct amd_nv_fw_part { uint32_t type, offset, bytes; };
#define NV_FW_MAX_PARTS 14

static inline uint32_t
nv_fw_word(const uint8_t *f, size_t at)
{
	return (uint32_t)f[at] | (uint32_t)f[at + 1] << 8 | (uint32_t)f[at + 2] << 16 | (uint32_t)f[at + 3] << 24;
}

static inline bool
nv_fw_add(struct amd_nv_fw_part *p, unsigned *n, size_t fileBytes, uint32_t type, uint32_t offset, uint32_t bytes)
{
	if (bytes == 0)
		return true;	/* not in this file: amdgpu skips it too */
	if (*n >= NV_FW_MAX_PARTS || (bytes & 3) != 0 || offset > fileBytes || bytes > fileBytes - offset)
		return false;
	p[*n].type = type;
	p[*n].offset = offset;
	p[(*n)++].bytes = bytes;
	return true;
}

/* A file's parts, in the order they are given; 0 when it is not one that
 * can be read. */
static inline unsigned
nv_fw_parts(enum amd_nv_fw_file which, const uint8_t *f, size_t bytes, struct amd_nv_fw_part p[NV_FW_MAX_PARTS])
{
	/* In amd_nv_fw_file's order: sdma, ce, pfp, me. */
	static const uint32_t cp[] = { NV_FW_SDMA0, NV_FW_CP_CE, NV_FW_CP_PFP, NV_FW_CP_ME };
	unsigned n = 0, major, minor;
	uint32_t header, size, array;
	bool ok = true;

	if (bytes < 44 || nv_fw_word(f, 0) != bytes)
		return 0;
	header = nv_fw_word(f, 4);
	major = f[8] | f[9] << 8;
	minor = f[10] | f[11] << 8;
	size = nv_fw_word(f, 20);
	array = nv_fw_word(f, 24);
	if (header > bytes)
		return 0;
	if (which != NV_FILE_RLC) {
		if (major != 1)
			return 0;
		if (which == NV_FILE_MEC || which == NV_FILE_MEC2) {
			/* Without its jump table (jt_size, in words), which the
			 * processor takes from the firmware itself. */
			uint32_t table = nv_fw_word(f, 40);

			if (table > size / 4)
				return 0;
			return nv_fw_add(p, &n, bytes, NV_FW_CP_MEC, array, size - table * 4) ? n : 0;
		}
		return nv_fw_add(p, &n, bytes, cp[which], array, size) ? n : 0;
	}
	/* rlc_firmware_header_v2_4: each version adds pairs of size and offset. */
	if (major != 2 || minor < 2 || minor > 4 || header < (minor == 2 ? 172u : minor == 3 ? 204u : 244u))
		return 0;
#define PART(type, at)	ok = ok && nv_fw_add(p, &n, bytes, type, nv_fw_word(f, (at) + 4), nv_fw_word(f, at))
	if (minor >= 4) {
		PART(NV_FW_GLOBAL_TAP_DELAYS, 204);
		PART(NV_FW_SE0_TAP_DELAYS, 212);
		PART(NV_FW_SE1_TAP_DELAYS, 220);
		PART(NV_FW_SE2_TAP_DELAYS, 228);
		PART(NV_FW_SE3_TAP_DELAYS, 236);
	}
	PART(NV_FW_RLC_LIST_CNTL, 116);
	PART(NV_FW_RLC_LIST_GPM, 132);
	PART(NV_FW_RLC_LIST_SRM, 148);
	PART(NV_FW_RLC_IRAM, 156);
	PART(NV_FW_RLC_DRAM_BOOT, 164);
	if (minor >= 3) {
		PART(NV_FW_RLC_P, 180);
		PART(NV_FW_RLC_V, 196);
	}
#undef PART
	ok = ok && nv_fw_add(p, &n, bytes, NV_FW_RLC_G, array, size);
	return ok ? n : 0;
}

#endif
