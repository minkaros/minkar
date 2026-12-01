/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <TrustCache/API.h>: the trust cache library's interface as Darwin 25's
 * xnu uses it. The library and its header are not published; this one is
 * Minkar's own, written clean room from the published xnu-12377.121.6
 * only (ADR 0003, decision 5), from these call sites:
 *   libkern/libkern/amfi/amfi.h      (TrustCacheInterface_t: the function
 *                                     types, their arguments and returns)
 *   bsd/kern/kern_trustcache.c       (TCReturn_t's fields, the types and
 *                                     their order, trustCacheInitializeRuntime,
 *                                     the runtimes stored by value, the
 *                                     query token's fields)
 *   bsd/sys/trust_caches.h, bsd/vm/vm_unix.c, osfmk/vm/pmap_cs.h
 * The values of the enumerations are Minkar's: nothing outside Minkar
 * reads them (the library is AMFI's interface, which MinkarCodeIntegrity
 * provides). Layouts are Minkar's too.
 */
#ifndef _MINKAR_TRUSTCACHE_API_H_
#define _MINKAR_TRUSTCACHE_API_H_

#include <sys/cdefs.h>
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

__BEGIN_DECLS

/* A trust cache's UUID (uuid_t) and an entry's hash (a CDHash, CS_CDHASH_LEN). */
#define kUUIDSize        16
#define kTCEntryHashSize 20

/*
 * The result of every call. kern_trustcache.c tests .error and prints
 * .component and .error as bytes (0x%02X) and .uniqueError as %u.
 */
typedef uint8_t TCReturnCode_t;
enum {
	kTCReturnSuccess   = 0,
	kTCReturnError     = 1,
	kTCReturnNotFound  = 2,
	kTCReturnDuplicate = 3,
};
typedef struct _TCReturn {
	uint8_t        component;   /* where it failed: Minkar's numbering */
	TCReturnCode_t error;
	uint32_t       uniqueError; /* an implementation's own code */
} TCReturn_t;

/*
 * Trust cache types. load_trust_cache() tries every type from kTCTypeLTRS
 * up to kTCTypeTotal, and kTCTypeDTRS apart, so the loadable types follow
 * kTCTypeLTRS and kTCTypeDTRS comes before it; the boot-time types
 * (static, engineering, legacy) are refused by the loading path.
 */
typedef uint32_t TCType_t;
enum {
	kTCTypeInvalid          = 0,
	kTCTypeStatic           = 1,
	kTCTypeEngineering      = 2,
	kTCTypeLegacy           = 3,
	kTCTypeDTRS             = 4,
	kTCTypeLTRS             = 5,
	kTCTypeCryptex1BootOS   = 6,
	kTCTypeCryptex1BootApp  = 7,
	kTCTypeTotal            = 8,
};

/*
 * Per type: the value the "com.apple.private.pmap.load-trust-cache"
 * entitlement must hold for a process to load a trust cache of that type
 * (kern_trustcache.c, load_trust_cache_with_type()); NULL, no entitlement
 * asked. The values are Minkar's own: every loadable type asks for one.
 */
typedef struct _TCTypeConfiguration {
	const char *entitlementValue;
} TCTypeConfiguration_t;

static const TCTypeConfiguration_t TCTypeConfig[kTCTypeTotal] = {
	[kTCTypeInvalid]         = { NULL },
	[kTCTypeStatic]          = { NULL },
	[kTCTypeEngineering]     = { NULL },
	[kTCTypeLegacy]          = { NULL },
	[kTCTypeDTRS]            = { "org.minkar.trust-cache.dtrs" },
	[kTCTypeLTRS]            = { "org.minkar.trust-cache.ltrs" },
	[kTCTypeCryptex1BootOS]  = { "org.minkar.trust-cache.cryptex1-boot-os" },
	[kTCTypeCryptex1BootApp] = { "org.minkar.trust-cache.cryptex1-boot-app" },
};

/* What a query searches; kern_trustcache.c refuses kTCQueryTypeTotal and up. */
typedef uint32_t TCQueryType_t;
enum {
	kTCQueryTypeStatic   = 0,
	kTCQueryTypeLoadable = 1,
	kTCQueryTypeAll      = 2,
	kTCQueryTypeTotal    = 3,
};

/* A trust cache's capabilities, a bit set (kern_trustcache.c casts a word to it). */
typedef uint64_t TCCapabilities_t;
#define kTCCapabilityNone ((TCCapabilities_t)0)

/* A trust cache; xnu allocates and zeroes them and never looks inside. */
typedef struct _TrustCache {
	struct _TrustCache *next;
	uint8_t             uuid[kUUIDSize];
	TCType_t            type;
	TCCapabilities_t    capabilities;
	const uint8_t      *module;
	size_t              moduleSize;
} TrustCache_t;

/* The result of a query: kern_trustcache.c (its TXM path) fills these two. */
typedef struct _TrustCacheQueryToken {
	const TrustCache_t *trustCache;
	const void         *trustCacheEntry;
} TrustCacheQueryToken_t;

/* The runtime, its read-only part, kept by value in xnu. */
typedef struct _TrustCacheRuntime {
	const void *image4RT;           /* const img4_runtime_t * */
	bool        allowSecondStaticTC;
	bool        allowEngineeringTC;
	bool        allowLegacyTC;
	const TrustCache_t *staticTrustCaches;
	struct _TrustCacheMutableRuntime *mutableRT;
} TrustCacheRuntime_t;

/* The runtime, its part that changes as trust caches are loaded. */
typedef struct _TrustCacheMutableRuntime {
	TrustCache_t *loadedTrustCaches;
	uint32_t      loadedCount;
} TrustCacheMutableRuntime_t;

/* kern_trustcache.c, trust_cache_runtime_init(): sets a runtime up. */
static inline void
trustCacheInitializeRuntime(
	TrustCacheRuntime_t *runtime,
	TrustCacheMutableRuntime_t *mutableRT,
	bool allowSecondStaticTC,
	bool allowEngineeringTC,
	bool allowLegacyTC,
	const void *image4RT)
{
	runtime->image4RT = image4RT;
	runtime->allowSecondStaticTC = allowSecondStaticTC;
	runtime->allowEngineeringTC = allowEngineeringTC;
	runtime->allowLegacyTC = allowLegacyTC;
	runtime->staticTrustCaches = NULL;
	runtime->mutableRT = mutableRT;
	mutableRT->loadedTrustCaches = NULL;
	mutableRT->loadedCount = 0;
}

__END_DECLS

#endif /* _MINKAR_TRUSTCACHE_API_H_ */
