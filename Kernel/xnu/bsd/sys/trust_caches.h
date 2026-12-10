/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <sys/trust_caches.h>: the kernel's trust caches (bsd/kern/kern_trustcache.c).
 *
 * A trust cache is a list of CDHashes the system trusts. The kernel keeps
 * them in a runtime of the trust cache library, whose implementation the
 * AMFI interface provides (libkern/libkern/amfi/amfi.h, TrustCache): on
 * Minkar, the MinkarCodeIntegrity kext. That kext also reads the image's
 * static trust cache from the disk itself (Docs/ADR/0001-Kernel-Entitlements.md).
 *
 * Written in a clean room from the header's callers in the tree; the
 * commit and the clean room's record give the details.
 */

#ifndef _SYS_TRUST_CACHES_H_
#define _SYS_TRUST_CACHES_H_

#ifdef KERNEL_PRIVATE

#include <sys/cdefs.h>
#include <stdint.h>
#include <mach/kern_return.h>
#include <TrustCache/API.h>

__BEGIN_DECLS

/*
 * Looks a CDHash up in the loaded trust caches; on KERN_SUCCESS the token
 * tells which trust cache and entry, for amfi->TrustCache.queryGet*
 * (bsd/vm/vm_unix.c).
 */
kern_return_t query_trust_cache(
	TCQueryType_t query_type,
	const uint8_t cdhash[kTCEntryHashSize],
	TrustCacheQueryToken_t *query_token);

#ifdef XNU_KERNEL_PRIVATE

/*
 * At boot, in this order, after the MAC policies have registered
 * (osfmk/kern/startup.c): the runtime is set up, then the trust caches
 * that came with the kernel are loaded.
 */
void trust_cache_runtime_init(void);
void load_static_trust_cache(void);

#endif /* XNU_KERNEL_PRIVATE */

__END_DECLS

#endif /* KERNEL_PRIVATE */

#endif /* _SYS_TRUST_CACHES_H_ */
