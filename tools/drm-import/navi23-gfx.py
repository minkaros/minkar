#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions
# are met:
# 1. Redistributions of source code must retain the above copyright
#    notice, this list of conditions and the following disclaimer.
# 2. Redistributions in binary form must reproduce the above copyright
#    notice, this list of conditions and the following disclaimer in the
#    documentation and/or other materials provided with the distribution.
#
# THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
# ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
# ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
# FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
# DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
# OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
# HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
# LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
# OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
# SUCH DAMAGE.

"""
navi23-gfx.py: what MinkarDRM writes to start the graphics engine of Navi 23
(GC 10.3.4, the RX 6600), as numbers, from drm-kmod's amdgpu (MIT) at the
version dist/FILES pins: the registers by their dword index in the register
window, with their fields; gfx_v10_0.c's golden settings for this chip; and
the context registers' clear state (clearstate_gfx10.h). Written, with the
sources' MIT notice, to amdgpu/amd_nv_gfx_regs.h.

    navi23-gfx.py [--source DIR] [--check]
"""

import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DRM = os.path.join(HERE, '..', '..', 'Kernel', 'Extensions', 'MinkarDRM')
OUT = os.path.join(DRM, 'amdgpu', 'amd_nv_gfx_regs.h')
# The chips' own names of a register that moved, and how it is called here.
CHIP = ('_Sienna_Cichlid', '_gc_10_3')

# Fields after each name; the ones amd_nv_hub_regs.h has are not repeated.
REGS = [
    ('GRBM_CNTL', ['READ_TIMEOUT']), ('GRBM_STATUS', ['GUI_ACTIVE']),
    ('GRBM_GFX_CNTL', ['PIPEID', 'MEID', 'VMID', 'QUEUEID']),
    ('GRBM_GFX_INDEX', ['INSTANCE_BROADCAST_WRITES', 'SA_BROADCAST_WRITES', 'SE_BROADCAST_WRITES',
                        'SA_INDEX', 'SE_INDEX']),
    ('CC_RB_BACKEND_DISABLE', ['BACKEND_DISABLE']), ('GC_USER_RB_BACKEND_DISABLE', []),
    ('CC_GC_SHADER_ARRAY_CONFIG', ['INACTIVE_WGPS']), ('GC_USER_SHADER_ARRAY_CONFIG', ['INACTIVE_WGPS']),
    ('CGTS_TCC_DISABLE_gc_10_3', []), ('CGTS_USER_TCC_DISABLE_gc_10_3', []), ('GB_ADDR_CONFIG', []),
    ('GRBM_CAM_INDEX', []), ('GRBM_CAM_DATA', ['CAM_ADDR', 'CAM_REMAPADDR']), ('GRBM_CAM_DATA_UPPER', []),
    ('VGT_TF_RING_SIZE_UMD', []), ('VGT_TF_RING_SIZE_Sienna_Cichlid', []),
    ('VGT_TF_MEMORY_BASE_UMD', []), ('VGT_TF_MEMORY_BASE_Sienna_Cichlid', []),
    ('VGT_TF_MEMORY_BASE_HI_UMD', []), ('VGT_TF_MEMORY_BASE_HI_Sienna_Cichlid', []),
    ('VGT_HS_OFFCHIP_PARAM_UMD', []), ('VGT_HS_OFFCHIP_PARAM_Sienna_Cichlid', []),
    ('VGT_ESGS_RING_SIZE_UMD', []), ('VGT_ESGS_RING_SIZE_Sienna_Cichlid', []),
    ('VGT_GSVS_RING_SIZE_UMD', []), ('VGT_GSVS_RING_SIZE_Sienna_Cichlid', []),
    ('SPI_CONFIG_CNTL_REMAP', []), ('SPI_CONFIG_CNTL_Sienna_Cichlid', []),
    ('DB_RING_CONTROL', ['COUNTER_CONTROL']),
    ('SH_MEM_CONFIG', ['ADDRESS_MODE', 'ALIGNMENT_MODE', 'INITIAL_INST_PREFETCH']),
    ('SH_MEM_BASES', ['PRIVATE_BASE', 'SHARED_BASE']),
    ('GDS_VMID0_BASE', []), ('GDS_VMID0_SIZE', []), ('GDS_GWS_VMID0', []), ('GDS_OA_VMID0', []),
    ('RLC_CGTT_MGCG_OVERRIDE', ['GRBM_CGTT_SCLK_OVERRIDE', 'RLC_CGTT_SCLK_OVERRIDE', 'GFXIP_MGCG_OVERRIDE',
                                'GFXIP_MGLS_OVERRIDE', 'GFXIP_FGCG_OVERRIDE', 'ENABLE_CGTS_LEGACY']),
    ('CGTT_WD_CLK_CTRL', []), ('CGTT_VGT_CLK_CTRL', []), ('CGTT_IA_CLK_CTRL', []),
    ('RLC_CSIB_ADDR_HI', []), ('RLC_CSIB_ADDR_LO', []), ('RLC_CSIB_LENGTH', []),
    ('RLC_SPM_MC_CNTL', ['RLC_SPM_VMID']), ('RLC_SRM_CNTL', ['AUTO_INCR_ADDR', 'SRM_ENABLE']),
    ('CP_INT_CNTL_RING0', ['CNTX_BUSY_INT_ENABLE', 'CNTX_EMPTY_INT_ENABLE', 'CMP_BUSY_INT_ENABLE',
                           'GFX_IDLE_INT_ENABLE', 'TIME_STAMP_INT_ENABLE', 'PRIV_REG_INT_ENABLE',
                           'PRIV_INSTR_INT_ENABLE', 'OPCODE_ERROR_INT_ENABLE']),
    ('CP_ME_CNTL', ['ME_HALT', 'PFP_HALT', 'CE_HALT']),
    ('CP_MAX_CONTEXT', []), ('CP_DEVICE_ID', []), ('CP_RB_WPTR_DELAY', []), ('CP_RB_VMID', []),
    ('CP_RB0_CNTL', ['RB_BUFSZ', 'RB_BLKSZ']), ('CP_RB0_RPTR', []),
    ('CP_RB0_WPTR', []), ('CP_RB0_WPTR_HI', []), ('CP_RB0_RPTR_ADDR', []),
    ('CP_RB0_RPTR_ADDR_HI', []), ('CP_RB_RPTR_ADDR_HI', ['RB_RPTR_ADDR_HI']),
    ('CP_RB_WPTR_POLL_ADDR_LO', []), ('CP_RB_WPTR_POLL_ADDR_HI', []),
    ('CP_RB0_BASE', []), ('CP_RB0_BASE_HI', []), ('CP_RB_ACTIVE', []),
    ('CP_RB_DOORBELL_CONTROL', ['DOORBELL_EN']), ('CP_VMID_RESET', ['RESET_REQUEST', 'PIPE0_QUEUES']),
    ('SCRATCH_REG0', []), ('PA_SC_TILE_STEERING_OVERRIDE', []),
    ('GRBM_SOFT_RESET', ['SOFT_RESET_CP', 'SOFT_RESET_GFX']),
    ('CP_STALLED_STAT1', []), ('CP_STALLED_STAT2', []), ('CP_BUSY_STAT', []),
    ('CP_IB1_BASE_LO', []), ('CP_IB1_BASE_HI', []),
    ('CP_PFP_INSTR_PNTR', []), ('CP_ME_INSTR_PNTR', []), ('CP_CE_INSTR_PNTR', []), ('CP_MEC1_INSTR_PNTR', []),
    ('CP_MEC_CNTL_Sienna_Cichlid', []),
    # The ring's queue, as gfx_v10_0_gfx_mqd_init describes it.
    ('CP_GFX_MQD_BASE_ADDR', []), ('CP_GFX_MQD_BASE_ADDR_HI', []),
    ('CP_GFX_MQD_CONTROL', ['VMID', 'PRIV_STATE', 'CACHE_POLICY']), ('CP_GFX_HQD_VMID', []),
    ('CP_GFX_HQD_QUEUE_PRIORITY', ['PRIORITY_LEVEL']), ('CP_GFX_HQD_QUANTUM', ['QUANTUM_EN']),
    ('CP_GFX_HQD_BASE', []), ('CP_GFX_HQD_BASE_HI', []), ('CP_GFX_HQD_RPTR', []),
    ('CP_GFX_HQD_RPTR_ADDR', []), ('CP_GFX_HQD_RPTR_ADDR_HI', []),
    ('CP_GFX_HQD_CNTL', ['RB_BUFSZ', 'RB_BLKSZ']), ('CP_GFX_HQD_WPTR', []), ('CP_GFX_HQD_WPTR_HI', []),
    ('CP_GFX_HQD_ACTIVE', []),
    ('GC_CAC_IND_INDEX', []), ('GC_CAC_IND_DATA', []), ('DIDT_IND_INDEX', []), ('DIDT_IND_DATA', []),
    ('GC_THROTTLE_CTRL_Sienna_Cichlid', []),
]
# Registers behind an index, and fields under another name than their register's.
INDIRECT = ['PWRBRK_STALL_PATTERN_CTRL', 'DIDT_SQ_THROTTLE_CTRL']
FIELDS = [
    'PWRBRK_STALL_PATTERN_CTRL__PWRBRK_STEP_INTERVAL', 'PWRBRK_STALL_PATTERN_CTRL__PWRBRK_BEGIN_STEP',
    'PWRBRK_STALL_PATTERN_CTRL__PWRBRK_END_STEP', 'PWRBRK_STALL_PATTERN_CTRL__PWRBRK_THROTTLE_PATTERN_BIT_NUMS',
    'GC_THROTTLE_CTRL__PWRBRK_STALL_EN', 'GC_THROTTLE_CTRL__PATTERN_MODE', 'GC_THROTTLE_CTRL__RELEASE_STEP_INTERVAL',
    'DIDT_SQ_THROTTLE_CTRL__PWRBRK_STALL_EN', 'CGTS_TCC_DISABLE__TCC_DISABLE', 'CGTS_TCC_DISABLE__HI_TCC_DISABLE',
]
# The descriptor's fields (struct v10_gfx_mqd), as the index of their word.
MQD = ['cp_mqd_base_addr', 'cp_mqd_base_addr_hi', 'cp_gfx_hqd_active', 'cp_gfx_hqd_vmid',
       'cp_gfx_hqd_queue_priority', 'cp_gfx_hqd_quantum', 'cp_gfx_hqd_base', 'cp_gfx_hqd_base_hi',
       'cp_gfx_hqd_rptr', 'cp_gfx_hqd_rptr_addr', 'cp_gfx_hqd_rptr_addr_hi', 'cp_rb_wptr_poll_addr_lo',
       'cp_rb_wptr_poll_addr_hi', 'cp_rb_doorbell_control', 'cp_gfx_hqd_cntl', 'cp_gfx_hqd_wptr',
       'cp_gfx_hqd_wptr_hi', 'cp_gfx_mqd_control']
# The bus interface's: the memory's size and the chip's revision.
BUS = [('RCC_DEV0_EPF0_RCC_CONFIG_MEMSIZE', []), ('RCC_DEV0_EPF0_STRAP0', ['STRAP_ATI_REV_ID_DEV0_F0'])]
IN_HUB_REGS = ('GRBM_SOFT_RESET',)


def defines(*paths):
    out = {}
    for path in paths:
        for m in re.finditer(r'^#define\s+(\w+)\s+(0x[0-9A-Fa-f]+|\d+)L?\b', open(path).read(), re.M):
            out[m.group(1)] = int(m.group(2), 0)
    return out


def short(name):
    for c in CHIP:
        if name.endswith(c):
            return name[:-len(c)]
    return name


def run(source):
    amd = os.path.join(source, 'drivers', 'gpu', 'drm', 'amd')
    inc = os.path.join(amd, 'include')
    code = os.path.join(amd, 'amdgpu', 'gfx_v10_0.c')
    # The headers gfx_v10_0.c is compiled with: GC 10.1's, and in the file
    # itself what is elsewhere in GC 10.3.
    path = os.path.join(inc, 'asic_reg', 'gc', 'gc_10_1_0')
    bases = defines(os.path.join(inc, 'dimgrey_cavefish_ip_offset.h'))
    offsets, masks = defines(path + '_offset.h', code), defines(path + '_sh_mask.h', code)

    def index(name):
        return bases['GC_BASE__INST0_SEG%d' % offsets['mm' + name + '_BASE_IDX']] + offsets['mm' + name]

    regs, fields = [], []
    for name, names in REGS:
        if name not in IN_HUB_REGS:
            regs.append((short(name), index(name)))
        for f in names:
            n = '%s__%s' % (name, f)
            fields.append((n, masks[n + '__SHIFT'], masks[n + '_MASK']))
    fields += [(n, masks[n + '__SHIFT'], masks[n + '_MASK']) for n in FIELDS]
    bus = os.path.join(inc, 'asic_reg', 'nbio', 'nbio_2_3')
    where, bits = defines(bus + '_offset.h'), defines(bus + '_sh_mask.h')
    for name, names in BUS:
        regs.append((name, bases['NBIO_BASE__INST0_SEG%d' % where['mm' + name + '_BASE_IDX']] + where['mm' + name]))
        fields += [('%s__%s' % (name, f), bits['%s__%s__SHIFT' % (name, f)], bits['%s__%s_MASK' % (name, f)]) for f in names]
    regs += [(n + '_INDEX', offsets['ix' + n]) for n in INDIRECT]
    words = re.findall(r'^\s*uint32_t\s+(\w+);', re.search(
        r'struct v10_gfx_mqd\s*\{(.*?)\n\};', open(os.path.join(inc, 'v10_structs.h')).read(), re.S).group(1), re.M)
    mqd = [(n, words.index(n)) for n in MQD] + [('words', len(words))]
    text = open(code).read()
    m = re.search(r'golden_settings_gc_10_3_4\[\] = \{(.*?)\n\};', text, re.S)
    golden = [(short(n), index(n), int(a, 16), int(o, 16)) for n, a, o in re.findall(
        r'SOC15_REG_GOLDEN_VALUE\(GC, 0, mm(\w+),\s*(\w+),\s*(\w+)\)', m.group(1))]
    if len(golden) != m.group(1).count('SOC15_REG'):
        sys.exit('navi23-gfx: a golden setting is not understood')
    clear = open(os.path.join(amd, 'amdgpu', 'clearstate_gfx10.h')).read()
    arrays = {n: [int(v, 0) for v in re.findall(r'\b(0x[0-9a-fA-F]+|\d+)\s*,', re.sub(r'//[^\n]*', '', b))]
              for n, b in re.findall(r'(gfx10_SECT_CONTEXT_def_\d+)\[\] = \{(.*?)\};', clear, re.S)}
    state = []
    for n, reg, count in re.findall(r'\{(gfx10_SECT_CONTEXT_def_\d+), (0x\w+), (\d+) \}', clear):
        if len(arrays[n]) != int(count):
            sys.exit('navi23-gfx: %s has %d values, not %s' % (n, len(arrays[n]), count))
        state.append((int(reg, 16), arrays[n]))
    return regs, fields, mqd, golden, state, clear[:clear.index('*/') + 2]


def header(regs, fields, mqd, golden, state, notice, version):
    words = [w for reg, values in state for w in [reg, len(values)] + values]
    out = [notice, '', '/*',
           ' * Navi 23\'s graphics engine (GC 10.3.4), as numbers: generated by',
           ' * tools/drm-import/navi23-gfx.py from drm-kmod %s (gc_10_1_0,' % version,
           ' * gfx_v10_0.c, v10_structs.h and clearstate_gfx10.h), under the notice above. Do not',
           ' * edit: run the tool again.', ' */', '',
           '#ifndef _MINKAR_AMD_NV_GFX_REGS_H', '#define _MINKAR_AMD_NV_GFX_REGS_H', '',
           '#include <stdint.h>', '']
    out += ['#define mmNV_%s\t0x%05x' % r for r in regs] + ['', '/* Fields: shift and mask. */']
    for n, shift, mask in fields:
        out += ['#define NV_%s__SHIFT\t%d' % (n, shift), '#define NV_%s_MASK\t0x%08xu' % (n, mask)]
    out += ['', '/* A graphics queue\'s descriptor (struct v10_gfx_mqd): the word each field is. */', 'enum {']
    out += ['\tNV_MQD_%s = %d,' % f for f in mqd] + ['};']
    out += ['', '/* golden_settings_gc_10_3_4: register, the bits changed, their value. */',
            'static const uint32_t nv_gfx_golden[][3] = {']
    out += ['\t{ 0x%05x, 0x%08x, 0x%08x },\t/* %s */' % (i, a, o, n) for n, i, a, o in golden] + ['};', '']
    out += ['/* gfx10_cs_data: runs of context registers, each its first, how many and their values. */',
            'static const uint32_t nv_gfx_clear_state[%d] = {' % len(words)]
    out += ['\t' + ' '.join('0x%08x,' % w for w in words[i:i + 6]) for i in range(0, len(words), 6)] + ['};']
    return '\n'.join(out + ['', '#endif', ''])


def main(argv):
    p = argparse.ArgumentParser(description='Writes amdgpu/amd_nv_gfx_regs.h.')
    p.add_argument('--source', default=os.environ.get('MINKAR_DRM_SOURCE'))
    p.add_argument('--check', action='store_true')
    args = p.parse_args(argv)
    if args.source is None:
        sys.exit('navi23-gfx: no source (--source or $MINKAR_DRM_SOURCE)')
    version = None
    for line in open(os.path.join(DRM, 'dist', 'FILES')):
        if line.startswith('version '):
            version = line.split()[1]
    text = header(*run(args.source), version)
    if args.check:
        same = os.path.exists(OUT) and open(OUT).read() == text
        print('navi23-gfx: %s' % ('matches the source' if same else 'differs from the source'))
        return 0 if same else 1
    open(OUT, 'w').write(text)
    print('navi23-gfx: wrote %s' % os.path.relpath(OUT))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
