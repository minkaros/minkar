/*
 *  Copyright 2020 Advanced Micro Devices, Inc.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and associated documentation files (the "Software"),
 * to deal in the Software without restriction, including without limitation
 * the rights to use, copy, modify, merge, publish, distribute, sublicense,
 * and/or sell copies of the Software, and to permit persons to whom the
 * Software is furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL
 * THE COPYRIGHT HOLDER(S) OR AUTHOR(S) BE LIABLE FOR ANY CLAIM, DAMAGES OR
 * OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
 * ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
 * OTHER DEALINGS IN THE SOFTWARE.
 */

/*
 * The plane reader's times of a timing in use, from amdgpu's
 * dml_rq_dlg_get_dlg_params (display_rq_dlg_calc_30.c), not interlaced:
 * the next picture's start, in quarters of a line; a line, in 256ths of a
 * cycle of the hub's clock; and that clock against the pixels', in 2^19ths.
 */
#ifndef AMD_DCN30_PLANE_H
#define AMD_DCN30_PLANE_H

#define AMD_DCN30_HUB_KHZ	50000	/* dchub_ref_clock: half of the 100 MHz crystal */

static inline bool
amd_dcn30_plane_times(uint32_t htotal, uint32_t vblankStart, uint32_t pixelKHz, uint32_t times[3])
{
	if (htotal == 0 || htotal > 16384 || vblankStart == 0 || vblankStart > 16383 || pixelKHz < 25000)
		return false;
	times[0] = vblankStart << 2;
	times[1] = (uint32_t)(((uint64_t)AMD_DCN30_HUB_KHZ * htotal << 8) / pixelKHz);
	times[2] = (uint32_t)(((uint64_t)AMD_DCN30_HUB_KHZ << 19) / pixelKHz);
	return true;
}

/*
 * How many lines before the picture its preparation starts (VSTARTUP),
 * for the memory to change its clock in the blanking and the first lines
 * still be read in time: dml30's CalculatePrefetchSchedule with prefetch
 * mode 0, for a linear surface, one reader and up to 8 taps. False when
 * the blanking is too short: the memory must not change its clock then.
 */
#define AMD_DCN30_PREFETCH_QUARTERS	24	/* page tables 1/4, rows 2 * 1/2 (rounded), 5 lines: 6 lines */
#define AMD_DCN30_SWITCH_NS		410000	/* the change 404 us, urgent latency 4, Tcalc 2 */
#define AMD_DCN30_SETUP_PIXELS		1900	/* VUPDATE's offset and width, VREADY's offset, the scaler */

static inline bool
amd_dcn30_early_start(uint32_t htotal, uint32_t blankLines, uint32_t pixelKHz, uint32_t *lines)
{
	if (htotal == 0 || htotal > 16384 || pixelKHz < 25000)
		return false;
	uint64_t pixels = ((uint64_t)AMD_DCN30_SWITCH_NS * pixelKHz + 999999) / 1000000 + AMD_DCN30_SETUP_PIXELS;
	*lines = (uint32_t)((pixels + htotal - 1) / htotal) + AMD_DCN30_PREFETCH_QUARTERS / 4;
	return *lines + 1 <= blankLines;
}

#endif
