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
 * The VBIOS's tables of the newer format (atomfirmware.h, MIT; Navi 23's):
 * the display paths of the object table, each with its connector, its
 * encoder and the DDC and hot-plug records, and the DIG transmitter
 * control table (v1.6), as amdgpu's bios_parser2.c and command_table2.c
 * use them; and the card's memory and clocks, as amdgpu_atomfirmware.c does.
 */

#include "amdgpu.h"
#include "atomfirmware.h"
#include "atom_glue.h"

#define DATA_TABLE(name) \
	(int)(offsetof(struct atom_master_list_of_data_tables_v2_1, name) / sizeof(uint16_t))
#define CMD_TABLE(name) \
	(int)(offsetof(struct atom_master_list_of_command_functions_v2_1, name) / sizeof(uint16_t))

/* The records after offset (from the object table's start): the DDC's and
 * the hot-plug pin's. */
static void
records(const uint8_t *bios, uint32_t size, uint32_t at, struct minkar_atom_fw_path *p)
{
	for (int i = 0; i < 32 && at + sizeof(struct atom_common_record_header) <= size; i++) {
		const struct atom_common_record_header *h =
		    (const struct atom_common_record_header *)(bios + at);
		if (h->record_type == ATOM_RECORD_END_TYPE || h->record_size == 0 ||
		    at + h->record_size > size)
			break;
		if (h->record_type == ATOM_I2C_RECORD_TYPE &&
		    h->record_size >= sizeof(struct atom_i2c_record))
			p->i2c_id = ((const struct atom_i2c_record *)h)->i2c_id;
		if (h->record_type == ATOM_HPD_INT_RECORD_TYPE &&
		    h->record_size >= sizeof(struct atom_hpd_int_record))
			p->hpd_pin = ((const struct atom_hpd_int_record *)h)->pin_id;
		at += h->record_size;
	}
}

int
minkar_atom_fw_paths(struct minkar_atom *a, struct minkar_atom_fw_path *out, int max)
{
	uint16_t size, offset;
	uint8_t frev, crev;
	int n = 0;

	if (!minkar_atom_data_header(a, DATA_TABLE(displayobjectinfo), &size, &frev, &crev, &offset))
		return -1;
	const uint8_t *bios = minkar_atom_bios(a);
	uint32_t limit = (uint32_t)offset + size + 4096;	/* records may follow the table */
	if (frev != 1 || (crev != 4 && crev != 5))
		return -2;
	const struct display_object_info_table_v1_4 *t =
	    (const struct display_object_info_table_v1_4 *)(bios + offset);
	for (int i = 0; i < t->number_of_path && n < max; i++) {
		struct minkar_atom_fw_path *p = &out[n];
		uint16_t display, encoder, tag, recordOffset;
		memset(p, 0, sizeof(*p));
		if (crev == 4) {
			const struct atom_display_object_path_v2 *o = &t->display_path[i];
			display = o->display_objid;
			encoder = o->encoderobjid;
			tag = o->device_tag;
			recordOffset = o->disp_recordoffset;
		} else {
			const struct atom_display_object_path_v3 *o =
			    &((const struct display_object_info_table_v1_5 *)t)->display_path[i];
			display = o->display_objid;
			encoder = o->encoderobjid;
			tag = o->device_tag;
			recordOffset = o->disp_recordoffset;
		}
		p->connector = le16_to_cpu(display);
		p->encoder = le16_to_cpu(encoder);
		p->device_tag = le16_to_cpu(tag);
		p->i2c_id = 0;
		p->hpd_pin = 0xff;
		records(bios, limit, (uint32_t)offset + le16_to_cpu(recordOffset), p);
		n++;
	}
	return n;
}

int
minkar_atom_fw_transmitter(struct minkar_atom *a, const struct minkar_atom_fw_transmitter_args *t)
{
	union {
		struct dig_transmitter_control_ps_allocation_v1_6 ps;
		uint32_t dwords[(sizeof(struct dig_transmitter_control_ps_allocation_v1_6) + 3) / 4];
	} u;
	uint8_t frev, crev;

	if (!minkar_atom_cmd_header(a, CMD_TABLE(dig1transmittercontrol), &frev, &crev))
		return -1;
	if (crev != 6)
		return -2;
	memset(&u, 0, sizeof(u));
	u.ps.param.phyid = t->phy;
	u.ps.param.action = t->action;
	u.ps.param.mode_laneset.digmode = t->digmode;
	u.ps.param.lanenum = t->lanes;
	u.ps.param.symclk_10khz = cpu_to_le32(t->symclk_10khz);
	u.ps.param.hpdsel = t->hpdsel;
	u.ps.param.digfe_sel = t->digfe_sel;
	u.ps.param.connobj_id = t->connobj_id;
	return minkar_atom_execute(a, CMD_TABLE(dig1transmittercontrol), u.dwords, sizeof(u.ps));
}

/* A data table of at least bytes, or NULL; its version in frev and crev. */
static const void *
table(struct minkar_atom *a, int index, size_t bytes, uint8_t *frev, uint8_t *crev, uint16_t *size)
{
	uint16_t offset;

	if (!minkar_atom_data_header(a, index, size, frev, crev, &offset) || *size < bytes)
		return NULL;
	return minkar_atom_bios(a) + offset;
}

void
minkar_atom_fw_board(struct minkar_atom *a, minkar_reg_read_t read, void *gpu,
    struct minkar_atom_fw_board *out)
{
	uint8_t frev, crev;
	uint16_t size;

	memset(out, 0, sizeof(*out));
	const struct atom_firmware_info_v3_1 *f = table(a, DATA_TABLE(firmwareinfo), sizeof(*f), &frev, &crev, &size);
	if (f == NULL || frev != 3 || crev < 1 || crev > 4)
		return;		/* 3.5 has no clocks, and is not this chip's */
	out->engine_clock = le32_to_cpu(f->bootup_sclk_in10khz);
	out->memory_clock = le32_to_cpu(f->bootup_mclk_in10khz);
	uint32_t scratch = le32_to_cpu(f->bios_scratch_reg_startaddr);

	/* amdgpu's order: the SMU's table, and then the graphics block's, which
	 * wins from Navi on; here only when it says one. */
	const struct atom_smu_info_v3_1 *s = table(a, DATA_TABLE(smu_info),	/* the start of all of 3.x */
	    offsetof(struct atom_smu_info_v3_1, core_refclk_10khz) + 4, &frev, &crev, &size);
	if (s != NULL && frev == 3)
		out->reference_clock = le32_to_cpu(s->core_refclk_10khz);
	out->smu_table = s != NULL ? frev << 8 | crev : 0;
	const struct atom_gfx_info_v2_2 *g = table(a, DATA_TABLE(gfx_info), sizeof(*g), &frev, &crev, &size);
	out->gfx_table = g != NULL ? frev << 8 | crev : 0;
	if (g != NULL && frev == 2 && crev >= 2 && crev != 6 && g->rlc_gpu_timer_refclk != 0)
		out->reference_clock = le32_to_cpu(g->rlc_gpu_timer_refclk);

	/* The modules the board may have, one after another, each with its
	 * size; the firmware left which one it has in a scratch register. The
	 * header is the same in 2.3 to 2.6, and so is what is read of a module
	 * in 2.3, 2.4 and 2.6. */
	const size_t head = offsetof(struct atom_vram_info_header_v2_3, vram_module);
	const struct atom_vram_info_header_v2_3 *v = table(a, DATA_TABLE(vram_info), head, &frev, &crev, &size);
	out->vram_table = v != NULL ? frev << 8 | crev : 0;
	if (v == NULL || frev != 2 || crev < 3 || crev > 6)
		return;
	const bool v11 = crev == 5;
	const size_t least = v11 ? sizeof(struct atom_vram_module_v11) : crev == 4 ?
	    sizeof(struct atom_vram_module_v10) : sizeof(struct atom_vram_module_v9);
	uint32_t module = read(gpu, scratch + 4) >> 16 & 0xff;
	size_t at = head;
	if (module > v->vram_module_num)
		module = 0;
	for (;; module--) {
		const uint8_t *m = (const uint8_t *)v + at;
		if (at + least > size)
			return;
		const struct atom_vram_module_v9 *m9 = (const void *)m;
		const struct atom_vram_module_v11 *m11 = (const void *)m;
		if (module == 0) {
			uint8_t width = v11 ? m11->channel_width : m9->channel_width;
			if (width < 8) {
				out->type = v11 ? m11->memory_type : m9->memory_type;
				out->width = (uint32_t)(v11 ? m11->channel_num : m9->channel_num) << width;
			}
			return;
		}
		uint16_t bytes = le16_to_cpu(v11 ? m11->vram_module_size : m9->vram_module_size);
		if (bytes == 0)
			return;
		at += bytes;
	}
}
