/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Code signing without a monitor: the kernel's side of the interface a
 * code signing monitor would serve (provisioning profiles, the local
 * signing key, the compilation service, image4 objects).
 *
 * Minkar's kernel has no code signing monitor (<sys/code_signing.h>,
 * CODE_SIGNING_MONITOR), so the kernel never calls into this interface,
 * and no kext in the tree does. What remains are the functions the
 * kernel exports to kexts (config/Private.exports): each is a noisy stub
 * (<sys/code_signing_internal.h>).
 *
 * Written in a clean room from the callers in the tree and from
 * measurements of Minkar's reference build (the clean room's record,
 * registro-firma.md, gives each source).
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/code_signing.h>
#include <sys/code_signing_internal.h>

/* Entitlements and the device's state. */
CODE_SIGNING_UNSUPPORTED_QUESTION(csm_resolve_os_entitlements_from_proc)
CODE_SIGNING_UNSUPPORTED_OPERATION(update_csm_device_state)

/* The compilation service and local signing. */
CODE_SIGNING_UNSUPPORTED_OPERATION(set_compilation_service_cdhash)
CODE_SIGNING_UNSUPPORTED_QUESTION(match_compilation_service_cdhash)
CODE_SIGNING_UNSUPPORTED_OPERATION(set_local_signing_public_key)
CODE_SIGNING_UNSUPPORTED_QUESTION(get_local_signing_public_key)
CODE_SIGNING_UNSUPPORTED_OPERATION(unrestrict_local_signing_cdhash)

/* Image4 objects through the monitor. */
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_monitor_trap)
CODE_SIGNING_UNSUPPORTED_QUESTION(kernel_image4_storage_data)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_set_nonce)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_roll_nonce)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_copy_nonce)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_execute_object)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_copy_object)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_set_release_type)
CODE_SIGNING_UNSUPPORTED_OPERATION(kernel_image4_set_bnch_shadow)
CODE_SIGNING_UNSUPPORTED_QUESTION(kernel_image4_get_monitor_exports)
