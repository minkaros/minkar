/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Kernel triage (<sys/kdebug_triage.h>): kernel code records why an
 * operation failed on a thread with ktriage_record(); when that thread's
 * process crashes, kern_exit.c asks ktriage_extract() for the messages, at
 * most KDBG_TRIAGE_MAX_STRINGS of KDBG_TRIAGE_MAX_STRLEN bytes, and puts
 * them in the crash information.
 *
 * Records go into one ring shared by every thread, the newest replacing
 * the oldest; a thread that crashes soon after its failure finds its own
 * records there. Thread IDs are unique for the life of the system, so a
 * stale record never names another thread.
 *
 * Each subsystem has a table of strings: entry 0 is a prefix and entry N
 * the message for code N, ending in a newline. The tables of the subsystems
 * whose codes <sys/kdebug_triage.h> lists are here; decmpfs and the VM's
 * input sanitizer register theirs with ktriage_register_subsystem_strings().
 * A message reads "<prefix><message>", with the record's argument, when not
 * zero, in hexadecimal before the newline.
 *
 * The subsystem and event codes and the messages are Minkar's own: only the
 * kernel and the tree's lldb macros read them, and <sys/kdebug_triage.h> is
 * installed only as a private header. If anything outside comes to read
 * them, they become interface and need a source.
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/errno.h>
#include <sys/kdebug_kernel.h>
#include <sys/kdebug_triage.h>
#include <kern/locks.h>
#include <libkern/libkern.h>

#pragma mark - The subsystems' messages

static const char *triage_vm_strings[KDBG_TRIAGE_VM_MAX] = {
	[KDBG_TRIAGE_VM_PREFIX] = "VM - ",
	[KDBG_TRIAGE_VM_ADDRESS_NOT_FOUND] =
	    "the address is not mapped\n",
	[KDBG_TRIAGE_VM_ALLOCATE_KERNEL_BADFLAGS_ERROR] =
	    "allocation with flags user space may not pass\n",
	[KDBG_TRIAGE_VM_ALLOCATE_KERNEL_BADMAP_ERROR] =
	    "kernel allocation without a map\n",
	[KDBG_TRIAGE_VM_ALLOCATE_KERNEL_BADSIZE_ERROR] =
	    "kernel allocation of an invalid size\n",
	[KDBG_TRIAGE_VM_ALLOCATE_KERNEL_VMMAPENTER_ERROR] =
	    "kernel allocation could not enter the map\n",
	[KDBG_TRIAGE_VM_BUSYPAGE_WAIT_INTERRUPTED] =
	    "wait for a busy page was interrupted\n",
	[KDBG_TRIAGE_VM_CODE_SIGNING] =
	    "code signing check failed\n",
	[KDBG_TRIAGE_VM_COMPRESSOR_DECOMPRESS_FAILED] =
	    "the compressor could not decompress a page\n",
	[KDBG_TRIAGE_VM_COMPRESSOR_GET_NO_PAGE] =
	    "the compressor has no such page\n",
	[KDBG_TRIAGE_VM_COMPRESSOR_GET_OUT_OF_RANGE] =
	    "compressor lookup out of range\n",
	[KDBG_TRIAGE_VM_COPYOUT_INTERNAL_ADJUSTING_ERROR] =
	    "copyout: adjusting the copy failed\n",
	[KDBG_TRIAGE_VM_COPYOUT_INTERNAL_SIZE_ERROR] =
	    "copyout: invalid copy size\n",
	[KDBG_TRIAGE_VM_COPYOUT_INTERNAL_SPACE_ERROR] =
	    "copyout: no space in the destination map\n",
	[KDBG_TRIAGE_VM_COPYOUT_KERNEL_BUFFER_ERROR] =
	    "copyout of a kernel buffer failed\n",
	[KDBG_TRIAGE_VM_COPYOUTMAP_DIFFERENTMAP_ERROR] =
	    "copyout into a different map failed\n",
	[KDBG_TRIAGE_VM_COPYOUTMAP_SAMEMAP_ERROR] =
	    "copyout within the same map failed\n",
	[KDBG_TRIAGE_VM_COPYOVERWRITE_FULL_ERROR] =
	    "copy overwrite failed\n",
	[KDBG_TRIAGE_VM_COPYOVERWRITE_PARTIAL_ERROR] =
	    "partial copy overwrite failed\n",
	[KDBG_TRIAGE_VM_COPYOVERWRITE_PARTIAL_HEAD_ERROR] =
	    "copy overwrite failed on the leading partial page\n",
	[KDBG_TRIAGE_VM_COPYOVERWRITE_PARTIAL_TAIL_ERROR] =
	    "copy overwrite failed on the trailing partial page\n",
	[KDBG_TRIAGE_VM_EXEC_ON_IOPL_PAGE] =
	    "execute access to a page wired for I/O\n",
	[KDBG_TRIAGE_VM_FAILED_IMMUTABLE_PAGE_WRITE] =
	    "write to an immutable page\n",
	[KDBG_TRIAGE_VM_FAILED_NX_PAGE_EXEC_MAPPING] =
	    "execute mapping of a non-executable page\n",
	[KDBG_TRIAGE_VM_FAULT_COPY_MEMORY_SHORTAGE] =
	    "fault: no memory to copy the page\n",
	[KDBG_TRIAGE_VM_FAULT_INTERRUPTED] =
	    "fault was interrupted\n",
	[KDBG_TRIAGE_VM_FAULT_MEMORY_SHORTAGE] =
	    "fault: memory shortage\n",
	[KDBG_TRIAGE_VM_FAULT_OBJCOPYSLOWLY_MEMORY_SHORTAGE] =
	    "fault: no memory for a slow object copy\n",
	[KDBG_TRIAGE_VM_FAULT_OBJIOPLREQ_MEMORY_SHORTAGE] =
	    "fault: no memory for an I/O wiring request\n",
	[KDBG_TRIAGE_VM_FAULTS_DISABLED] =
	    "fault taken while faults are disabled\n",
	[KDBG_TRIAGE_VM_GUARDPAGE_FAULT] =
	    "fault on a guard page\n",
	[KDBG_TRIAGE_VM_MAP_ENTER_MEM_ENTRY_PARTIAL] =
	    "mapping a memory entry needed an extra size adjustment\n",
	[KDBG_TRIAGE_VM_NO_DATA] =
	    "the pager's data request failed\n",
	[KDBG_TRIAGE_VM_NONZERO_PREEMPTION_LEVEL] =
	    "fault with preemption disabled\n",
	[KDBG_TRIAGE_VM_OBJECT_NO_PAGER] =
	    "the object has no pager\n",
	[KDBG_TRIAGE_VM_OBJECT_NO_PAGER_DEALLOC_PAGER] =
	    "the object's pager was deallocated\n",
	[KDBG_TRIAGE_VM_OBJECT_NO_PAGER_FORCED_UNMOUNT] =
	    "the object's file system was forcibly unmounted\n",
	[KDBG_TRIAGE_VM_OBJECT_NO_PAGER_RECLAIM] =
	    "the object's vnode was reclaimed\n",
	[KDBG_TRIAGE_VM_OBJECT_NO_PAGER_UNGRAFT] =
	    "the object's file system was ungrafted\n",
	[KDBG_TRIAGE_VM_OBJECT_NO_PAGER_UNMOUNT] =
	    "the object's file system was unmounted\n",
	[KDBG_TRIAGE_VM_OBJECT_NOT_ALIVE] =
	    "the object is no longer alive\n",
	[KDBG_TRIAGE_VM_OBJECT_SHADOW_SEVERED] =
	    "the object's shadow chain was severed\n",
	[KDBG_TRIAGE_VM_PAGE_HAS_ERROR] =
	    "the page is marked in error\n",
	[KDBG_TRIAGE_VM_PAGE_HAS_RESTART] =
	    "the page is marked for restart\n",
	[KDBG_TRIAGE_VM_PROTECTION_FAILURE] =
	    "access violates the protection\n",
	[KDBG_TRIAGE_VM_PURGEABLE_FAULT_ERROR] =
	    "fault on emptied purgeable memory\n",
	[KDBG_TRIAGE_VM_SOFT_MODE_DISABLE_TRACED] =
	    "soft mode disabled: the process was traced\n",
	[KDBG_TRIAGE_VM_IOPL_ON_EXEC_PAGE] =
	    "wiring an executable page for I/O writes\n",
	[KDBG_TRIAGE_VM_SUBMAP_COPY_STRAT_FAILED] =
	    "copying a submap entry failed\n",
	[KDBG_TRIAGE_VM_SUBMAP_NO_COW_ON_EXECUTABLE] =
	    "no copy-on-write of an executable submap entry\n",
	[KDBG_TRIAGE_VM_SUCCESS_NO_PAGE] =
	    "fault completed without a page\n",
	[KDBG_TRIAGE_VM_TEXT_CORRUPTION] =
	    "corrupted text page detected\n",
	[KDBG_TRIAGE_VM_UPL_WRITE_ON_EXEC_REGION] =
	    "UPL for writing over an executable region\n",
	[KDBG_TRIAGE_VM_VNODEPAGEIN_FSPAGEIN_FAIL] =
	    "vnode pagein: the file system's pagein failed\n",
	[KDBG_TRIAGE_VM_VNODEPAGEIN_NO_UBCINFO] =
	    "vnode pagein: the vnode has no UBC information\n",
	[KDBG_TRIAGE_VM_VNODEPAGEIN_NO_UPL] =
	    "vnode pagein: no UPL could be created\n",
	[KDBG_TRIAGE_VM_VNODEPAGER_CLREAD_NO_UPL] =
	    "vnode pager: no UPL for a cluster read\n",
};

static const char *triage_cl_strings[KDBG_TRIAGE_CL_MAX] = {
	[KDBG_TRIAGE_CL_PREFIX] = "Cluster - ",
	[KDBG_TRIAGE_CL_PGIN_PAST_EOF] =
	    "pagein beyond the end of the file\n",
};

static const char *triage_shared_region_strings[KDBG_TRIAGE_SHARED_REGION_MAX] = {
	[KDBG_TRIAGE_SHARED_REGION_PREFIX] = "Shared region - ",
	[KDBG_TRIAGE_SHARED_REGION_NO_UPL] =
	    "pager: no UPL could be created\n",
	[KDBG_TRIAGE_SHARED_REGION_PAGER_MEMORY_SHORTAGE] =
	    "pager: memory shortage\n",
	[KDBG_TRIAGE_SHARED_REGION_SLIDE_ERROR] =
	    "pager: sliding a page failed\n",
};

static const char *triage_dyld_pager_strings[KDBG_TRIAGE_DYLD_PAGER_MAX] = {
	[KDBG_TRIAGE_DYLD_PAGER_PREFIX] = "dyld pager - ",
	[KDBG_TRIAGE_DYLD_PAGER_BAD_POINTER_FMT] =
	    "unknown pointer format\n",
	[KDBG_TRIAGE_DYLD_PAGER_BIND_ORDINAL] =
	    "bind ordinal out of range\n",
	[KDBG_TRIAGE_DYLD_PAGER_CHAIN_OUT_OF_RANGE] =
	    "fixup chain leaves the page\n",
	[KDBG_TRIAGE_DYLD_PAGER_DELTA_TOO_LARGE] =
	    "fixup chain delta crosses into the next page\n",
	[KDBG_TRIAGE_DYLD_PAGER_INVALID_AUTH_KEY] =
	    "invalid pointer authentication key\n",
	[KDBG_TRIAGE_DYLD_PAGER_MEMORY_SHORTAGE] =
	    "memory shortage\n",
	[KDBG_TRIAGE_DYLD_PAGER_NO_SEG_FOR_VA] =
	    "no segment holds the address\n",
	[KDBG_TRIAGE_DYLD_PAGER_NO_UPL] =
	    "no UPL could be created\n",
	[KDBG_TRIAGE_DYLD_PAGER_PAGE_START_OUT_OF_RANGE] =
	    "page start out of range\n",
	[KDBG_TRIAGE_DYLD_PAGER_RANGE_NOT_FOUND] =
	    "no range holds the address\n",
	[KDBG_TRIAGE_DYLD_PAGER_SEG_INFO_OUT_OF_RANGE] =
	    "segment information out of range\n",
	[KDBG_TRIAGE_DYLD_PAGER_SEG_PAGE_CNT_OUT_OF_RANGE] =
	    "segment page count out of range\n",
	[KDBG_TRIAGE_DYLD_PAGER_SEG_SIZE_OUT_OF_RANGE] =
	    "segment size out of range\n",
	[KDBG_TRIAGE_DYLD_PAGER_SLIDE_ERROR] =
	    "applying fixups failed\n",
};

static const char *triage_apple_protect_pager_strings[KDBG_TRIAGE_APPLE_PROTECT_PAGER_MAX] = {
	[KDBG_TRIAGE_APPLE_PROTECT_PAGER_PREFIX] = "Protected pager - ",
	[KDBG_TRIAGE_APPLE_PROTECT_PAGER_MEMORY_SHORTAGE] =
	    "memory shortage\n",
};

static const char *triage_corpse_strings[KDBG_TRIAGE_CORPSE_MAX] = {
	[KDBG_TRIAGE_CORPSE_PREFIX] = "Corpse - ",
	[KDBG_TRIAGE_CORPSE_BLOCKED_JETSAM] =
	    "not created: blocked by jetsam\n",
	[KDBG_TRIAGE_CORPSE_DISABLED_FOR_PROC] =
	    "not created: disabled for this process\n",
	[KDBG_TRIAGE_CORPSE_FAIL_LIBGMALLOC] =
	    "not created: the map does not reuse entries (libgmalloc)\n",
	[KDBG_TRIAGE_CORPSE_PROC_TOO_BIG] =
	    "not created: process too big\n",
	[KDBG_TRIAGE_CORPSES_DISABLED] =
	    "not created: corpses are disabled\n",
};

#define TRIAGE_TABLE(tbl) { \
	.num_strings = (int)(sizeof(tbl) / sizeof((tbl)[0])), \
	.strings = (tbl), \
}

static ktriage_strings_t triage_builtin[KDBG_TRIAGE_SUBSYS_MAX] = {
	[KDBG_TRIAGE_SUBSYS_VM] = TRIAGE_TABLE(triage_vm_strings),
	[KDBG_TRIAGE_SUBSYS_CLUSTER] = TRIAGE_TABLE(triage_cl_strings),
	[KDBG_TRIAGE_SUBSYS_SHARED_REGION] =
	    TRIAGE_TABLE(triage_shared_region_strings),
	[KDBG_TRIAGE_SUBSYS_DYLD_PAGER] =
	    TRIAGE_TABLE(triage_dyld_pager_strings),
	[KDBG_TRIAGE_SUBSYS_APPLE_PROTECT_PAGER] =
	    TRIAGE_TABLE(triage_apple_protect_pager_strings),
	[KDBG_TRIAGE_SUBSYS_CORPSE] = TRIAGE_TABLE(triage_corpse_strings),
};

#pragma mark - State

/* Power of two. */
#define TRIAGE_RING_SIZE 256

struct triage_record {
	uint64_t tr_thread;
	uint64_t tr_id;
	uint64_t tr_arg;
};

/* The group's variable and name are Minkar's own (internal, no source needed). */
static LCK_GRP_DECLARE(triage_ring_grp, "triage-ring");
static LCK_SPIN_DECLARE(triage_lock, &triage_ring_grp);

/* Protected by triage_lock. */
static struct triage_record triage_ring[TRIAGE_RING_SIZE];
static uint64_t triage_next;    /* records ever written */
static ktriage_strings_t *triage_registered[KDBG_TRIAGE_SUBSYS_MAX];

#pragma mark - Interface

int
ktriage_register_subsystem_strings(uint8_t subsystem,
    ktriage_strings_t *subsystem_strings)
{
	int error = 0;

	if (subsystem == 0 || subsystem >= KDBG_TRIAGE_SUBSYS_MAX ||
	    subsystem_strings == NULL || subsystem_strings->num_strings <= 0 ||
	    subsystem_strings->strings == NULL) {
		return EINVAL;
	}

	lck_spin_lock(&triage_lock);
	if (triage_registered[subsystem] != NULL ||
	    triage_builtin[subsystem].strings != NULL) {
		error = EEXIST;
	} else {
		triage_registered[subsystem] = subsystem_strings;
	}
	lck_spin_unlock(&triage_lock);
	return error;
}

int
ktriage_unregister_subsystem_strings(uint8_t subsystem)
{
	int error = 0;

	if (subsystem == 0 || subsystem >= KDBG_TRIAGE_SUBSYS_MAX) {
		return EINVAL;
	}

	lck_spin_lock(&triage_lock);
	if (triage_registered[subsystem] == NULL) {
		error = ENOENT;
	} else {
		triage_registered[subsystem] = NULL;
	}
	lck_spin_unlock(&triage_lock);
	return error;
}

void
ktriage_record(uint64_t thread_id, uint64_t debugid, uintptr_t arg)
{
	struct triage_record *r;

	lck_spin_lock(&triage_lock);
	r = &triage_ring[triage_next % TRIAGE_RING_SIZE];
	r->tr_thread = thread_id;
	r->tr_id = debugid;
	r->tr_arg = arg;
	triage_next++;
	lck_spin_unlock(&triage_lock);
}

/* Called with triage_lock held. */
static void
triage_format(const struct triage_record *r, char *out, size_t outsz)
{
	unsigned int subsys = KDBG_TRIAGE_EXTRACT_SUBSYS(r->tr_id);
	unsigned int code = KDBG_TRIAGE_EXTRACT_CODE(r->tr_id);
	const ktriage_strings_t *t = NULL;
	const char *prefix, *msg;
	size_t msglen;

	if (subsys > 0 && subsys < KDBG_TRIAGE_SUBSYS_MAX) {
		t = triage_registered[subsys];
		if (t == NULL && triage_builtin[subsys].strings != NULL) {
			t = &triage_builtin[subsys];
		}
	}
	if (t == NULL || code == 0 || (int)code >= t->num_strings ||
	    t->strings[code] == NULL) {
		snprintf(out, outsz, "unknown triage record 0x%llx (0x%llx)\n",
		    r->tr_id, r->tr_arg);
		return;
	}

	prefix = t->strings[0] != NULL ? t->strings[0] : "";
	msg = t->strings[code];
	msglen = strlen(msg);
	if (msglen > 0 && msg[msglen - 1] == '\n') {
		msglen--;
	}
	if (r->tr_arg != 0) {
		snprintf(out, outsz, "%s%.*s (0x%llx)\n", prefix, (int)msglen,
		    msg, r->tr_arg);
	} else {
		snprintf(out, outsz, "%s%.*s\n", prefix, (int)msglen, msg);
	}
}

void
ktriage_extract(uint64_t thread_id, void *buf, uint32_t bufsz)
{
	struct triage_record found[KDBG_TRIAGE_MAX_STRINGS];
	unsigned int nfound = 0, nslots, i;
	uint64_t first, idx;
	char *out = buf;

	if (buf == NULL || bufsz == 0) {
		return;
	}
	bzero(buf, bufsz);
	nslots = bufsz / KDBG_TRIAGE_MAX_STRLEN;
	if (nslots > KDBG_TRIAGE_MAX_STRINGS) {
		nslots = KDBG_TRIAGE_MAX_STRINGS;
	}
	if (nslots == 0) {
		return;
	}

	lck_spin_lock(&triage_lock);
	/* Newest first, then put back in the order they happened. */
	first = triage_next > TRIAGE_RING_SIZE ?
	    triage_next - TRIAGE_RING_SIZE : 0;
	for (idx = triage_next; idx > first && nfound < nslots; idx--) {
		const struct triage_record *r =
		    &triage_ring[(idx - 1) % TRIAGE_RING_SIZE];
		if (r->tr_thread == thread_id) {
			found[nfound++] = *r;
		}
	}
	for (i = 0; i < nfound; i++) {
		triage_format(&found[nfound - 1 - i],
		    out + (size_t)i * KDBG_TRIAGE_MAX_STRLEN,
		    KDBG_TRIAGE_MAX_STRLEN);
	}
	lck_spin_unlock(&triage_lock);
}
