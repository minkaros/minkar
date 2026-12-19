/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Hypervisor's Intel VMX capabilities and a virtual CPU's VMCS fields.
 * With no virtual machine, there is no capability to read and no VMCS.
 */

#ifndef _HYPERVISOR_HV_VMX_H_
#define _HYPERVISOR_HV_VMX_H_

#include <Hypervisor/hv_types.h>

#ifdef __cplusplus
extern "C" {
#endif

hv_return_t hv_vmx_read_capability(hv_vmx_capability_t field, uint64_t *value);
hv_return_t hv_vmx_vcpu_read_vmcs(hv_vcpuid_t vcpu, uint32_t field, uint64_t *value);
hv_return_t hv_vmx_vcpu_write_vmcs(hv_vcpuid_t vcpu, uint32_t field, uint64_t value);

#ifdef __cplusplus
}
#endif

#endif
