/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <sys/code_signing.h>: how the kernel checks code signatures.
 *
 * Minkar's kernel has no code signing monitor: signatures are checked by
 * the kernel and its MAC policy (MinkarCodeIntegrity,
 * Docs/ADR/0001-Kernel-Entitlements.md). This header says so to the rest
 * of the kernel, and gives the two values user space reads from
 * security.codesigning (bsd/kern/kern_codesigning.c).
 *
 * Written in a clean room from the header's callers in the tree (each
 * name below cites one) and from measurements of Minkar's reference build;
 * the commit and the clean room's record give the details.
 *
 * Installed for the kernel's own code, for kexts (KERNEL_PRIVATE) and, as
 * a private header, for user space (bsd/sys/Makefile).
 */

#ifndef _SYS_CODE_SIGNING_H_
#define _SYS_CODE_SIGNING_H_

#include <sys/cdefs.h>
#include <stdint.h>
#include <stdbool.h>

/*
 * The code signing monitor in use: security.codesigning.monitor.
 * Four bytes, read only (measured on the reference build).
 * CS_MONITOR_TYPE_NONE: no monitor, the value the reference build reports
 * on x86-64 (measured: 0). bsd/kern/ubc_subr.c compares against it.
 */
typedef uint32_t code_signing_monitor_type_t;
#define CS_MONITOR_TYPE_NONE    ((code_signing_monitor_type_t)0)

/*
 * The code signing configuration, a set of flags:
 * security.codesigning.config. Four bytes, read only (measured).
 */
typedef uint32_t code_signing_config_t;

#ifdef KERNEL_PRIVATE

#include <mach/kern_return.h>
#include <mach/vm_types.h>
#include <uuid/uuid.h>

__BEGIN_DECLS

struct proc;
struct pmap;
struct cs_blob;

/*
 * A provisioning profile to register with a signature (csblob_register_profile,
 * bsd/kern/ubc_subr.c:957-1019, which fills every field). Kexts see it through
 * that exported function; the fields' order has no source and follows the
 * caller's initializer, and uuid comes last (MINKAR-OWN-INTERFACE
 * (Docs/Decisions.md, 2026-12-15): seen only by kexts, and kexts built for the
 * reference platform are not a target).
 */
typedef struct cs_profile_register {
	const void      *sig_data;
	vm_size_t       sig_size;
	void            *data;
	vm_size_t       size;
	uuid_t          uuid;
} cs_profile_register_t;

/* Without a monitor there is nothing to register it with (bsd/kern/ubc_subr.c). */
int csblob_register_profile(struct cs_blob *csblob, cs_profile_register_t *profile);

/*
 * Sets the configuration up; called once at boot, before task_init
 * (osfmk/kern/startup.c).
 */
void code_signing_init(void);

/*
 * The monitor and the configuration; either pointer may be NULL
 * (osfmk/kern/startup.c, bsd/kern/ubc_subr.c, osfmk/kern/zalloc.c).
 */
void code_signing_configuration(
	code_signing_monitor_type_t *monitor_type,
	code_signing_config_t *config);

/*
 * Whether developer mode is on (osfmk/kern/exception.c, ipc_tt.c,
 * osfmk/vm/vm_map.c; tests/unit/mocks/osfmk/mock_internal.h: bool, void).
 */
bool developer_mode_state(void);

/* Whether research mode is on (osfmk/kern/zalloc.c). */
bool research_mode_state(void);

/* Whether extended research mode is on (bsd/kern/kern_sysctl.c). */
bool extended_research_mode_state(void);

/*
 * Whether a debugger was allowed into the process's address space
 * (osfmk/kern/exception.c, exception_policy.c, thread_act.c,
 * osfmk/vm/vm_user.c, which calls it with the map's interlock held).
 * The proc may be NULL.
 */
bool is_address_space_debugged(struct proc *proc);

/*
 * The trust level a code signing monitor gave the address space, for
 * stackshot, corpses and jetsam snapshots (osfmk/kern/kern_stackshot.c,
 * bsd/kern/kern_exit.c, bsd/kern/kern_memorystatus.c): callers record
 * KCDATA_INVALID_CS_TRUST_LEVEL when it fails. Safe in debugger context.
 */
kern_return_t get_trust_level_kdp(struct pmap *pmap, uint32_t *trust_level);

/*
 * The JIT region a code signing monitor recorded for the address space,
 * for stackshot and corpses (osfmk/kern/kern_stackshot.c,
 * bsd/kern/kern_exit.c): callers record no range when it fails. Safe in
 * debugger context.
 */
kern_return_t get_jit_address_range_kdp(struct pmap *pmap, uintptr_t *start,
    uintptr_t *end);

__END_DECLS

#endif /* KERNEL_PRIVATE */

#ifdef XNU_KERNEL_PRIVATE

/*
 * No code signing monitor on any architecture Minkar builds a kernel for
 * (x86-64; the arm64 kernel is not decided). The callers test it with #if
 * (bsd/sys/ubc_internal.h, bsd/kern/ubc_subr.c, osfmk/vm/vm_fault.c, ...).
 */
#define CODE_SIGNING_MONITOR 0

/*
 * Flags of the configuration the kernel tests (bsd/kern/ubc_subr.c,
 * osfmk/kern/startup.c, osfmk/kern/zalloc.c). Minkar's kernel never sets
 * any of them, and their bits in security.codesigning.config have no
 * allowed source (the reference build reports the same value with and
 * without amfi_get_out_of_my_way): they are 0
 * here, inside the kernel only, so a test of any of them is false. They
 * are not given to kexts or user space.
 *
 * What that costs: a DEVELOPMENT or DEBUG kernel does test the first two
 * (CS_CONFIG_INTEGRITY_SKIP in bsd/kern/ubc_subr.c, CS_CONFIG_GET_OUT_OF_MY_WAY
 * in osfmk/kern/startup.c), but because they are 0 the modes that depend
 * on them are never turned on there: skipping the integrity check of
 * signed pages, and amfi_get_out_of_my_way (which turns Mach hardening
 * off). CS_CONFIG_CSM_ENABLED (osfmk/kern/zalloc.c) is tested by every
 * kernel, and is false as it should be without a monitor.
 *
 * Where the bits' positions may come from, if a program ever needs them:
 * public documentation, or third-party open source cited by commit, with
 * its license checked file by file (Docs/Licensing.md). Never a
 * measurement on the vendor's system. If neither gives them, the
 * maintainer decides.
 */
#define CS_CONFIG_INTEGRITY_SKIP        ((code_signing_config_t)0)      /* MINKAR-OWN-INTERFACE */
#define CS_CONFIG_GET_OUT_OF_MY_WAY     ((code_signing_config_t)0)      /* MINKAR-OWN-INTERFACE */
#define CS_CONFIG_CSM_ENABLED           ((code_signing_config_t)0)      /* MINKAR-OWN-INTERFACE */

#endif /* XNU_KERNEL_PRIVATE */

#endif /* _SYS_CODE_SIGNING_H_ */
