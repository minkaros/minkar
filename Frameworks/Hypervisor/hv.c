/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See hv.h. Minkar's kernel offers no virtualization to processes, so no
 * virtual machine is ever made: each function fails without touching its
 * arguments, as the documentation describes for a machine without
 * hypervisor support. The failure is Mach's KERN_NOT_SUPPORTED, as
 * HV_UNSUPPORTED's value has no source (hv_types.h). Making a virtual
 * machine, the first step, says so once in the system log.
 */

#include <Hypervisor/Hypervisor.h>
#include <mach/kern_return.h>
#include <minkar/stub.h>

#define HV_NOT_HERE ((hv_return_t)KERN_NOT_SUPPORTED)

hv_return_t hv_vm_create(hv_vm_options_t flags) {
    (void)flags;
    MINKAR_STUB();
    return HV_NOT_HERE;
}

hv_return_t hv_vm_map(hv_uvaddr_t uva, hv_gpaddr_t gpa, size_t size, hv_memory_flags_t flags) {
    (void)uva; (void)gpa; (void)size; (void)flags;
    return HV_NOT_HERE;
}

hv_return_t hv_vm_unmap(hv_gpaddr_t gpa, size_t size) {
    (void)gpa; (void)size;
    return HV_NOT_HERE;
}

hv_return_t hv_vm_protect(hv_gpaddr_t gpa, size_t size, hv_memory_flags_t flags) {
    (void)gpa; (void)size; (void)flags;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_create(hv_vcpuid_t *vcpu, hv_vcpu_options_t flags) {
    (void)vcpu; (void)flags;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_destroy(hv_vcpuid_t vcpu) {
    (void)vcpu;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_read_register(hv_vcpuid_t vcpu, hv_x86_reg_t reg, uint64_t *value) {
    (void)vcpu; (void)reg; (void)value;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_write_register(hv_vcpuid_t vcpu, hv_x86_reg_t reg, uint64_t value) {
    (void)vcpu; (void)reg; (void)value;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_read_fpstate(hv_vcpuid_t vcpu, void *buffer, size_t size) {
    (void)vcpu; (void)buffer; (void)size;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_write_fpstate(hv_vcpuid_t vcpu, void *buffer, size_t size) {
    (void)vcpu; (void)buffer; (void)size;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_enable_native_msr(hv_vcpuid_t vcpu, uint32_t msr, bool enable) {
    (void)vcpu; (void)msr; (void)enable;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_read_msr(hv_vcpuid_t vcpu, uint32_t msr, uint64_t *value) {
    (void)vcpu; (void)msr; (void)value;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_write_msr(hv_vcpuid_t vcpu, uint32_t msr, uint64_t value) {
    (void)vcpu; (void)msr; (void)value;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_invalidate_tlb(hv_vcpuid_t vcpu) {
    (void)vcpu;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_interrupt(hv_vcpuid_t *vcpus, unsigned int vcpu_count) {
    (void)vcpus; (void)vcpu_count;
    return HV_NOT_HERE;
}

hv_return_t hv_vcpu_run_until(hv_vcpuid_t vcpu, uint64_t deadline) {
    (void)vcpu; (void)deadline;
    return HV_NOT_HERE;
}

hv_return_t hv_vmx_read_capability(hv_vmx_capability_t field, uint64_t *value) {
    (void)field; (void)value;
    return HV_NOT_HERE;
}

hv_return_t hv_vmx_vcpu_read_vmcs(hv_vcpuid_t vcpu, uint32_t field, uint64_t *value) {
    (void)vcpu; (void)field; (void)value;
    return HV_NOT_HERE;
}

hv_return_t hv_vmx_vcpu_write_vmcs(hv_vcpuid_t vcpu, uint32_t field, uint64_t value) {
    (void)vcpu; (void)field; (void)value;
    return HV_NOT_HERE;
}
