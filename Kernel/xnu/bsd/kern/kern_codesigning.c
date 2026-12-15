/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The kernel's code signing configuration (<sys/code_signing.h>).
 *
 * Minkar's kernel has no code signing monitor: the kernel checks
 * signatures itself and asks its MAC policy (MinkarCodeIntegrity,
 * Docs/ADR/0001-Kernel-Entitlements.md). This file answers the rest of
 * the kernel's questions about that setup (which monitor, which flags,
 * developer and research mode, whether a process is being debugged) and
 * reports it under the security.codesigning sysctl node.
 *
 * Written in a clean room from the callers in the tree and from
 * measurements of Minkar's reference build (the clean room's record,
 * registro-firma.md, gives each source).
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/sysctl.h>
#include <sys/proc.h>
#include <sys/proc_internal.h>
#include <sys/code_signing.h>
#include <sys/code_signing_internal.h>
#include <sys/codesign.h>
#include <libkern/section_keywords.h>

/*
 * What security.codesigning.config reports. The reference build reports
 * 0x7C000000 on x86-64 whatever the boot arguments and the System
 * Integrity Protection configuration (measured); which flag each of those
 * five bits is has no allowed source, so the value is kept whole and none
 * of the flags the kernel tests (<sys/code_signing.h>) is among them.
 */
#define CS_CONFIG_REPORTED      ((code_signing_config_t)0x7C000000)     /* MINKAR-INTERFACE-UNSOURCED-WAITING */

static SECURITY_READ_ONLY_LATE(code_signing_monitor_type_t) cs_monitor_type = CS_MONITOR_TYPE_NONE;
static SECURITY_READ_ONLY_LATE(code_signing_config_t) cs_config;
static SECURITY_READ_ONLY_LATE(bool) cs_config_ready;

/*
 * Developer mode is on and cannot be turned off: a process may hold a
 * foreign task's control port (osfmk/kern/ipc_tt.c), and exception handlers
 * get control ports (osfmk/kern/exception.c). Research mode is off: nothing
 * on x86-64 asks for it.
 */
#define CS_DEVELOPER_MODE       true
#define CS_RESEARCH_MODE        false

/* Measured on the reference build: 0, and read only. */
static uint32_t cs_security_boot_mode_complete;

#pragma mark Configuration

void
code_signing_init(void)
{
	if (cs_config_ready) {
		panic("code_signing_init called twice");
	}
	cs_monitor_type = CS_MONITOR_TYPE_NONE;
	cs_config = CS_CONFIG_REPORTED;
	cs_config_ready = true;
}

void
code_signing_configuration(
	code_signing_monitor_type_t *monitor_type,
	code_signing_config_t *config)
{
	if (!cs_config_ready) {
		panic("code signing configuration asked for before code_signing_init");
	}
	if (monitor_type != NULL) {
		*monitor_type = cs_monitor_type;
	}
	if (config != NULL) {
		*config = cs_config;
	}
}

#pragma mark Modes

bool
developer_mode_state(void)
{
	return CS_DEVELOPER_MODE;
}

bool
research_mode_state(void)
{
	return CS_RESEARCH_MODE;
}

bool
extended_research_mode_state(void)
{
	return false;
}

bool
is_address_space_debugged(struct proc *proc)
{
	if (proc == NULL) {
		return false;
	}
	/*
	 * CS_DEBUGGED (osfmk/kern/cs_blobs.h): "currently or has previously
	 * been debugged". cs_allow_invalid (bsd/kern/kern_cs.c) sets it when a
	 * debugger is let into a validly signed process, and nothing clears
	 * it. Takes no lock: osfmk/vm/vm_user.c calls with the map's
	 * interlock held.
	 */
	return (proc_getcsflags(proc) & CS_DEBUGGED) != 0;
}

kern_return_t
get_trust_level_kdp(struct pmap *pmap __unused, uint32_t *trust_level __unused)
{
	/* Only a code signing monitor gives trust levels. */
	return KERN_NOT_SUPPORTED;
}

kern_return_t
get_jit_address_range_kdp(struct pmap *pmap __unused, uintptr_t *start __unused,
    uintptr_t *end __unused)
{
	/* Only a code signing monitor records JIT regions. */
	return KERN_NOT_SUPPORTED;
}

#pragma mark Exported, not supported

CODE_SIGNING_UNSUPPORTED_OPERATION(enable_developer_mode)
CODE_SIGNING_UNSUPPORTED_OPERATION(disable_developer_mode)
CODE_SIGNING_UNSUPPORTED_QUESTION(address_space_debugged_state)
CODE_SIGNING_UNSUPPORTED_OPERATION(restricted_execution_mode_enable)
CODE_SIGNING_UNSUPPORTED_QUESTION(restricted_execution_mode_state)
CODE_SIGNING_UNSUPPORTED_OPERATION(disable_code_signing_feature)
CODE_SIGNING_UNSUPPORTED_OPERATION(complete_security_boot_mode)
CODE_SIGNING_UNSUPPORTED_QUESTION(secure_channel_shared_page)
CODE_SIGNING_UNSUPPORTED_OPERATION(garbage_collect_provisioning_profiles)

#pragma mark sysctl

SYSCTL_DECL(_security);

/*
 * security.codesigning and its leaves, read only and readable by anyone,
 * four bytes each, without CTLFLAG_LOCKED (measured on the reference
 * build: their kinds are 0x80600001 and 0x80600002). The trustcaches node
 * is bsd/kern/kern_trustcache.c's.
 */
SYSCTL_NODE(_security, OID_AUTO, codesigning, CTLFLAG_RD, 0,
    "Code signing");

SYSCTL_UINT(_security_codesigning, OID_AUTO, monitor, CTLFLAG_RD,
    &cs_monitor_type, 0, "The code signing monitor in use (0: none)");

SYSCTL_UINT(_security_codesigning, OID_AUTO, config, CTLFLAG_RD,
    &cs_config, 0, "The code signing configuration");

SYSCTL_UINT(_security_codesigning, OID_AUTO, security_boot_mode_complete,
    CTLFLAG_RD, &cs_security_boot_mode_complete, 0,
    "Whether the security boot mode is complete");
