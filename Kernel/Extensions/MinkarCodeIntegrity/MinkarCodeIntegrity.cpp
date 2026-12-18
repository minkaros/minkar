/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * The code integrity policy (Docs/ADR/0001-Kernel-Entitlements.md).
 *
 * The kernel gives every well-formed code signature CS_VALID and then asks
 * the MAC policies about it (mac_vnode_check_signature). This policy adds
 * CS_SIGNED, so the kernel reads the signature's entitlements, and
 * CS_PLATFORM_BINARY, CS_KILL and CS_HARD when the CodeDirectory's hash is
 * in the static trust cache that the image build writes. Entitlements are restricted except
 * for com.apple.security.* and, decided on 13 Nov 2026 for third-party
 * apps, the identity and provisioning profile ones
 * (com.apple.application-identifier, com.apple.developer.*): those let a
 * validly signed app start but give it no privilege, as no Minkar service
 * grants access on them. A program signed outside the trust cache whose
 * signature carries a restricted one starts only if its provisioning
 * profile allows it: profilecheckd decides, asked at every launch
 * (check_launch, ProfileService.cpp), and with no answer the launch fails.
 */

#include "MinkarCodeIntegrity.h"
#include "ProfileService.h"

#include <IOKit/IOLocks.h>
#include <libkern/c++/OSDictionary.h>
#include <libkern/c++/OSCollectionIterator.h>
#include <libkern/c++/OSString.h>
#include <libkern/c++/OSSymbol.h>
#include <libkern/c++/OSUnserialize.h>
#include <mach/kmod.h>

extern "C" {
#include <sys/param.h>
#include <sys/errno.h>
#include <sys/fcntl.h>
#include <sys/vnode.h>
#include <sys/kauth.h>
#include <sys/proc.h>
#include <sys/codesign.h>
#include <kern/cs_blobs.h>
#include <kern/trustcache.h>
#include <security/mac_policy.h>

vnode_t proc_getexecutablevnode(proc_t p);
}

#define TRUST_CACHE_PATH	"/System/Library/Security/TrustCache"
#define TRUST_CACHE_MAX		(8 * 1024 * 1024)
/* Entitlements any valid signature may carry: by prefix, or whole. */
static const char *const kUnrestrictedPrefixes[] = {
	"com.apple.security.",
	"com.apple.developer.",
};
static const char *const kUnrestrictedNames[] = {
	"com.apple.application-identifier",
};

static bool
is_unrestricted(const char *name)
{
	for (size_t i = 0; i < sizeof(kUnrestrictedPrefixes) / sizeof(kUnrestrictedPrefixes[0]); i++) {
		if (strncmp(name, kUnrestrictedPrefixes[i], strlen(kUnrestrictedPrefixes[i])) == 0) {
			return true;
		}
	}
	for (size_t i = 0; i < sizeof(kUnrestrictedNames) / sizeof(kUnrestrictedNames[0]); i++) {
		if (strcmp(name, kUnrestrictedNames[i]) == 0) {
			return true;
		}
	}
	return false;
}

static IOLock *sLock;
static struct trust_cache_module1 *sCache;	/* NULL until loaded */
static uint32_t sCacheSize;
static bool sCacheFailed;			/* logged once */
static mac_policy_handle_t sHandle;

/* Reads and checks the trust cache. Called with sLock held. */
static int
load_trust_cache(void)
{
	vfs_context_t ctx = vfs_context_current();
	vnode_t vp = NULLVP;
	struct vnode_attr va;
	struct trust_cache_module1 *module = NULL;
	uint32_t size = 0;
	int resid = 0;
	int error;

	error = vnode_open(TRUST_CACHE_PATH, FREAD, 0, 0, &vp, ctx);
	if (error) {
		return error;
	}
	VATTR_INIT(&va);
	VATTR_WANTED(&va, va_data_size);
	error = vnode_getattr(vp, &va, ctx);
	if (error) {
		goto out;
	}
	if (va.va_data_size < sizeof(*module) || va.va_data_size > TRUST_CACHE_MAX) {
		error = EFBIG;
		goto out;
	}
	size = (uint32_t)va.va_data_size;
	module = (struct trust_cache_module1 *)IOMalloc(size);
	if (module == NULL) {
		error = ENOMEM;
		goto out;
	}
	error = vn_rdwr(UIO_READ, vp, (caddr_t)module, (int)size, 0, UIO_SYSSPACE,
	    0, vfs_context_ucred(ctx), &resid, vfs_context_proc(ctx));
	if (error == 0 && resid != 0) {
		error = EIO;
	}
	if (error) {
		goto out;
	}

	/* Version 1, the size its entry count says, sorted with no repeats. */
	if (module->version != 1
	    || module->num_entries > (size - sizeof(*module)) / sizeof(module->entries[0])
	    || sizeof(*module) + module->num_entries * sizeof(module->entries[0]) != size) {
		error = EINVAL;
		goto out;
	}
	for (uint32_t i = 1; i < module->num_entries; i++) {
		if (memcmp(module->entries[i - 1].cdhash, module->entries[i].cdhash,
		    CS_CDHASH_LEN) >= 0) {
			error = EINVAL;
			goto out;
		}
	}

	sCache = module;
	sCacheSize = size;
	module = NULL;
	LOG("trust cache loaded, %u entries", sCache->num_entries);
out:
	if (module != NULL) {
		IOFree(module, size);
	}
	vnode_close(vp, FREAD, ctx);
	return error;
}

static bool
in_trust_cache(const uint8_t *cdhash, uint8_t hash_type)
{
	struct trust_cache_module1 const *module;
	uint32_t low = 0, high;

	IOLockLock(sLock);
	if (sCache == NULL) {
		int error = load_trust_cache();
		if (error && !sCacheFailed) {
			sCacheFailed = true;
			LOG("cannot load %s (error %d): no binary is a platform binary",
			    TRUST_CACHE_PATH, error);
		}
	}
	module = sCache;
	IOLockUnlock(sLock);
	if (module == NULL || cdhash == NULL) {
		return false;
	}

	/* The cache is never freed once loaded, so no lock is needed here. */
	high = module->num_entries;
	while (low < high) {
		uint32_t mid = low + (high - low) / 2;
		int order = memcmp(module->entries[mid].cdhash, cdhash, CS_CDHASH_LEN);
		if (order == 0) {
			return module->entries[mid].hash_type == hash_type;
		}
		if (order < 0) {
			low = mid + 1;
		} else {
			high = mid;
		}
	}
	return false;
}

/*
 * The first restricted entitlement of the signature, copied into name.
 * Returns 0 and an empty name when there is none, or an error when the
 * entitlements cannot be read.
 */
static int
find_restricted_entitlement(struct cs_blob *blob, char *name, size_t namelen)
{
	OSDictionary *dict = NULL;
	OSCollectionIterator *iter;
	OSSymbol const *key;
	int error;

	name[0] = '\0';
	error = mci_copy_entitlements(blob, &dict, NULL, NULL);
	if (error || dict == NULL) {
		return error;
	}
	iter = OSCollectionIterator::withCollection(dict);
	if (iter == NULL) {
		dict->release();
		return ENOMEM;
	}
	while ((key = OSDynamicCast(OSSymbol, iter->getNextObject())) != NULL) {
		if (!is_unrestricted(key->getCStringNoCopy())) {
			strlcpy(name, key->getCStringNoCopy(), namelen);
			break;
		}
	}
	iter->release();
	dict->release();
	return 0;
}

static int
check_signature(struct vnode *vp, struct label *label __unused,
    cpu_type_t cpu_type __unused, struct cs_blob *blob, unsigned int *cs_flags,
    unsigned int *signer_type __unused, int flags __unused,
    unsigned int platform_hint __unused, char **fatal_failure_desc, size_t *fatal_failure_desc_len)
{
	char entitlement[128];
	bool platform;
	int error;

	platform = in_trust_cache(csblob_get_cdhash(blob), csblob_get_hashtype(blob));
	if (!platform) {
		/*
		 * A restricted entitlement is judged at launch (check_launch),
		 * against the program's provisioning profile; entitlements that
		 * cannot be read are refused here.
		 */
		error = find_restricted_entitlement(blob, entitlement, sizeof(entitlement));
		if (error) {
			char path[MAXPATHLEN];
			int pathlen = sizeof(path);
			if (vn_getpath(vp, path, &pathlen) != 0) {
				strlcpy(path, "(unknown path)", sizeof(path));
			}
			char reason[256];
			snprintf(reason, sizeof(reason),
			    "its entitlements cannot be read (error %d)", error);
			LOG("refused %s: %s", path, reason);
			/*
			 * A fatal failure makes the exec fail (the image activator
			 * checks ip_cs_error); a plain error would only leave the
			 * binary unsigned, since signatures are not enforced.
			 * The kernel frees the description with kfree_data
			 * (security/mac_vfs.c:1419), the heap IOMallocData uses.
			 */
			size_t len = strlen(reason) + 1;
			char *desc = (char *)IOMallocData(len);
			if (desc != NULL) {
				memcpy(desc, reason, len);
				*fatal_failure_desc = desc;
				*fatal_failure_desc_len = len;
			}
			return EPERM;
		}
	}

	*cs_flags |= CS_SIGNED;
	if (platform) {
		/*
		 * A platform binary's pages must match its signature: a page that
		 * does not is refused (CS_HARD) and the process killed (CS_KILL,
		 * bsd/kern/kern_cs.c, cs_invalid_page). The trust cache knows the
		 * CodeDirectory's hash, not the pages, so without these a platform
		 * signature put on changed code still ran as platform. A debugger
		 * or dtrace's pid provider that attaches clears both first
		 * (cs_allow_invalid), as this policy does not refuse it.
		 */
		*cs_flags |= CS_PLATFORM_BINARY | CS_KILL | CS_HARD;
	}

	/*
	 * The object the kernel's entitlement queries go to; it reads the
	 * entitlements when the kernel calls adjustContext (AMFIInterface.cpp).
	 */
	if (csblob_os_entitlements_get(blob) == NULL) {
		OSObject *ent = mci_entitlements_create();
		if (ent == NULL) {
			return ENOMEM;
		}
		csblob_os_entitlements_set(blob, ent);
		ent->release();
	}
	return 0;
}

/*
 * Every launch (exec, posix_spawn), after the image is loaded: a program
 * signed outside the trust cache whose signature asks for a restricted
 * entitlement starts only if profilecheckd says that its provisioning
 * profile allows it. Asked each time, as a profile is judged at the
 * launch's date.
 */
static int
check_launch(proc_t p, pid_t original_parent_id __unused, pid_t responsible_pid __unused,
    void *macpolicyattr __unused, size_t macpolicyattrlen __unused,
    launch_constraint_data_t lcd __unused, char **fatal_failure_desc, size_t *fatal_failure_desc_len)
{
	struct cs_blob *blob = csproc_get_blob(p);
	char entitlement[128];
	char reason[MCI_PROFILE_REASON_MAX + 160];
	char why[MCI_PROFILE_REASON_MAX];

	if (blob == NULL || csblob_get_platform_binary(blob)) {
		return 0;
	}
	if (find_restricted_entitlement(blob, entitlement, sizeof(entitlement)) != 0) {
		snprintf(reason, sizeof(reason), "its entitlements cannot be read");
	} else if (entitlement[0] == '\0') {
		return 0;
	} else if (mci_profile_check(p, blob, why, sizeof(why)) == 0) {
		return 0;
	} else {
		snprintf(reason, sizeof(reason),
		    "restricted entitlement %s outside the trust cache: %s", entitlement, why);
	}

	char path[MAXPATHLEN];
	int pathlen = sizeof(path);
	vnode_t vp = proc_getexecutablevnode(p);
	if (vp == NULLVP || vn_getpath(vp, path, &pathlen) != 0) {
		strlcpy(path, "(unknown path)", sizeof(path));
	}
	if (vp != NULLVP) {
		vnode_put(vp);
	}
	LOG("refused %s: %s", path, reason);
	size_t len = strlen(reason) + 1;
	char *desc = (char *)IOMallocData(len);
	if (desc != NULL) {
		memcpy(desc, reason, len);
		*fatal_failure_desc = desc;
		*fatal_failure_desc_len = len;
	}
	return EPERM;
}

/*
 * __mac_syscall("MinkarCodeIntegrity", call, arg): MCI_SYSCALL_DYLD_POLICY
 * answers dyld (Libraries/dyld/minkar/dyld_stubs.c) for the calling process.
 */
static int
policy_syscall(struct proc *p, int call, user_addr_t arg)
{
	struct mci_dyld_policy_args args;
	int error;

	if (call == MCI_SYSCALL_PROFILE_WAIT) {
		return mci_profile_wait(p, arg);
	}
	if (call == MCI_SYSCALL_PROFILE_REPLY) {
		return mci_profile_reply(p, arg);
	}
	if (call != MCI_SYSCALL_DYLD_POLICY) {
		return ENOSYS;
	}
	error = copyin(arg, &args, sizeof(args));
	if (error) {
		return error;
	}
	args.output = mci_dyld_policy(p, args.input);
	return copyout(&args, arg, sizeof(args));
}

static struct mac_policy_ops sOps;

extern "C" kern_return_t MinkarCodeIntegrity_start(kmod_info_t *ki, void *data);
extern "C" kern_return_t MinkarCodeIntegrity_stop(kmod_info_t *ki, void *data);

static struct mac_policy_conf sConf = {
	.mpc_name = "MinkarCodeIntegrity",
	.mpc_fullname = "Minkar code integrity policy",
	.mpc_labelnames = NULL,
	.mpc_labelname_count = 0,
	.mpc_ops = &sOps,
	/* Not unloadable: signatures already marked depend on it. */
	.mpc_loadtime_flags = 0,
	.mpc_field_off = NULL,
	.mpc_runtime_flags = 0,
	.mpc_list = NULL,
	.mpc_data = NULL,
};

extern "C" kern_return_t
MinkarCodeIntegrity_start(kmod_info_t *ki __unused, void *data __unused)
{
	int error;

	sLock = IOLockAlloc();
	if (sLock == NULL) {
		return KERN_FAILURE;
	}
	if (mci_profile_init() != 0) {
		IOLockFree(sLock);
		sLock = NULL;
		return KERN_FAILURE;
	}
	mci_register_interfaces();
	sOps.mpo_vnode_check_signature = check_signature;
	sOps.mpo_proc_check_launch_constraints = check_launch;
	sOps.mpo_policy_syscall = policy_syscall;
	error = mac_policy_register(&sConf, &sHandle, data);
	if (error) {
		LOG("mac_policy_register failed: %d", error);
		IOLockFree(sLock);
		sLock = NULL;
		return KERN_FAILURE;
	}
	LOG("registered");
	return KERN_SUCCESS;
}

extern "C" kern_return_t
MinkarCodeIntegrity_stop(kmod_info_t *ki __unused, void *data __unused)
{
	return KERN_FAILURE;
}
