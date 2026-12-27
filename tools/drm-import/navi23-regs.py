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
navi23-regs.py: the memory hub registers MinkarDRM uses on Navi 23 (the
RX 6600), as numbers, from drm-kmod's amdgpu (MIT) at the version
dist/FILES pins. The graphics hub (GC 10.3) and the system's (MMHUB 2.1)
have the same registers under two prefixes: one structure, filled for
each, with every register's dword index in the register window (its
block's segment base, from dimgrey_cavefish_ip_offset.h, plus its
offset). The fields must be the same in both, or this stops. Written,
with the source's MIT notice, to amdgpu/amd_nv_hub_regs.h.

    navi23-regs.py [--source DIR] [--check]
"""

import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DRM = os.path.join(HERE, '..', '..', 'Kernel', 'Extensions', 'MinkarDRM')
OUT = os.path.join(DRM, 'amdgpu', 'amd_nv_hub_regs.h')

# name, base, offsets, masks, defaults, prefixes of the VM and MC registers
HUBS = [
    ('gfxhub', 'GC_BASE', 'gc/gc_10_3_0', 'GCVM_', 'GCMC_'),
    ('mmhub', 'MMHUB_BASE', 'mmhub/mmhub_2_0_0', 'MMVM_', 'MMMC_'),
]
REGS = [
    'MC_VM_FB_LOCATION_BASE', 'MC_VM_FB_LOCATION_TOP', 'MC_VM_FB_OFFSET',
    'MC_VM_AGP_BASE', 'MC_VM_AGP_BOT', 'MC_VM_AGP_TOP',
    'MC_VM_SYSTEM_APERTURE_LOW_ADDR', 'MC_VM_SYSTEM_APERTURE_HIGH_ADDR',
    'MC_VM_SYSTEM_APERTURE_DEFAULT_ADDR_LSB', 'MC_VM_SYSTEM_APERTURE_DEFAULT_ADDR_MSB',
    'MC_VM_MX_L1_TLB_CNTL',
    'VM_L2_CNTL', 'VM_L2_CNTL2', 'VM_L2_CNTL3', 'VM_L2_CNTL4', 'VM_L2_CNTL5',
    'VM_L2_PROTECTION_FAULT_CNTL', 'VM_L2_PROTECTION_FAULT_CNTL2',
    'VM_L2_PROTECTION_FAULT_STATUS',
    'VM_L2_PROTECTION_FAULT_ADDR_LO32', 'VM_L2_PROTECTION_FAULT_ADDR_HI32',
    'VM_L2_PROTECTION_FAULT_DEFAULT_ADDR_LO32', 'VM_L2_PROTECTION_FAULT_DEFAULT_ADDR_HI32',
    'VM_L2_CONTEXT1_IDENTITY_APERTURE_LOW_ADDR_LO32', 'VM_L2_CONTEXT1_IDENTITY_APERTURE_LOW_ADDR_HI32',
    'VM_L2_CONTEXT1_IDENTITY_APERTURE_HIGH_ADDR_LO32', 'VM_L2_CONTEXT1_IDENTITY_APERTURE_HIGH_ADDR_HI32',
    'VM_L2_CONTEXT_IDENTITY_PHYSICAL_OFFSET_LO32', 'VM_L2_CONTEXT_IDENTITY_PHYSICAL_OFFSET_HI32',
    'VM_CONTEXT0_CNTL', 'VM_CONTEXT1_CNTL',
    'VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32', 'VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_HI32',
    'VM_CONTEXT0_PAGE_TABLE_START_ADDR_LO32', 'VM_CONTEXT0_PAGE_TABLE_START_ADDR_HI32',
    'VM_CONTEXT0_PAGE_TABLE_END_ADDR_LO32', 'VM_CONTEXT0_PAGE_TABLE_END_ADDR_HI32',
    'VM_INVALIDATE_ENG0_SEM', 'VM_INVALIDATE_ENG0_REQ', 'VM_INVALIDATE_ENG0_ACK',
    'VM_INVALIDATE_ENG0_ADDR_RANGE_LO32', 'VM_INVALIDATE_ENG0_ADDR_RANGE_HI32',
]
# How far a context's or an engine's registers are from the one before's.
STRIDES = [
    ('ctx_distance', 'VM_CONTEXT0_CNTL', 'VM_CONTEXT1_CNTL'),
    ('ctx_addr_distance', 'VM_CONTEXT0_PAGE_TABLE_BASE_ADDR_LO32', 'VM_CONTEXT1_PAGE_TABLE_BASE_ADDR_LO32'),
    ('eng_distance', 'VM_INVALIDATE_ENG0_REQ', 'VM_INVALIDATE_ENG1_REQ'),
    ('eng_addr_distance', 'VM_INVALIDATE_ENG0_ADDR_RANGE_LO32', 'VM_INVALIDATE_ENG1_ADDR_RANGE_LO32'),
]
# Registers of other blocks: the host data path's (the CPU's writes to
# VRAM through the window wait there until it is flushed).
OTHERS = [
    ('NBIO_BASE', 'nbio/nbio_2_3', 'BIF_BX_PF_HDP_MEM_COHERENCY_FLUSH_CNTL', 'HDP_MEM_COHERENCY_FLUSH_CNTL'),
    ('HDP_BASE', 'hdp/hdp_5_0_0', 'HDP_MISC_CNTL', 'HDP_MISC_CNTL'),
    ('HDP_BASE', 'hdp/hdp_5_0_0', 'HDP_READ_CACHE_INVALIDATE', 'HDP_READ_CACHE_INVALIDATE'),
]
# The copy engine (SDMA 5.2, its first instance), and what says that the
# graphics block has its firmware: fields after each name.
GC_REGS = [
    ('SDMA0_CNTL', ['TRAP_ENABLE', 'UTC_L1_ENABLE', 'MIDCMD_PREEMPT_ENABLE', 'AUTO_CTXSW_ENABLE']),
    ('SDMA0_SEM_WAIT_FAIL_TIMER_CNTL', []), ('SDMA0_STATUS_REG', ['IDLE']),
    ('SDMA0_STATUS1_REG', []),
    ('SDMA0_F32_CNTL', ['HALT']), ('SDMA0_FREEZE', ['FREEZE', 'FROZEN']),
    ('SDMA0_PHASE0_QUANTUM', ['UNIT', 'VALUE']), ('SDMA0_PHASE1_QUANTUM', []), ('SDMA0_PHASE2_QUANTUM', []),
    ('SDMA0_UTCL1_CNTL', ['RESP_MODE', 'REDO_DELAY']), ('SDMA0_UTCL1_PAGE', ['LLC_NOALLOC']),
    ('SDMA0_GFX_RB_CNTL', ['RB_ENABLE', 'RB_SIZE', 'RPTR_WRITEBACK_ENABLE']),
    ('SDMA0_GFX_RB_BASE', []), ('SDMA0_GFX_RB_BASE_HI', []),
    ('SDMA0_GFX_RB_RPTR', []), ('SDMA0_GFX_RB_RPTR_HI', []),
    ('SDMA0_GFX_RB_WPTR', []), ('SDMA0_GFX_RB_WPTR_HI', []),
    ('SDMA0_GFX_RB_WPTR_POLL_CNTL', ['F32_POLL_ENABLE']),
    ('SDMA0_GFX_RB_RPTR_ADDR_HI', []), ('SDMA0_GFX_RB_RPTR_ADDR_LO', []),
    ('SDMA0_GFX_IB_CNTL', ['IB_ENABLE']), ('SDMA0_GFX_DOORBELL', ['ENABLE']),
    ('SDMA0_GFX_DOORBELL_OFFSET', []), ('SDMA0_GFX_MINOR_PTR_UPDATE', []),
    ('SDMA0_GFX_RB_WPTR_POLL_ADDR_HI', []), ('SDMA0_GFX_RB_WPTR_POLL_ADDR_LO', []),
    ('GRBM_SOFT_RESET', ['SOFT_RESET_SDMA0']), ('GRBM_STATUS2', []), ('GRBM_SCRATCH_REG0', []), ('CP_STAT', []),
    ('RLC_RLCS_BOOTLOAD_STATUS', ['BOOTLOAD_COMPLETE']), ('RLC_SAFE_MODE', ['CMD', 'MESSAGE']),
]
# The interrupt ring (IH), and how the bus passes it on.
IH_REGS = [
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_CNTL', [
        'RB_ENABLE', 'RB_SIZE', 'RB_GPU_TS_ENABLE', 'WPTR_WRITEBACK_ENABLE', 'WPTR_OVERFLOW_ENABLE',
        'ENABLE_INTR', 'MC_SNOOP', 'RPTR_REARM', 'MC_RO', 'MC_VMID', 'MC_SPACE', 'WPTR_OVERFLOW_CLEAR']),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_BASE', []), ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_BASE_HI', []),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_RPTR', []),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_WPTR', ['RB_OVERFLOW']),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_WPTR_ADDR_HI', []),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_WPTR_ADDR_LO', []),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_DOORBELL_RPTR', []),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_CNTL_RING1', ['RB_USED_INT_THRESHOLD']),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_RB_CNTL_RING2', ['RB_USED_INT_THRESHOLD']),
    ('OSSSYS_BASE', 'oss/osssys_5_0_0', 'IH_CNTL2', [
        'SELF_IV_FORCE_WPTR_UPDATE_TIMEOUT', 'SELF_IV_FORCE_WPTR_UPDATE_ENABLE']),
    ('NBIO_BASE', 'nbio/nbio_2_3', 'INTERRUPT_CNTL', ['IH_DUMMY_RD_OVERRIDE', 'IH_REQ_NONSNOOP_EN']),
    ('NBIO_BASE', 'nbio/nbio_2_3', 'INTERRUPT_CNTL2', []),
    ('NBIO_BASE', 'nbio/nbio_2_3', 'BIF_IH_DOORBELL_RANGE', ['SIZE']),
]
DEFAULTS = ['VM_L2_CNTL3', 'VM_L2_CNTL4', 'VM_L2_CNTL5']
FIELDS = {
    'MC_VM_FB_LOCATION_BASE': ['FB_BASE'], 'MC_VM_FB_LOCATION_TOP': ['FB_TOP'],
    'MC_VM_MX_L1_TLB_CNTL': ['ENABLE_L1_TLB', 'SYSTEM_ACCESS_MODE', 'ENABLE_ADVANCED_DRIVER_MODEL',
                             'SYSTEM_APERTURE_UNMAPPED_ACCESS', 'MTYPE'],
    'VM_L2_CNTL': ['ENABLE_L2_CACHE', 'ENABLE_L2_FRAGMENT_PROCESSING',
                   'ENABLE_DEFAULT_PAGE_OUT_TO_SYSTEM_MEMORY', 'L2_PDE0_CACHE_TAG_GENERATION_MODE',
                   'PDE_FAULT_CLASSIFICATION', 'CONTEXT1_IDENTITY_ACCESS_MODE',
                   'IDENTITY_MODE_FRAGMENT_SIZE'],
    'VM_L2_CNTL2': ['INVALIDATE_ALL_L1_TLBS', 'INVALIDATE_L2_CACHE'],
    'VM_L2_CNTL3': ['BANK_SELECT', 'L2_CACHE_BIGK_FRAGMENT_SIZE'],
    'VM_L2_CNTL4': ['VMC_TAP_PDE_REQUEST_PHYSICAL', 'VMC_TAP_PTE_REQUEST_PHYSICAL'],
    'VM_L2_CNTL5': ['L2_CACHE_SMALLK_FRAGMENT_SIZE'],
    'VM_L2_PROTECTION_FAULT_CNTL': ['RANGE_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'PDE0_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'PDE1_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'PDE2_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'TRANSLATE_FURTHER_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'NACK_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'DUMMY_PAGE_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'VALID_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'READ_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'WRITE_PROTECTION_FAULT_ENABLE_DEFAULT',
                                    'EXECUTE_PROTECTION_FAULT_ENABLE_DEFAULT'],
    'VM_L2_PROTECTION_FAULT_CNTL2': ['ACTIVE_PAGE_MIGRATION_PTE_READ_RETRY'],
    'VM_L2_PROTECTION_FAULT_STATUS': ['MORE_FAULTS', 'WALKER_ERROR', 'PERMISSION_FAULTS',
                                      'MAPPING_ERROR', 'CID', 'RW', 'VMID'],
    'VM_CONTEXT0_CNTL': ['ENABLE_CONTEXT', 'PAGE_TABLE_DEPTH', 'RETRY_PERMISSION_OR_INVALID_PAGE_FAULT'],
    'VM_CONTEXT1_CNTL': ['ENABLE_CONTEXT', 'PAGE_TABLE_DEPTH', 'PAGE_TABLE_BLOCK_SIZE',
                         'RETRY_PERMISSION_OR_INVALID_PAGE_FAULT',
                         'RANGE_PROTECTION_FAULT_ENABLE_DEFAULT',
                         'DUMMY_PAGE_PROTECTION_FAULT_ENABLE_DEFAULT',
                         'PDE0_PROTECTION_FAULT_ENABLE_DEFAULT',
                         'VALID_PROTECTION_FAULT_ENABLE_DEFAULT',
                         'READ_PROTECTION_FAULT_ENABLE_DEFAULT',
                         'WRITE_PROTECTION_FAULT_ENABLE_DEFAULT',
                         'EXECUTE_PROTECTION_FAULT_ENABLE_DEFAULT'],
    'VM_INVALIDATE_ENG0_REQ': ['PER_VMID_INVALIDATE_REQ', 'FLUSH_TYPE', 'INVALIDATE_L2_PTES',
                               'INVALIDATE_L2_PDE0', 'INVALIDATE_L2_PDE1', 'INVALIDATE_L2_PDE2',
                               'INVALIDATE_L1_PTES', 'CLEAR_PROTECTION_FAULT_STATUS_ADDR'],
}


def defines(path):
    out = {}
    for m in re.finditer(r'^#define\s+(\w+)\s+(0x[0-9A-Fa-f]+|\d+)L?\b', open(path).read(), re.M):
        out[m.group(1)] = int(m.group(2), 0)
    return out


def run(source):
    inc = os.path.join(source, 'drivers', 'gpu', 'drm', 'amd', 'include')
    bases = defines(os.path.join(inc, 'dimgrey_cavefish_ip_offset.h'))
    hubs, fields = [], None
    for hub, base, files, vm, mc in HUBS:
        path = os.path.join(inc, 'asic_reg', files)
        offsets, masks, reset = (defines(path + s) for s in ('_offset.h', '_sh_mask.h', '_default.h'))

        def real(name):
            return (mc + name[3:]) if name.startswith('MC_') else (vm + name[3:])

        def index(name):
            n = 'mm' + real(name)
            if n not in offsets:
                sys.exit('navi23-regs: no %s' % n)
            return bases['%s__INST0_SEG%d' % (base, offsets[n + '_BASE_IDX'])] + offsets[n]

        values = [(r, index(r)) for r in REGS]
        values += [(n, index(b) - index(a)) for n, a, b in STRIDES]
        values += [(r + '_DEFAULT', reset['mm' + real(r) + '_DEFAULT']) for r in DEFAULTS]
        hubs.append((hub, values))
        mine = []
        for r, names in FIELDS.items():
            for f in names:
                n = '%s__%s' % (real(r), f)
                if n + '_MASK' not in masks:
                    sys.exit('navi23-regs: no %s_MASK' % n)
                mine.append(('%s__%s' % (r, f), masks[n + '__SHIFT'], masks[n + '_MASK']))
        if fields is not None and mine != fields:
            sys.exit('navi23-regs: the hubs differ: %s' % [a for a, b in zip(mine, fields) if a != b])
        fields = mine
    others = []
    for base, files, name, short in OTHERS:
        offsets = defines(os.path.join(inc, 'asic_reg', files + '_offset.h'))
        others.append((short, bases['%s__INST0_SEG%d' % (base, offsets['mm' + name + '_BASE_IDX'])] + offsets['mm' + name]))
    path = os.path.join(inc, 'asic_reg', 'gc', 'gc_10_3_0')
    offsets, masks = defines(path + '_offset.h'), defines(path + '_sh_mask.h')
    for name, names in GC_REGS:
        others.append((name, bases['GC_BASE__INST0_SEG%d' % offsets['mm' + name + '_BASE_IDX']] + offsets['mm' + name]))
        for f in names:
            n = '%s__%s' % (name, f)
            fields.append((n, masks[n + '__SHIFT'], masks[n + '_MASK']))
    for base, files, name, names in IH_REGS:
        path = os.path.join(inc, 'asic_reg', files)
        offsets, masks = defines(path + '_offset.h'), defines(path + '_sh_mask.h')
        others.append((name, bases['%s__INST0_SEG%d' % (base, offsets['mm' + name + '_BASE_IDX'])] + offsets['mm' + name]))
        for f in names:
            n = '%s__%s' % (name, f)
            fields.append((n, masks[n + '__SHIFT'], masks[n + '_MASK']))
    notice = open(os.path.join(inc, 'asic_reg', 'gc', 'gc_10_3_0_offset.h')).read()
    return hubs, fields, others, notice[:notice.index('*/') + 2]


def header(hubs, fields, others, notice, version):
    out = [notice, '', '/*',
           ' * Navi 23\'s memory hubs (GC 10.3 and MMHUB 2.1), as numbers: generated',
           ' * by tools/drm-import/navi23-regs.py from drm-kmod %s' % version,
           ' * (dimgrey_cavefish_ip_offset.h, gc_10_3_0, mmhub_2_0_0, osssys_5_0_0 and nbio_2_3: each',
           ' * register\'s dword index in the register window; the fields, the same',
           ' * in both), under the notice above. Do not edit: run the tool again.',
           ' */', '',
           '#ifndef _MINKAR_AMD_NV_HUB_REGS_H', '#define _MINKAR_AMD_NV_HUB_REGS_H', '',
           '#include <stdint.h>', '', 'struct amd_nv_hub {']
    out += ['\tuint32_t %s;' % n for n, _ in hubs[0][1]] + ['};', '']
    for hub, values in hubs:
        out.append('static const struct amd_nv_hub amd_nv_%s = {' % hub)
        out += ['\t.%s = 0x%05x,' % v for v in values] + ['};', '']
    out.append('/* The host data path; the copy engine, the graphics block; interrupts. */')
    out += ['#define mmNV_%s\t0x%05x' % v for v in others] + ['']
    out.append('/* Fields: shift and mask. */')
    for n, shift, mask in fields:
        out += ['#define NV_%s__SHIFT\t%d' % (n, shift), '#define NV_%s_MASK\t0x%08xu' % (n, mask)]
    return '\n'.join(out + ['', '#endif', ''])


def main(argv):
    p = argparse.ArgumentParser(description='Writes amdgpu/amd_nv_hub_regs.h.')
    p.add_argument('--source', default=os.environ.get('MINKAR_DRM_SOURCE'))
    p.add_argument('--check', action='store_true')
    args = p.parse_args(argv)
    if args.source is None:
        sys.exit('navi23-regs: no source (--source or $MINKAR_DRM_SOURCE)')
    version = None
    for line in open(os.path.join(DRM, 'dist', 'FILES')):
        if line.startswith('version '):
            version = line.split()[1]
    text = header(*run(args.source), version)
    if args.check:
        same = os.path.exists(OUT) and open(OUT).read() == text
        print('navi23-regs: %s' % ('matches the source' if same else 'differs from the source'))
        return 0 if same else 1
    open(OUT, 'w').write(text)
    print('navi23-regs: wrote %s' % os.path.relpath(OUT))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
