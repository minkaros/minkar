/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Hypervisor's types on x86-64.
 */

#ifndef _HYPERVISOR_HV_TYPES_H_
#define _HYPERVISOR_HV_TYPES_H_

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <mach/error.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The result of every function: a Mach error code. */
typedef mach_error_t hv_return_t;

/*
 * MINKAR-INTERFACE-UNSOURCED: the values of the hv_return_t constants
 * (HV_SUCCESS, HV_ERROR, HV_BUSY, HV_BAD_ARGUMENT, HV_NO_RESOURCES,
 * HV_NO_DEVICE, HV_DENIED, HV_UNSUPPORTED): the documentation gives their
 * names and meanings, not their numbers, so none is defined. Minkar's
 * kernel offers no virtualization to processes; every function fails with
 * Mach's KERN_NOT_SUPPORTED (<mach/kern_return.h>), never with success.
 */

typedef unsigned int hv_vcpuid_t;
typedef uint64_t hv_vm_options_t;
typedef uint64_t hv_vcpu_options_t;
typedef uint64_t hv_memory_flags_t;
typedef const void *hv_uvaddr_t;
typedef uint64_t hv_gpaddr_t;

/*
 * MINKAR-INTERFACE-UNSOURCED: the values of the register names
 * (HV_X86_RIP, HV_X86_RFLAGS, ...), of the VMX capability fields
 * (HV_VMX_CAP_PINBASED, ...), of the memory flags (HV_MEMORY_READ,
 * HV_MEMORY_WRITE, HV_MEMORY_EXEC) and of the options (HV_VM_DEFAULT,
 * HV_VCPU_DEFAULT): none is defined. The functions read no such value.
 */
typedef uint32_t hv_x86_reg_t;
typedef uint32_t hv_vmx_capability_t;

#ifdef __cplusplus
}
#endif

#endif
