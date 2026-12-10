/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The kernel's trust caches (<sys/trust_caches.h>).
 *
 * The kernel keeps its trust caches in a runtime of the trust cache
 * library (<TrustCache/API.h>), and works on it only through the AMFI
 * interface's TrustCache table (libkern/libkern/amfi/amfi.h), which
 * MinkarCodeIntegrity registers from its start, before
 * trust_cache_runtime_init runs (osfmk/kern/startup.c).
 *
 * On x86-64 nothing brings trust caches with the kernel: the image's
 * static trust cache is a file on the root volume, which MinkarCodeIntegrity
 * reads itself (Docs/ADR/0001-Kernel-Entitlements.md). So the runtime
 * starts and stays empty, and loading trust caches later is not supported
 * (Minkar validates no image4 objects).
 *
 * Written in a clean room from the callers in the tree and from
 * measurements of Minkar's reference build (the clean room's record,
 * registro-firma.md, gives each source).
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/sysctl.h>
#include <sys/trust_caches.h>
#include <sys/code_signing_internal.h>
#include <kern/locks.h>
#include <libkern/amfi/amfi.h>
#include <libkern/section_keywords.h>

static LCK_GRP_DECLARE(kern_tc_lock_group, "kern_tc");
static LCK_RW_DECLARE(kern_tc_lock, &kern_tc_lock_group);

static TrustCacheRuntime_t kern_tc_runtime;
static TrustCacheMutableRuntime_t kern_tc_runtime_changing;
static SECURITY_READ_ONLY_LATE(bool) kern_tc_ready;

/* How many trust caches of each kind are loaded (security.codesigning.trustcaches). */
static uint32_t kern_tc_count_static;
static uint32_t kern_tc_count_engineering;
static uint32_t kern_tc_count_loadable;

void
trust_cache_runtime_init(void)
{
	if (amfi == NULL) {
		/*
		 * Without MinkarCodeIntegrity nothing can answer a query: every
		 * one then fails, and no binary is in a trust cache.
		 */
		printf("trust caches: no AMFI interface registered, trust caches are off\n");
		return;
	}
	/*
	 * No second static trust cache, no engineering or legacy trust
	 * caches, and no image4 runtime: nothing on x86-64 provides them.
	 */
	trustCacheInitializeRuntime(&kern_tc_runtime, &kern_tc_runtime_changing,
	    false, false, false, NULL);
	kern_tc_ready = true;
}

void
load_static_trust_cache(void)
{
	/*
	 * The reference build prints this line at this point of the boot
	 * (measured); on x86-64 no trust cache comes with the kernel.
	 */
	printf("no external trust caches found (segment length is zero)\n");
}

kern_return_t
query_trust_cache(
	TCQueryType_t query_type,
	const uint8_t cdhash[kTCEntryHashSize],
	TrustCacheQueryToken_t *query_token)
{
	TCReturn_t ret;

	if (!kern_tc_ready) {
		return KERN_NOT_SUPPORTED;
	}
	if (cdhash == NULL) {
		return KERN_INVALID_ARGUMENT;
	}

	lck_rw_lock_shared(&kern_tc_lock);
	ret = amfi->TrustCache.query(&kern_tc_runtime, query_type, cdhash, query_token);
	lck_rw_unlock_shared(&kern_tc_lock);

	switch (ret.error) {
	case kTCReturnSuccess:
		return KERN_SUCCESS;
	case kTCReturnNotFound:
		return KERN_NOT_FOUND;
	default:
		return KERN_FAILURE;
	}
}

#pragma mark Exported, not supported

CODE_SIGNING_UNSUPPORTED_OPERATION(load_trust_cache)
CODE_SIGNING_UNSUPPORTED_OPERATION(load_trust_cache_with_type)
CODE_SIGNING_UNSUPPORTED_OPERATION(load_legacy_trust_cache)
CODE_SIGNING_UNSUPPORTED_OPERATION(unload_trust_cache)
CODE_SIGNING_UNSUPPORTED_OPERATION(check_trust_cache_runtime_for_uuid)
CODE_SIGNING_UNSUPPORTED_OPERATION(query_trust_cache_for_rem)
CODE_SIGNING_UNSUPPORTED_QUESTION(static_trust_cache_capabilities)

#pragma mark sysctl

/*
 * security.codesigning.trustcaches, read only and readable by anyone
 * (measured on the reference build, where all three are 0).
 */
SYSCTL_NODE(_security_codesigning, OID_AUTO, trustcaches, CTLFLAG_RD, 0,
    "Trust caches");

SYSCTL_UINT(_security_codesigning_trustcaches, OID_AUTO, num_static,
    CTLFLAG_RD, &kern_tc_count_static, 0,
    "Static trust caches loaded");

SYSCTL_UINT(_security_codesigning_trustcaches, OID_AUTO, num_engineering,
    CTLFLAG_RD, &kern_tc_count_engineering, 0,
    "Engineering trust caches loaded");

SYSCTL_UINT(_security_codesigning_trustcaches, OID_AUTO, num_loadable,
    CTLFLAG_RD, &kern_tc_count_loadable, 0,
    "Loadable trust caches loaded");
