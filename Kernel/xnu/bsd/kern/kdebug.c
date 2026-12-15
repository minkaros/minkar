/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * kdebug: the kernel's event trace.
 *
 * Tracepoints (the KDBG and KERNEL_DEBUG macros of <sys/kdebug_kernel.h>)
 * test kdebug_enable and call in here only while tracing is on. An event
 * then goes through the filters (typefilter or range, process, matcher) and
 * into the storage of bsd/kern/kdebug_common.c. User space configures and
 * reads everything through the kern.kdebug sysctl node, under the ktrace
 * lock and ownership rules of bsd/kern/kern_ktrace.c, and emits its own
 * events with the kdebug_trace* system calls.
 *
 * The hot path is in this file because it is excluded from KASan and kcov
 * (san/memory/kasan-denylist-*, san/coverage/kcov-denylist-*).
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/errno.h>
#include <sys/kdebug.h>
#include <sys/kdebug_private.h>
#include <sys/sysctl.h>
#include <sys/sysproto.h>
#include <sys/proc_internal.h>
#include <sys/kauth.h>
#include <sys/kernel.h>
#include <sys/vnode.h>
#include <sys/vnode_internal.h>
#include <sys/file_internal.h>
#include <sys/fcntl.h>
#include <sys/uio.h>
#include <sys/ktrace.h>
#include <sys/bsdtask_info.h>

#include <kern/thread.h>
#include <kern/task.h>
#include <kern/locks.h>
#include <kern/clock.h>
#include <kern/cpu_number.h>
#include <kern/kalloc.h>
#include <machine/machine_routines.h>
#include <mach/mach_vm.h>
#include <mach/vm_map.h>
#include <vm/vm_kern_xnu.h>
#include <os/atomic_private.h>
#include <pexpert/pexpert.h>

#include "kdebug_store.h"

/* osfmk/<arch>/commpage/commpage.c: republishes kdebug_commpage_state(). */
extern void commpage_update_kdebug_state(void);

#pragma mark - State

/* Read by every tracepoint (config/BSDKernel.exports). */
unsigned int kdebug_enable = 0;

/*
 * Read by the panic path (osfmk/kern/debug.c): whether to write the events
 * to a file. Nothing sets it, so a panic writes no file (the panic boot-arg
 * is MINKAR-OWN-INTERFACE, see kdebug_startup()).
 */
unsigned int write_trace_on_panic = 0;

/*
 * Configuration, changed under the ktrace lock; the hot path reads it
 * without a lock. kd_flags holds both kdebug_flags_t and
 * kdebug_live_flags_t bits; the live ones are changed atomically.
 */
static uint32_t kd_flags;
static int kd_nevents_asked;            /* KERN_KDSETBUF, then the size set up */
static uint32_t kd_nevents;             /* after KERN_KDSETUP */

/* KDBG_RANGECHECK: events with lo <= debugid <= hi pass. */
static uint32_t kd_range_lo, kd_range_hi;

/*
 * KDBG_VALCHECK: events whose debugid, without the function bits, equals
 * one of the four values pass (measured: with values 0x21000004,
 * 0x22000005, 0x23000004 and 0x24000004, debugids 0x21000004-7,
 * 0x23000004-7 and 0x24000004-7 passed; nothing of class 0x22, nor other
 * codes or subclasses).
 */
static uint32_t kd_values[4];

/* KDBG_TYPEFILTER_CHECK: one bit per class and subclass. */
static uint8_t *kd_typefilter;
static ipc_port_t kd_typefilter_entry;

/* KDBG_MATCH_DISABLE: the value and the mask an event is compared with. */
static kd_event_matcher kd_matchers[2];
static bool kd_match_hit;

/* The thread map (KDBG_MAPINIT). */
static kd_threadmap *kd_map;
static uint32_t kd_map_count;
static uint32_t kd_map_slots;

/* IDs of strings: a fixed tag and a counter (measured, see the log). */
#define KD_STRING_ID_TAG  0x70ac000000000000ULL
#define KD_STRING_ID_MASK 0xffff000000000000ULL
static uint64_t kd_string_ids;

/* Registered coprocessors. */
struct kd_coproc {
	char kc_name[32];
	kdebug_coproc_flags_t kc_flags;
	kd_callback_fn kc_callback;
	void *kc_context;
	uint32_t kc_cpu;
};
static struct kd_coproc kd_coprocs[KDS_MAX_COPROCS];
static uint32_t kd_ncoprocs;
/* The group's variable and name are Minkar's own (internal, no source needed). */
static LCK_GRP_DECLARE(kd_coproc_grp, "kdebug-coprocessors");
static LCK_MTX_DECLARE(kd_coproc_lock, &kd_coproc_grp);

static uint32_t kd_ncpus;

/* trace_wake= made the storage at boot; kdebug_wake() enables it. */
static bool kd_wake_armed;

static uint32_t
kd_cpus(void)
{
	if (kd_ncpus == 0) {
		uint32_t n = ml_wait_max_cpus();

		kd_ncpus = MIN(n, KDS_MAX_CPUS);
	}
	return kd_ncpus;
}

/* Events moved per batch when reading or writing. */
#define KD_BATCH 1024U

/* Strings: an event's four arguments carry 32 bytes. */
#define KD_STR_ARGS_BYTES (4 * sizeof(kd_buf_argtype))
/* At most 1 + 31 + 1 events, 1040 bytes (measured). */
#define KD_STR_MAX_EVENTS 33U
#define KD_STR_MAX ((KD_STR_MAX_EVENTS - 1) * KD_STR_ARGS_BYTES + \
	    KD_STR_ARGS_BYTES / 2)

static inline bool
kd_tracing(void)
{
	return (kdebug_enable & KDEBUG_ENABLE_TRACE) != 0;
}

static inline bool
kd_flag(uint32_t flag)
{
	return (os_atomic_load(&kd_flags, relaxed) & flag) != 0;
}

static inline void
kd_flag_set(uint32_t flag)
{
	os_atomic_or(&kd_flags, flag, relaxed);
}

static inline void
kd_flag_clear(uint32_t flag)
{
	os_atomic_andnot(&kd_flags, flag, relaxed);
}

#pragma mark - Time

bool
kdebug_using_continuous_time(void)
{
	return kd_flag(KDBG_CONTINUOUS_TIME);
}

uint64_t
kdebug_timestamp(void)
{
	return kdebug_using_continuous_time() ? mach_continuous_time() :
	       mach_absolute_time();
}

#pragma mark - Filters

static inline bool
kd_typefilter_allows(uint32_t debugid)
{
	uint32_t csc = KDBG_EXTRACT_CSC(debugid);
	const uint8_t *tf = kd_typefilter;

	return tf != NULL && (tf[csc / 8] & (1U << (csc % 8))) != 0;
}

/*
 * Whether the class and subclass filters let `debugid` in. The range
 * filters (KDBG_CLASSTYPE, KDBG_SUBCLSTYPE, KDBG_RANGETYPE) and the value
 * filter (KDBG_VALCHECK) treat DBG_TRACE events like any other (measured
 * on the reference with 2 and 8 CPUs: with a filter that lets only DBG_APPS 1
 * through, no DBG_TRACE event of a new thread, an exec or a trace string
 * is recorded, and neither TRACE_WRITING_EVENTS event of KERN_KDWRITETR or
 * KERN_KDWRITETR_V3; with CLASSTYPE 7..8, or 0..255, they are). The
 * TRACE_LOST_EVENTS record of a read is not an emitted event and is not
 * filtered (kdebug_common.c).
 */
static inline bool
kd_class_allows(uint32_t debugid, bool explicit_only)
{
	uint32_t flags = os_atomic_load(&kd_flags, relaxed);

	if (flags & KDBG_TYPEFILTER_CHECK) {
		return kd_typefilter_allows(debugid);
	}
	if (flags & KDBG_RANGECHECK) {
		return debugid >= kd_range_lo && debugid <= kd_range_hi;
	}
	if (flags & KDBG_VALCHECK) {
		uint32_t id = debugid & ~KDBG_FUNC_MASK;

		return id == kd_values[0] || id == kd_values[1] ||
		       id == kd_values[2] || id == kd_values[3];
	}
	return !explicit_only;
}

static inline bool
kd_process_allows(void)
{
	uint32_t flags = os_atomic_load(&kd_flags, relaxed);
	proc_t p;

	if (!(flags & (KDBG_PIDCHECK | KDBG_PIDEXCLUDE))) {
		return true;
	}
	p = current_proc();
	if (p == PROC_NULL) {
		return !(flags & KDBG_PIDCHECK);
	}
	if (flags & KDBG_PIDCHECK) {
		return p->p_kdebug != 0;
	}
	return p->p_kdebug == 0;
}

static inline bool
kd_matches(const kd_buf *ev)
{
	const kd_event_matcher *val = &kd_matchers[0], *mask = &kd_matchers[1];
	uint64_t args[4] = { ev->arg1, ev->arg2, ev->arg3, ev->arg4 };

	if ((ev->debugid & mask->kem_debugid) !=
	    (val->kem_debugid & mask->kem_debugid)) {
		return false;
	}
	for (int i = 0; i < 4; i++) {
		if ((args[i] & mask->kem_args[i]) !=
		    (val->kem_args[i] & mask->kem_args[i])) {
			return false;
		}
	}
	return true;
}

bool
kdebug_debugid_enabled(uint32_t debugid)
{
	return kd_tracing() && kd_class_allows(debugid, false);
}

bool
kdebug_debugid_explicitly_enabled(uint32_t debugid)
{
	return kd_tracing() && kd_class_allows(debugid, true);
}

uint32_t
kdebug_commpage_state(void)
{
	uint32_t state = 0;

	if (kd_tracing()) {
		state |= KDEBUG_COMMPAGE_ENABLE_TRACE;
		if (kd_flag(KDBG_TYPEFILTER_CHECK)) {
			state |= KDEBUG_COMMPAGE_ENABLE_TYPEFILTER;
		}
		if (kdebug_using_continuous_time()) {
			state |= KDEBUG_COMMPAGE_CONTINUOUS;
		}
	}
	return state;
}

#pragma mark - Recording

static void kd_stop_full(void);

/* Stores one event on `stream`; the event has passed every filter. */
static void
kd_store(uint32_t stream, kd_buf *ev, bool stamp)
{
	bool wrapped = false;
	enum kds_put put = KDS_PUT_DROPPED;
	boolean_t intr;

	intr = ml_set_interrupts_enabled(FALSE);
	if (stamp) {
		/*
		 * The CPU and the time are taken with interrupts off, so that each
		 * stream's events are in time order.
		 */
		stream = (uint32_t)cpu_number();
		ev->cpuid = stream;
		ev->timestamp = kdebug_timestamp();
	}
	if (stream < KDS_MAX_CPUS || !stamp) {
		put = kds_put(stream, ev, kd_flag(KDBG_NOWRAP), &wrapped);
	}
	ml_set_interrupts_enabled(intr);

	if (wrapped) {
		kd_flag_set(KDBG_WRAPPED);
	}
	if (put == KDS_PUT_FULL_STOP) {
		kd_stop_full();
	}
	if (put == KDS_PUT_OK && kd_flag(KDBG_MATCH_DISABLE) && kd_matches(ev)) {
		kd_match_hit = true;
	}
}

static void
kd_emit(uint32_t debugid, uintptr_t arg1, uintptr_t arg2, uintptr_t arg3,
    uintptr_t arg4, uintptr_t tid, bool have_tid, kdebug_emit_flags_t flags)
{
	kd_buf ev;

	if (!kd_tracing()) {
		return;
	}
	if (!kd_class_allows(debugid, (flags & KDBG_FILTER_ONLY) != 0)) {
		return;
	}
	/*
	 * Scheduler events and the trace's own pass the process filter
	 * (measured: DBG_MACH/DBG_MACH_SCHED events of a process that was not
	 * selected, or was excluded, are recorded, and so is
	 * TRACE_WRITING_EVENTS written by an excluded process).
	 */
	if (!(flags & KDBG_NON_PROCESS) &&
	    KDBG_EXTRACT_CLASS(debugid) != DBG_TRACE &&
	    (debugid & KDBG_CSC_MASK) != KDBG_EVENTID(DBG_MACH, DBG_MACH_SCHED, 0) &&
	    !kd_process_allows()) {
		return;
	}

	ev.arg1 = arg1;
	ev.arg2 = arg2;
	ev.arg3 = arg3;
	ev.arg4 = arg4;
	ev.arg5 = have_tid ? tid : (uintptr_t)thread_tid(current_thread());
	ev.debugid = debugid;
	ev.unused = 0;
	kd_store(0, &ev, true);
}

void
kernel_debug(uint32_t debugid, uintptr_t arg1, uintptr_t arg2, uintptr_t arg3,
    uintptr_t arg4, __unused uintptr_t arg5)
{
	kd_emit(debugid, arg1, arg2, arg3, arg4, 0, false, 0);
}

/* As kernel_debug(), but `arg5` is the thread ID to record. */
void
kernel_debug1(uint32_t debugid, uintptr_t arg1, uintptr_t arg2,
    uintptr_t arg3, uintptr_t arg4, uintptr_t arg5)
{
	kd_emit(debugid, arg1, arg2, arg3, arg4, arg5, true, 0);
}

void
kernel_debug_flags(uint32_t debugid, uintptr_t arg1, uintptr_t arg2,
    uintptr_t arg3, uintptr_t arg4, kdebug_emit_flags_t flags)
{
	kd_emit(debugid, arg1, arg2, arg3, arg4, 0, false, flags);
}

void
kernel_debug_filtered(uint32_t debugid, uintptr_t arg1, uintptr_t arg2,
    uintptr_t arg3, uintptr_t arg4)
{
	kd_emit(debugid, arg1, arg2, arg3, arg4, 0, false, KDBG_FILTER_ONLY);
}

/*
 * Early boot: tracing cannot be on yet, as nothing configures it before
 * user space runs, so these record only if it is.
 */
void
kernel_debug_early(uint32_t debugid, uintptr_t arg1, uintptr_t arg2,
    uintptr_t arg3, uintptr_t arg4)
{
	if (kd_tracing()) {
		kd_emit(debugid, arg1, arg2, arg3, arg4, 0, false, 0);
	}
}

void
kernel_debug_string_early(const char *message)
{
	if (kd_tracing()) {
		kernel_debug_string_simple(TRACE_INFO_STRING, message);
	}
}

/* No early buffer is kept (see kernel_debug_early()). */
void
kdebug_free_early_buf(void)
{
}

#pragma mark - Strings

/* Packs up to 32 bytes of `str` into four arguments. */
static void
kd_pack(const char *str, size_t len, uintptr_t args[4])
{
	char chunk[KD_STR_ARGS_BYTES] = { 0 };

	memcpy(chunk, str, MIN(len, sizeof(chunk)));
	memcpy(args, chunk, sizeof(chunk));
}

/*
 * A string on `eventid`: one event (START|END) if it fits in 32 bytes,
 * otherwise a START event, middle events and an END event.
 */
void
kernel_debug_string_simple(uint32_t eventid, const char *str)
{
	size_t len, off = 0;
	uintptr_t args[4];

	if (!kd_tracing()) {
		return;
	}
	len = (str != NULL) ? strnlen(str, KD_STR_MAX) : 0;
	do {
		uint32_t func = DBG_FUNC_NONE;
		size_t n = MIN(len - off, KD_STR_ARGS_BYTES);

		if (off == 0) {
			func |= DBG_FUNC_START;
		}
		if (off + n >= len) {
			func |= DBG_FUNC_END;
		}
		kd_pack(str + off, n, args);
		kd_emit(eventid | func, args[0], args[1], args[2], args[3], 0,
		    false, 0);
		off += n;
	} while (off < len);
}

static bool
kd_string_id_valid(uint64_t str_id)
{
	uint64_t n = str_id & ~KD_STRING_ID_MASK;

	return (str_id & KD_STRING_ID_MASK) == KD_STRING_ID_TAG && n != 0 &&
	       n <= os_atomic_load(&kd_string_ids, relaxed);
}

/*
 * The events of a global string: the first carries the debug ID of the
 * caller, the string ID and 16 bytes; the next ones 32 bytes each.
 * `str` NULL invalidates the ID: one event with no bytes.
 */
static void
kd_string_events(uint32_t debugid, uint64_t str_id, const char *str,
    size_t len)
{
	uint32_t first = TRACE_STRING_GLOBAL | DBG_FUNC_START;
	size_t head = KD_STR_ARGS_BYTES / 2, off;
	char chunk[KD_STR_ARGS_BYTES / 2] = { 0 };
	uintptr_t a3, a4, args[4];

	if (str != NULL) {
		memcpy(chunk, str, MIN(len, head));
	}
	if (str == NULL || len <= head) {
		first |= DBG_FUNC_END;
	}
	memcpy(&a3, chunk, sizeof(a3));
	memcpy(&a4, chunk + sizeof(a3), sizeof(a4));
	kd_emit(first, debugid, (uintptr_t)str_id, a3, a4, 0, false, 0);
	if (str == NULL) {
		return;
	}
	for (off = head; off < len; off += KD_STR_ARGS_BYTES) {
		size_t n = MIN(len - off, KD_STR_ARGS_BYTES);
		uint32_t id = TRACE_STRING_GLOBAL;

		if (off + n >= len) {
			id |= DBG_FUNC_END;
		}
		kd_pack(str + off, n, args);
		kd_emit(id, args[0], args[1], args[2], args[3], 0, false, 0);
	}
}

/*
 * Shared by kernel_debug_string() and the kdebug_trace_string system call:
 * checks the arguments and emits; returns an errno.
 */
static int
kd_trace_string(uint32_t debugid, uint64_t *str_id, const char *str,
    size_t len)
{
	if (debugid & KDBG_FUNC_MASK) {
		return EINVAL;
	}
	if (str == NULL) {
		if (*str_id == 0 || !kd_string_id_valid(*str_id)) {
			return EINVAL;
		}
		kd_string_events(debugid, *str_id, NULL, 0);
		return 0;
	}
	if (len == 0) {
		return EINVAL;
	}
	if (*str_id == 0) {
		*str_id = KD_STRING_ID_TAG |
		    os_atomic_inc(&kd_string_ids, relaxed);
	} else if (!kd_string_id_valid(*str_id)) {
		return EINVAL;
	}
	kd_string_events(debugid, *str_id, str, len);
	return 0;
}

int
kernel_debug_string(uint32_t debugid, uint64_t *str_id, const char *str)
{
	if (str_id == NULL) {
		return EINVAL;
	}
	if (!kd_tracing()) {
		return 0;
	}
	return kd_trace_string(debugid, str_id, str,
	           (str != NULL) ? strnlen(str, KD_STR_MAX) : 0);
}

#pragma mark - Process data

void
kdbg_trace_data(struct proc *proc, long *arg_pid, long *arg_uniqueid)
{
	if (proc == NULL) {
		*arg_pid = 0;
		*arg_uniqueid = 0;
		return;
	}
	*arg_pid = proc_getpid(proc);
	*arg_uniqueid = (long)proc_uniqueid(proc);
}

/* The process's name, in up to 32 bytes (called from thread.c and kern_exec.c). */
void kdebug_proc_name_args(struct proc *proc, long args[static 4]);

void
kdebug_proc_name_args(struct proc *proc, long args[static 4])
{
	const char *name;
	char buf[4 * sizeof(long)] = { 0 };

	if (proc == NULL) {
		memset(args, 0, 4 * sizeof(long));
		return;
	}
	name = proc_best_name(proc);
	strncpy(buf, name, sizeof(buf));
	memcpy(args, buf, sizeof(buf));
}

#pragma mark - Coprocessors

/*
 * MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15), not emitted, so nothing
 * outside the tree reads them: TRACE_TIMESTAMPS,
 * TRACE_RETROGRADE_EVENTS and TRACE_PAST_EVENTS (their codes are in
 * bsd/sys/kdebug.h:1015,1019,1020 of xnu-12377.121.6, but not when or with
 * which arguments they are written). The reference wrote none of them in
 * plain, wrapped, no-wrap, live and written traces; the two last concern
 * coprocessors, which cannot be registered on its RELEASE kernel.
 */

static void
kd_coprocs_call(kd_callback_type reason, void *arg)
{
	uint32_t n;

	lck_mtx_lock(&kd_coproc_lock);
	n = kd_ncoprocs;
	lck_mtx_unlock(&kd_coproc_lock);
	for (uint32_t i = 0; i < n; i++) {
		kd_coprocs[i].kc_callback(kd_coprocs[i].kc_context, reason, arg);
	}
}

int
kdebug_register_coproc(const char *name, kdebug_coproc_flags_t flags,
    kd_callback_fn callback, void *context)
{
	struct kd_coproc *kc;

	if (name == NULL || callback == NULL) {
		return -1;
	}
	lck_mtx_lock(&kd_coproc_lock);
	if (kd_ncoprocs >= KDS_MAX_COPROCS || kd_cpus() == 0) {
		lck_mtx_unlock(&kd_coproc_lock);
		return -1;
	}
	kc = &kd_coprocs[kd_ncoprocs];
	strlcpy(kc->kc_name, name, sizeof(kc->kc_name));
	kc->kc_flags = flags;
	kc->kc_callback = callback;
	kc->kc_context = context;
	kc->kc_cpu = kd_ncpus + kd_ncoprocs;
	kd_ncoprocs++;
	lck_mtx_unlock(&kd_coproc_lock);

	if (kd_tracing()) {
		callback(context, KD_CALLBACK_KDEBUG_ENABLED, NULL);
	}
	return (int)kc->kc_cpu;
}

int
kernel_debug_register_callback(kd_callback_t callback)
{
	char name[sizeof(callback.iop_name) + 1] = { 0 };

	memcpy(name, callback.iop_name, sizeof(callback.iop_name));
	return kdebug_register_coproc(name, 0, callback.func, callback.context);
}

/* An event from a coprocessor, on its own clock and thread IDs. */
void
kernel_debug_enter(uint32_t coreid, uint32_t debugid, uint64_t timestamp,
    uintptr_t arg1, uintptr_t arg2, uintptr_t arg3, uintptr_t arg4,
    uintptr_t threadid)
{
	kd_buf ev;

	if (!kd_tracing() || kd_flag(KDBG_DISABLE_COPROCS)) {
		return;
	}
	if (coreid < kd_ncpus || coreid >= kd_ncpus + kd_ncoprocs) {
		return;
	}
	if (!kd_class_allows(debugid, false)) {
		return;
	}
	ev.timestamp = timestamp;
	ev.arg1 = arg1;
	ev.arg2 = arg2;
	ev.arg3 = arg3;
	ev.arg4 = arg4;
	ev.arg5 = threadid;
	ev.debugid = debugid;
	ev.cpuid = coreid;
	ev.unused = 0;
	kd_store(coreid, &ev, false);
}

#pragma mark - Enabling

static void
kd_publish_state(void)
{
	commpage_update_kdebug_state();
}

void
kernel_debug_disable(void)
{
	if (kdebug_enable == 0) {
		return;
	}
	kd_coprocs_call(KD_CALLBACK_KDEBUG_DISABLED, NULL);
	kdebug_enable = 0;
	kd_publish_state();
}

/* The storage is full and KDBG_NOWRAP is set: stop, keeping the events. */
static void
kd_stop_full(void)
{
	kd_flag_set(KDBG_WRAPPED);
	kdebug_enable = 0;
	kd_publish_state();
}

#pragma mark - Thread map

struct kd_map_walk {
	kd_threadmap *map;
	uint32_t slots;
	uint32_t count;
	uint64_t *tids;
	uint32_t ntids;
	bool kernel_done;
};

static int
kd_map_count_proc(proc_t p, void *arg)
{
	struct kd_map_walk *w = arg;
	task_t task = proc_task(p);

	if (task != TASK_NULL) {
		w->count += (uint32_t)get_task_numacts(task);
	}
	return PROC_RETURNED;
}

static int
kd_map_fill_proc(proc_t p, void *arg)
{
	struct kd_map_walk *w = arg;
	task_t task = proc_task(p);
	const char *name;
	int n;

	if (task == TASK_NULL || w->count >= w->slots ||
	    (p == kernproc && w->kernel_done)) {
		return PROC_RETURNED;
	}
	n = fill_taskthreadlist(task, w->tids, (int)w->ntids, true) /
	    (int)sizeof(uint64_t);
	name = proc_best_name(p);
	for (int i = 0; i < n && w->count < w->slots; i++) {
		kd_threadmap *e = &w->map[w->count++];

		e->thread = (uintptr_t)w->tids[i];
		e->valid = (p == kernproc) ? 1 : proc_getpid(p);
		strlcpy(e->command, name, sizeof(e->command));
	}
	return PROC_RETURNED;
}

/*
 * Builds a map of every thread; `*slots` gets the room allocated, which
 * leaves space for threads created while walking.
 */
static kd_threadmap *
kd_map_build(uint32_t *count, uint32_t *slots)
{
	struct kd_map_walk w = { 0 };

	proc_iterate(PROC_ALLPROCLIST, kd_map_count_proc, &w, NULL, NULL);
	w.slots = w.count + w.count / 4 + 64;
	w.count = 0;
	w.ntids = w.slots;
	w.map = kalloc_data(w.slots * sizeof(kd_threadmap), Z_WAITOK | Z_ZERO);
	w.tids = kalloc_data(w.ntids * sizeof(uint64_t), Z_WAITOK | Z_ZERO);
	if (w.map == NULL || w.tids == NULL) {
		if (w.map != NULL) {
			kfree_data(w.map, w.slots * sizeof(kd_threadmap));
		}
		if (w.tids != NULL) {
			kfree_data(w.tids, w.ntids * sizeof(uint64_t));
		}
		*count = 0;
		*slots = 0;
		return NULL;
	}
	/* kernel_task's threads come first (measured). */
	(void)kd_map_fill_proc(kernproc, &w);
	w.kernel_done = true;
	proc_iterate(PROC_ALLPROCLIST, kd_map_fill_proc, &w, NULL, NULL);
	kfree_data(w.tids, w.ntids * sizeof(uint64_t));
	*count = w.count;
	*slots = w.slots;
	return w.map;
}

static void
kd_map_free(void)
{
	if (kd_map != NULL) {
		kfree_data(kd_map, kd_map_slots * sizeof(kd_threadmap));
	}
	kd_map = NULL;
	kd_map_count = 0;
	kd_map_slots = 0;
	kd_flag_clear(KDBG_MAPINIT);
}

static void
kd_map_init(void)
{
	if (kd_flag(KDBG_MAPINIT)) {
		return;
	}
	kd_map = kd_map_build(&kd_map_count, &kd_map_slots);
	if (kd_map != NULL) {
		kd_flag_set(KDBG_MAPINIT);
	}
}

#pragma mark - CPU map

/* Every CPU is an application processor, named "AP" (measured). */
static uint32_t
kd_cpumap_count(void)
{
	return kd_cpus() + kd_ncoprocs;
}

static void
kd_cpumap_entry(uint32_t i, uint32_t *flags, const char **name)
{
	if (i < kd_ncpus) {
		*flags = 0;
		*name = "AP";
	} else {
		*flags = KDBG_CPUMAP_IS_IOP;
		*name = kd_coprocs[i - kd_ncpus].kc_name;
	}
}

/* The legacy map (KERN_KDCPUMAP, files): header and kd_cpumap entries. */
static void *
kd_cpumap_legacy(size_t *size)
{
	uint32_t n = kd_cpumap_count();
	kd_cpumap_header *hdr;
	kd_cpumap *cpus;

	*size = sizeof(*hdr) + n * sizeof(*cpus);
	hdr = kalloc_data(*size, Z_WAITOK | Z_ZERO);
	if (hdr == NULL) {
		return NULL;
	}
	hdr->version_no = RAW_VERSION1;
	hdr->cpu_count = n;
	cpus = (kd_cpumap *)(hdr + 1);
	for (uint32_t i = 0; i < n; i++) {
		const char *name;

		cpus[i].cpu_id = i;
		kd_cpumap_entry(i, &cpus[i].flags, &name);
		strlcpy(cpus[i].name, name, sizeof(cpus[i].name));
	}
	return hdr;
}

static void *
kd_cpumap_long(size_t *size)
{
	uint32_t n = kd_cpumap_count();
	kd_cpumap_header *hdr;
	kd_cpumap_ext *cpus;

	*size = sizeof(*hdr) + n * sizeof(*cpus);
	hdr = kalloc_data(*size, Z_WAITOK | Z_ZERO);
	if (hdr == NULL) {
		return NULL;
	}
	hdr->version_no = 1;
	hdr->cpu_count = n;
	cpus = (kd_cpumap_ext *)(hdr + 1);
	for (uint32_t i = 0; i < n; i++) {
		const char *name;

		cpus[i].cpu_id = i;
		kd_cpumap_entry(i, &cpus[i].flags, &name);
		strlcpy(cpus[i].name, name, sizeof(cpus[i].name));
	}
	return hdr;
}

#pragma mark - Setup and reset

static void
kd_typefilter_alloc(void)
{
	vm_offset_t addr = 0;

	if (kd_typefilter != NULL) {
		return;
	}
	if (kmem_alloc(kernel_map, &addr, KDBG_TYPEFILTER_BITMAP_SIZE,
	    KMA_NOFAIL | KMA_PERMANENT | KMA_DATA_SHARED | KMA_ZERO,
	    VM_KERN_MEMORY_DIAG) != KERN_SUCCESS) {
		return;
	}
	os_atomic_store(&kd_typefilter, (uint8_t *)addr, release);
}

static int
kd_clear_proc(proc_t p, __unused void *arg)
{
	p->p_kdebug = 0;
	return PROC_RETURNED;
}

/* Called by ktrace, with the ktrace lock held. */
void
kdebug_reset(void)
{
	ktrace_assert_lock_held();

	kernel_debug_disable();
	kd_wake_armed = false;
	kds_free();
	kd_map_free();
	if (kd_flag(KDBG_PIDCHECK | KDBG_PIDEXCLUDE)) {
		proc_iterate(PROC_ALLPROCLIST, kd_clear_proc, NULL, NULL, NULL);
	}
	if (kd_typefilter != NULL) {
		bzero(kd_typefilter, KDBG_TYPEFILTER_BITMAP_SIZE);
	}
	kd_range_lo = kd_range_hi = 0;
	bzero(kd_values, sizeof(kd_values));
	bzero(kd_matchers, sizeof(kd_matchers));
	kd_match_hit = false;
	kd_nevents_asked = 0;
	kd_nevents = 0;
	os_atomic_store(&kd_flags, 0, relaxed);
	kd_publish_state();
}

static int kd_setup_streams(uint32_t nstreams, uint32_t ncpus,
    uint32_t min_blocks);

static int
kd_setup(void)
{
	return kd_setup_streams(kd_cpumap_count(), kd_cpus(), KDS_MIN_BLOCKS);
}

/*
 * Boot-args, named in bsd/sys/ktrace.h of xnu-12377.121.6 (lines 89-92,
 * APSL 2.0): with trace=<n_events> the kernel starts tracing at boot, and
 * with trace_wake=<n_events> on the wake path out of hibernation (Intel
 * only).
 *
 * At STARTUP(KTRACE) no process exists and ml_wait_max_cpus() would wait
 * for the platform, so the storage gets a stream for every possible CPU
 * and coprocessor, its minimum size counts the CPUs of
 * ml_early_cpu_max_number() (osfmk/machine/machine_routines.h:90-103,
 * usable after STARTUP_SUB_TUNABLES; on x86 the CPUs ACPI reports, capped
 * by cpus=, osfmk/i386/machine_routines.c:855-865 and i386_init.c:966-972,
 * all APSL 2.0), and no thread map is made. The kernel owns ktrace until
 * user space resets it.
 */

static uint32_t
kd_boot_cpus(void)
{
	int max = ml_early_cpu_max_number();

	return (uint32_t)MIN(MAX(max + 1, 1), (int)KDS_MAX_CPUS);
}

static int
kd_kernel_setup(uint32_t nevents)
{
	int error;

	ktrace_start_single_threaded();
	ktrace_kernel_configure(KTRACE_KDEBUG);
	kd_nevents_asked = (int)MIN(nevents, (uint32_t)INT32_MAX);
	error = kd_setup_streams(KDS_MAX_STREAMS, kd_boot_cpus(),
	    KDS_MIN_BLOCKS_BOOT);
	ktrace_end_single_threaded();
	return error;
}

/*
 * STARTUP(KTRACE), from bsd/kern/kern_ktrace.c.
 *
 * MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15), not read, and none
 * reaches user space: the boot-args for wrapping mode, for a type filter at
 * boot and for writing the events at panic, the one-letter boot-arg, the
 * console message when boot tracing starts, and the kdebug debug sysctl node
 * with its two children. None has a source among the allowed files and none is
 * a number that can be measured. Instead, a boot-arg that starts with "trace_"
 * and that kdebug does not read is reported on the console
 * (kd_report_boot_args() below).
 */

#define KD_BOOT_ARG_PREFIX "trace_"

/* The "trace_" boot-args kdebug reads; "trace" itself has no underscore. */
static const char *const kd_boot_args_read[] = { "trace_wake" };

/*
 * The command line is walked as PE_parse_boot_argn() reads it
 * (pexpert/gen/bootargs.c:96-186 and isargsep() at 321-328, APSL 2.0):
 * arguments are separated by spaces and tabs, and a name ends at '=' or at
 * a separator. A name may start with '-' (a flag); such a name does not
 * start with "trace_".
 */
static inline bool
kd_boot_arg_sep(char c)
{
	return c == ' ' || c == '\t' || c == '\0';
}

static size_t
kd_boot_arg_name_len(const char *arg)
{
	size_t len = 0;

	while (!kd_boot_arg_sep(arg[len]) && arg[len] != '=') {
		len++;
	}
	return len;
}

/* The next argument at or after `p`, or NULL at the end of the line. */
static const char *
kd_boot_arg_next(const char *p)
{
	while (*p == ' ' || *p == '\t') {
		p++;
	}
	return *p == '\0' ? NULL : p;
}

static const char *
kd_boot_arg_skip(const char *p)
{
	while (!kd_boot_arg_sep(*p)) {
		p++;
	}
	return p;
}

static bool
kd_boot_arg_is_read(const char *name, size_t len)
{
	for (size_t i = 0; i < sizeof(kd_boot_args_read) /
	    sizeof(kd_boot_args_read[0]); i++) {
		if (strlen(kd_boot_args_read[i]) == len &&
		    strncmp(kd_boot_args_read[i], name, len) == 0) {
			return true;
		}
	}
	return false;
}

/* Whether an argument before `arg` on the line has the same name. */
static bool
kd_boot_arg_seen(const char *line, const char *arg, size_t len)
{
	for (const char *p = kd_boot_arg_next(line); p != NULL && p < arg;
	    p = kd_boot_arg_next(kd_boot_arg_skip(p))) {
		if (kd_boot_arg_name_len(p) == len && strncmp(p, arg, len) == 0) {
			return true;
		}
	}
	return false;
}

/*
 * Reports, once each, the boot-args that start with "trace_" and that
 * kdebug does not read, under the name they came with: an unsupported
 * tracing boot-arg is not ignored in silence (maintainer's decision of
 * 2026-12-09). The line comes from PE_boot_args()
 * (pexpert/pexpert/pexpert.h:348, APSL 2.0). The message is Minkar's own.
 */
static void
kd_report_boot_args(void)
{
	const char *line = PE_boot_args();
	size_t plen = strlen(KD_BOOT_ARG_PREFIX);

	if (line == NULL) {
		return;
	}
	for (const char *p = kd_boot_arg_next(line); p != NULL;
	    p = kd_boot_arg_next(kd_boot_arg_skip(p))) {
		size_t len = kd_boot_arg_name_len(p);

		if (len < plen || strncmp(p, KD_BOOT_ARG_PREFIX, plen) != 0 ||
		    kd_boot_arg_is_read(p, len) || kd_boot_arg_seen(line, p, len)) {
			continue;
		}
		printf("kdebug: boot-arg %.*s is not supported, ignored\n",
		    (int)len, p);
	}
}

void
kdebug_startup(void)
{
	uint32_t n = 0;

	kd_report_boot_args();
	if (PE_parse_boot_argn("trace", &n, sizeof(n)) && n != 0) {
		if (kd_kernel_setup(n) == 0) {
			/*
			 * Boot tracing does not wrap: once the storage is full it
			 * stops, keeping the first events (measured on the
			 * reference with trace=1, 100000 and 300000 and 1 to 16
			 * CPUs: KERN_KDGETBUF right after boot reads flags
			 * 0x8000010a, KDBG_NOWRAP and KDBG_WRAPPED set, and nolog
			 * 1). trace_wake= was not measured and keeps wrapping.
			 */
			kd_flag_set(KDBG_NOWRAP);
			kdebug_enable = KDEBUG_ENABLE_TRACE;
			kd_publish_state();
		}
		return;
	}
	/* The wake path cannot allocate: the storage is made now. */
	if (PE_parse_boot_argn("trace_wake", &n, sizeof(n)) && n != 0 &&
	    kd_kernel_setup(n) == 0) {
		kd_wake_armed = true;
	}
}

/*
 * From the wake path (osfmk/i386/acpi.c) while tracing is off: starts the
 * tracing trace_wake= asked for, once, if user space has not reset ktrace
 * since boot. Returns the time it took.
 */
uint64_t
kdebug_wake(void)
{
	uint64_t start;

	if (!kd_wake_armed) {
		return 0;
	}
	kd_wake_armed = false;
	if (!kd_flag(KDBG_BUFINIT)) {
		return 0;
	}
	start = mach_absolute_time();
	kdebug_enable = KDEBUG_ENABLE_TRACE;
	kd_publish_state();
	return mach_absolute_time() - start;
}

/*
 * The most events the storage may hold: half of the memory (measured with
 * 4288217088 bytes: asking for 2147483647 events gives 33501184, the
 * 33501696 of max_mem / 2 / 64 rounded down to whole blocks).
 */
static uint64_t
kd_max_events(void)
{
	return (max_mem / 2) / sizeof(kd_buf);
}

/*
 * `nstreams` streams are made; the minimum size is `min_blocks` blocks plus
 * KDS_MIN_BLOCKS_PER_CPU per CPU of `ncpus` (see kdebug_store.h).
 */
static int
kd_setup_streams(uint32_t nstreams, uint32_t ncpus, uint32_t min_blocks)
{
	uint64_t want = (kd_nevents_asked > 0) ? (uint64_t)kd_nevents_asked : 0;
	uint64_t blocks;
	uint32_t nevents;
	int error;

	want = MIN(want, kd_max_events());
	blocks = want / KDS_BLOCK_EVENTS;
	blocks = MAX(blocks, min_blocks + (uint64_t)KDS_MIN_BLOCKS_PER_CPU * ncpus);
	nevents = (uint32_t)MIN(blocks * KDS_BLOCK_EVENTS,
	    (uint64_t)INT32_MAX / KDS_BLOCK_EVENTS * KDS_BLOCK_EVENTS);

	kernel_debug_disable();
	kd_map_free();
	kd_flag_clear(KDBG_BUFINIT | KDBG_WRAPPED);
	kd_nevents = 0;
	error = kds_init(nevents, nstreams);
	if (error != 0) {
		return error;
	}
	kd_nevents = nevents;
	kd_nevents_asked = (int)kd_nevents;
	kd_flag_set(KDBG_BUFINIT);
	return 0;
}

static int
kd_enable(int value)
{
	if (value == 0) {
		kernel_debug_disable();
		return 0;
	}
	if (value != KDEBUG_ENABLE_TRACE && value != KDEBUG_ENABLE_PPT) {
		return EINVAL;
	}
	if (!kd_flag(KDBG_BUFINIT)) {
		return EINVAL;
	}
	kd_map_init();
	kd_match_hit = false;
	kdebug_enable = (unsigned int)value;
	kd_publish_state();
	kd_coprocs_call(KD_CALLBACK_KDEBUG_ENABLED, NULL);
	return 0;
}

#pragma mark - Reading

/* Where events and maps go: a user buffer, or a file. */
struct kd_sink {
	user_addr_t ks_ubuf;
	vnode_t ks_vp;
	vfs_context_t ks_ctx;
	off_t ks_off;
};

static int
kd_sink_write(struct kd_sink *s, const void *buf, size_t len)
{
	int error, resid = 0;

	if (len == 0) {
		return 0;
	}
	if (s->ks_vp == NULLVP) {
		error = copyout(buf, s->ks_ubuf, len);
		if (error == 0) {
			s->ks_ubuf += len;
		}
		return error;
	}
	error = vn_rdwr(UIO_WRITE, s->ks_vp, (caddr_t)(uintptr_t)buf, (int)len,
	    s->ks_off, UIO_SYSSPACE, IO_NODELOCKED | IO_UNIT,
	    vfs_context_ucred(s->ks_ctx), &resid, vfs_context_proc(s->ks_ctx));
	if (error == 0 && resid != 0) {
		error = EIO;
	}
	if (error == 0) {
		s->ks_off += (off_t)len;
	}
	return error;
}

/*
 * Moves up to `max` events (0: all) to the sink, as raw kd_bufs or, with
 * `chunked`, in chunks of KD_V3_CHUNK_EVENTS each after a header (format
 * measured from the reference, see the log).
 */
#define KD_V3_CHUNK_EVENTS 8192U
#define KD_V3_CHUNK_TAG    0x00001e00U

struct kd_v3_chunk {
	uint32_t tag;
	uint32_t version;
	uint64_t length;
	uint64_t reserved;
};

static int
kd_read_events(struct kd_sink *s, uint64_t max, bool chunked, uint64_t *count)
{
	kd_buf *batch;
	uint64_t cutoff, moved = 0;
	int error = 0;

	*count = 0;
	if (!kd_flag(KDBG_BUFINIT)) {
		return EINVAL;
	}
	kd_coprocs_call(KD_CALLBACK_SYNC_FLUSH, NULL);
	batch = kalloc_data((chunked ? KD_V3_CHUNK_EVENTS : KD_BATCH) *
	    sizeof(kd_buf), Z_WAITOK);
	if (batch == NULL) {
		return ENOMEM;
	}
	cutoff = kdebug_timestamp();

	for (;;) {
		uint32_t want = chunked ? KD_V3_CHUNK_EVENTS : KD_BATCH, n = 0;
		bool lost;

		if (max != 0 && max - moved < want) {
			want = (uint32_t)(max - moved);
		}
		if (want == 0) {
			break;
		}
		/* A chunk is gathered whole before its header is written. */
		while (n < want) {
			uint32_t got = kds_read(batch + n, want - n, cutoff, &lost);
			if (got == 0) {
				break;
			}
			n += got;
		}
		if (n == 0) {
			break;
		}
		if (chunked) {
			struct kd_v3_chunk ch = {
				.tag = KD_V3_CHUNK_TAG,
				.version = 1,
				.length = (uint64_t)n * sizeof(kd_buf),
			};
			error = kd_sink_write(s, &ch, sizeof(ch));
			if (error != 0) {
				break;
			}
		}
		error = kd_sink_write(s, batch, n * sizeof(kd_buf));
		if (error != 0) {
			break;
		}
		moved += n;
		if (n < want) {
			break;
		}
	}

	kfree_data(batch, (chunked ? KD_V3_CHUNK_EVENTS : KD_BATCH) *
	    sizeof(kd_buf));
	kd_flag_clear(KDBG_WRAPPED);
	if (kd_match_hit) {
		kd_match_hit = false;
		kernel_debug_disable();
	}
	*count = moved;
	return error;
}

/*
 * The legacy map file: RAW_header, thread_count map entries (the threads,
 * then zeroed entries), the CPU map, padded to a page. Without a thread map
 * the entries are all zero and the result is ENODATA, after writing the
 * file. thread_count is measured on the reference: with n threads in the
 * map it is (n / 128 + 3) * 128, in steps of 128 entries (a page of 32-byte
 * entries) at n = 256, 384, 512, ...; 1980 measurements, n from 151 to
 * 2596, with 1, 2, 4, 8 and 16 CPUs, none off the rule. Without a map it
 * is 384, the same rule with n = 0.
 */
#define KD_MAP_FILE_STEP     128U
#define KD_MAP_FILE_SPARE    3U
static int
kd_write_map(struct kd_sink *s)
{
	RAW_header hdr = { 0 };
	clock_sec_t secs;
	clock_usec_t usecs;
	void *cpumap;
	size_t cpumap_size, written;
	bool have_map = kd_flag(KDBG_MAPINIT);
	uint32_t slots, used = have_map ? kd_map_count : 0;
	int error;

	clock_get_calendar_microtime(&secs, &usecs);
	hdr.version_no = RAW_VERSION1;
	slots = (used / KD_MAP_FILE_STEP + KD_MAP_FILE_SPARE) * KD_MAP_FILE_STEP;
	hdr.thread_count = (int)slots;
	hdr.TOD_secs = (uint64_t)secs;
	hdr.TOD_usecs = (uint32_t)usecs;

	cpumap = kd_cpumap_legacy(&cpumap_size);
	if (cpumap == NULL) {
		return ENOMEM;
	}
	error = kd_sink_write(s, &hdr, sizeof(hdr));
	written = sizeof(hdr);
	if (error == 0 && used != 0) {
		error = kd_sink_write(s, kd_map, used * sizeof(kd_threadmap));
		written += used * sizeof(kd_threadmap);
	}
	if (error == 0) {
		size_t zsize = (slots - used) * sizeof(kd_threadmap);
		void *zeros = kalloc_data(zsize, Z_WAITOK | Z_ZERO);

		if (zeros == NULL) {
			error = ENOMEM;
		} else {
			error = kd_sink_write(s, zeros, zsize);
			written += zsize;
			kfree_data(zeros, zsize);
		}
	}
	if (error == 0) {
		error = kd_sink_write(s, cpumap, cpumap_size);
		written += cpumap_size;
	}
	kfree_data(cpumap, cpumap_size);
	if (error == 0 && (written & PAGE_MASK) != 0) {
		size_t pad = PAGE_SIZE - (written & PAGE_MASK);
		void *zeros = kalloc_data(pad, Z_WAITOK | Z_ZERO);

		if (zeros == NULL) {
			return ENOMEM;
		}
		error = kd_sink_write(s, zeros, pad);
		kfree_data(zeros, pad);
	}
	if (error == 0) {
		kd_map_free();
		if (!have_map) {
			error = ENODATA;
		}
	}
	return error;
}

/* Runs `fn` with a sink on the vnode of descriptor `fd`. */
static int
kd_with_fd(int fd, int (*fn)(struct kd_sink *, void *), void *arg)
{
	proc_t p = current_proc();
	struct fileproc *fp;
	vnode_t vp;
	struct vfs_context ctx = {
		.vc_thread = current_thread(),
	};
	struct kd_sink s = { 0 };
	int error;

	error = fp_getfvp(p, fd, &fp, &vp);
	if (error != 0) {
		return error;
	}
	ctx.vc_ucred = fp->fp_glob->fg_cred;
	error = vnode_getwithref(vp);
	if (error == 0) {
		s.ks_vp = vp;
		s.ks_ctx = &ctx;
		s.ks_off = fp->fp_glob->fg_offset;
		error = fn(&s, arg);
		fp->fp_glob->fg_offset = s.ks_off;
		vnode_put(vp);
	}
	fp_drop(p, fd, fp, 0);
	return error;
}

struct kd_events_job {
	uint64_t max;
	bool chunked;
	uint64_t count;
};

static int
kd_events_to_sink(struct kd_sink *s, void *arg)
{
	struct kd_events_job *job = arg;

	return kd_read_events(s, job->max, job->chunked, &job->count);
}

static int
kd_map_to_sink(struct kd_sink *s, __unused void *arg)
{
	return kd_write_map(s);
}

/*
 * At panic and shutdown (bsd/kern/kern_shutdown.c:259-262 and
 * osfmk/kern/debug.c:325-327,1312 of xnu-12377.121.6 name the callers and the
 * paths). MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15), no file is
 * written for anything to read: the format of the file has no source and cannot
 * be measured (the test disk does not keep what the VM writes), so nothing is
 * written.
 */
void
kdbg_dump_trace_to_file(__unused const char *filename, __unused bool reenable)
{
}

#pragma mark - kern.kdebug

static int
kd_copyin_arg(struct sysctl_req *req, void *buf, size_t size)
{
	int error;

	if (req->oldptr == USER_ADDR_NULL) {
		return EINVAL;
	}
	if (req->oldlen < size) {
		return EINVAL;
	}
	error = copyin(req->oldptr, buf, size);
	if (error == 0) {
		/* The length reported is what was read (measured). */
		req->oldidx = size;
	}
	return error;
}

/*
 * Copies `size` bytes of a result, at most what the caller's buffer holds,
 * and reports the whole size (as the reference does).
 */
static int
kd_copyout_whole(struct sysctl_req *req, const void *buf, size_t size)
{
	int error = 0;

	if (req->oldptr != USER_ADDR_NULL) {
		error = copyout(buf, req->oldptr, MIN(size, req->oldlen));
		req->oldlen = size;
	}
	req->oldidx = size;
	return error;
}

static int
kd_set_regs(struct sysctl_req *req)
{
	kd_regtype reg;
	int error = kd_copyin_arg(req, &reg, sizeof(reg));

	if (error != 0) {
		return error == EFAULT ? EFAULT : EINVAL;
	}
	switch (reg.type) {
	case KDBG_CLASSTYPE:
		/*
		 * Classes value1 <= class < value2, each taken modulo 256; with
		 * value2 0 modulo 256 no class passes (measured: (1, 3) passes 1-2,
		 * (254, 255) passes 254, (255, 0), (1, 256) and (254, 256) pass
		 * none, (256, 258) passes 0-1).
		 */
		kd_range_lo = (reg.value1 & 0xff) << KDBG_CLASS_OFFSET;
		if ((reg.value2 & 0xff) == 0) {
			kd_range_lo = 1;
			kd_range_hi = 0;
		} else {
			kd_range_hi = ((reg.value2 & 0xff) << KDBG_CLASS_OFFSET) - 1;
		}
		break;
	case KDBG_SUBCLSTYPE:
		/*
		 * One subclass, both values taken modulo 256; subclass 255
		 * lets nothing pass (measured: (33, 5) passes 33/5, (33, 300)
		 * passes 33/44, (289, 5) passes 33/5, and (33, 255), (34, 255),
		 * (0, 255), (32, 255) and (255, 255) pass nothing).
		 */
		if ((reg.value2 & 0xff) == 0xff) {
			kd_range_lo = 1;
			kd_range_hi = 0;
			break;
		}
		kd_range_lo = ((reg.value1 & 0xff) << KDBG_CLASS_OFFSET) |
		    ((reg.value2 & 0xff) << KDBG_SUBCLASS_OFFSET);
		kd_range_hi = kd_range_lo | ~KDBG_CSC_MASK;
		break;
	case KDBG_RANGETYPE:
		kd_range_lo = reg.value1;
		kd_range_hi = reg.value2;
		break;
	case KDBG_TYPENONE:
		kd_flag_clear(KDBG_RANGECHECK | KDBG_VALCHECK);
		return 0;
	case KDBG_VALCHECK:
		/* The flag's value: bsd/sys/kdebug_private.h:459 (APSL 2.0). */
		kd_values[0] = reg.value1;
		kd_values[1] = reg.value2;
		kd_values[2] = reg.value3;
		kd_values[3] = reg.value4;
		kd_flag_clear(KDBG_TYPEFILTER_CHECK | KDBG_RANGECHECK);
		kd_flag_set(KDBG_VALCHECK);
		kd_publish_state();
		return 0;
	default:
		return EINVAL;
	}
	kd_flag_clear(KDBG_TYPEFILTER_CHECK | KDBG_VALCHECK);
	kd_flag_set(KDBG_RANGECHECK);
	kd_publish_state();
	return 0;
}

static int
kd_set_pid(struct sysctl_req *req, bool exclude)
{
	kd_regtype reg;
	proc_t p;
	int error = kd_copyin_arg(req, &reg, sizeof(reg));

	if (error != 0) {
		return error == EFAULT ? EFAULT : EINVAL;
	}
	p = proc_find((int)reg.value1);
	if (p == PROC_NULL) {
		return ESRCH;
	}
	if (reg.value2 != 0) {
		kd_flag_set(exclude ? KDBG_PIDEXCLUDE : KDBG_PIDCHECK);
		kd_flag_clear(exclude ? KDBG_PIDCHECK : KDBG_PIDEXCLUDE);
		p->p_kdebug = 1;
	} else {
		p->p_kdebug = 0;
	}
	proc_rele(p);
	return 0;
}

static int
kd_set_typefilter(struct sysctl_req *req)
{
	uint8_t *tmp;
	int error;

	if (req->oldlen != KDBG_TYPEFILTER_BITMAP_SIZE) {
		return EINVAL;
	}
	if (req->oldptr == USER_ADDR_NULL) {
		return EFAULT;
	}
	tmp = kalloc_data(KDBG_TYPEFILTER_BITMAP_SIZE, Z_WAITOK);
	if (tmp == NULL) {
		return ENOMEM;
	}
	error = copyin(req->oldptr, tmp, KDBG_TYPEFILTER_BITMAP_SIZE);
	if (error == 0) {
		kd_typefilter_alloc();
		if (kd_typefilter == NULL) {
			error = ENOMEM;
		}
	}
	if (error == 0) {
		/* The class of the trace's own events is always on. */
		memset(tmp + (DBG_TRACE << KDBG_CLASS_OFFSET >> KDBG_CSC_OFFSET) / 8,
		    0xff, 256 / 8);
		memcpy(kd_typefilter, tmp, KDBG_TYPEFILTER_BITMAP_SIZE);
		kd_flag_clear(KDBG_RANGECHECK | KDBG_VALCHECK);
		kd_flag_set(KDBG_TYPEFILTER_CHECK);
		kd_publish_state();
		kd_coprocs_call(KD_CALLBACK_TYPEFILTER_CHANGED, kd_typefilter);
		req->oldidx = KDBG_TYPEFILTER_BITMAP_SIZE;
	}
	kfree_data(tmp, KDBG_TYPEFILTER_BITMAP_SIZE);
	return error;
}

static int
kd_thread_map(struct sysctl_req *req)
{
	size_t size;
	int error;

	if (!kd_flag(KDBG_MAPINIT)) {
		return ENODATA;
	}
	size = kd_map_count * sizeof(kd_threadmap);
	if (req->oldptr == USER_ADDR_NULL || req->oldlen < size) {
		return EINVAL;
	}
	error = copyout(kd_map, req->oldptr, size);
	if (error == 0) {
		kd_map_free();
		req->oldidx = req->oldlen;
	}
	return error;
}

static int
kd_current_thread_map(struct sysctl_req *req)
{
	uint32_t count, slots;
	kd_threadmap *map;
	int error;

	if (req->oldptr == USER_ADDR_NULL) {
		return EFAULT;
	}
	map = kd_map_build(&count, &slots);
	if (map == NULL) {
		return ENOMEM;
	}
	/* Only what fits is copied; the reference copies past the buffer. */
	error = kd_copyout_whole(req, map, count * sizeof(kd_threadmap));
	kfree_data(map, slots * sizeof(kd_threadmap));
	return error;
}

static int
kd_cpu_map(struct sysctl_req *req, bool ext)
{
	size_t size;
	void *map;
	int error;

	if (!kd_flag(KDBG_BUFINIT)) {
		return EINVAL;
	}
	map = ext ? kd_cpumap_long(&size) : kd_cpumap_legacy(&size);
	if (map == NULL) {
		return ENOMEM;
	}
	error = kd_copyout_whole(req, map, size);
	kfree_data(map, size);
	return error;
}

static int
kd_edm(struct sysctl_req *req, bool set)
{
	kd_event_matcher m[2];
	int error;

	if (req->oldptr == USER_ADDR_NULL || req->oldlen != sizeof(m)) {
		return ERANGE;
	}
	if (!set) {
		error = copyout(kd_matchers, req->oldptr, sizeof(m));
		if (error == 0) {
			req->oldidx = sizeof(m);
		}
		return error;
	}
	error = copyin(req->oldptr, m, sizeof(m));
	if (error == 0) {
		memcpy(kd_matchers, m, sizeof(m));
		kd_match_hit = false;
		req->oldidx = sizeof(m);
	}
	return error;
}

/*
 * KERN_KDBUFWAIT with a value, KERN_KDWRITETR and KERN_KDWRITETR_V3 wait,
 * with the ktrace lock dropped, until half of the storage is in use. There
 * is no time limit (measured: waits of 1 and 3000 ms both took about 12 s
 * on an idle system, and with tracing off neither call returned); a signal
 * ends the wait.
 */
static int kd_wait_chan;

static int
kd_wait_half(void)
{
	int error = 0;

	ktrace_unlock();
	while (kds_ready() && kds_used() < kds_capacity() / 2) {
		error = tsleep(&kd_wait_chan, PRIBIO | PCATCH, "kdbufwait",
		    MAX(hz / 100, 1));
		if (error == EWOULDBLOCK) {
			error = 0;
		} else if (error != 0) {
			error = EINTR;
			break;
		}
	}
	ktrace_lock();
	return error;
}

static int
kd_get_info(struct sysctl_req *req)
{
	kbufinfo_t info = { 0 };
	size_t size;

	info.nkdbufs = kd_nevents_asked;
	info.nolog = (kdebug_enable == 0);
	info.flags = os_atomic_load(&kd_flags, relaxed) | KDBG_LP64;
	info.nkdthreads = kd_flag(KDBG_MAPINIT) ? (int)kd_map_count : 0;
	/* The owner of ktrace, -1 if none (measured). */
	info.bufid = ktrace_get_owning_pid();
	if (info.bufid == 0) {
		info.bufid = -1;
	}

	if (req->oldptr == USER_ADDR_NULL) {
		return 0;
	}
	size = MIN(req->oldlen, sizeof(info));
	req->oldidx = size;
	return copyout(&info, req->oldptr, size);
}

static bool
kd_op_reads(int op)
{
	switch (op) {
	case KERN_KDGETBUF:
	case KERN_KDREADCURTHRMAP:
	case KERN_KDCPUMAP:
	case KERN_KDCPUMAP_EXT:
	case KERN_KDGET_EDM:
	case KERN_KDBUFWAIT:
		return true;
	default:
		return false;
	}
}

static int
kd_sysctl_op(int op, int value, bool has_value, struct sysctl_req *req)
{
	struct kd_events_job job = { 0 };
	int error;

	switch (op) {
	case KERN_KDEFLAGS:
		if (value < 0) {
			return EINVAL;
		}
		kd_flag_set((uint32_t)value & KDBG_USERFLAGS);
		return 0;
	case KERN_KDDFLAGS:
		if (value < 0) {
			return EINVAL;
		}
		kd_flag_clear((uint32_t)value & KDBG_USERFLAGS);
		return 0;
	case KERN_KDENABLE:
		return kd_enable(value);
	case KERN_KDSETBUF:
		/*
		 * The value is taken as unsigned and capped at once to half of
		 * the memory (measured with 4288217088 bytes: -1 reads back as
		 * 33501696 before KERN_KDSETUP, that is max_mem / 2 / 64).
		 */
		if (!has_value) {
			return EINVAL;
		}
		kd_nevents_asked = (int)MIN((uint64_t)(uint32_t)value,
		    MIN(kd_max_events(), (uint64_t)INT32_MAX));
		return 0;
	case KERN_KDGETBUF:
		return kd_get_info(req);
	case KERN_KDSETUP:
		return kd_setup();
	case KERN_KDREMOVE:
		ktrace_reset(KTRACE_KDEBUG);
		return 0;
	case KERN_KDSETREG:
		return kd_set_regs(req);
	case KERN_KDGETREG:
		/* Measured: EINVAL, the buffer left untouched. */
		return EINVAL;
	case KERN_KDREADTR:
		if (!kd_flag(KDBG_BUFINIT)) {
			return EINVAL;
		}
		if (req->oldptr == USER_ADDR_NULL ||
		    req->oldlen < sizeof(kd_buf)) {
			return EINVAL;
		}
		{
			struct kd_sink s = { .ks_ubuf = req->oldptr };
			error = kd_read_events(&s, req->oldlen / sizeof(kd_buf),
			    false, &job.count);
		}
		if (error == 0) {
			req->oldidx = (size_t)job.count;
		}
		return error;
	case KERN_KDPIDTR:
		return kd_set_pid(req, false);
	case KERN_KDPIDEX:
		return kd_set_pid(req, true);
	case KERN_KDTHRMAP:
		return kd_thread_map(req);
	case KERN_KDWRITETR:
	case KERN_KDWRITETR_V3:
		if (!kd_flag(KDBG_BUFINIT)) {
			return EINVAL;
		}
		error = kd_wait_half();
		if (error != 0) {
			return error;
		}
		if (!kd_flag(KDBG_BUFINIT)) {
			return EINVAL;
		}
		/*
		 * All the events are written, whatever the length passed, and
		 * the length returned is their number; the file holds a
		 * TRACE_WRITING_EVENTS start event with zero arguments near its
		 * end (measured with lengths 1, 50, 1000, 5000 and 50000, raw
		 * and V3).
		 */
		job.chunked = (op == KERN_KDWRITETR_V3);
		job.max = 0;
		kernel_debug(TRACE_WRITING_EVENTS | DBG_FUNC_START, 0, 0, 0, 0, 0);
		error = kd_with_fd(value, kd_events_to_sink, &job);
		if (error == 0) {
			req->oldidx = (size_t)job.count;
			/*
			 * Once written, the matching end event, with the number of
			 * events written in its first argument and the others zero,
			 * stays in the storage (measured on the reference with 2
			 * and 8 CPUs, 20 writes, raw and V3: 0x0702000e, arg1 the
			 * length returned (90616 after a write that returned
			 * 90616), before any event emitted after the call;
			 * filtered like any DBG_TRACE event).
			 */
			kernel_debug(TRACE_WRITING_EVENTS | DBG_FUNC_END,
			    (uintptr_t)job.count, 0, 0, 0, 0);
		}
		return error;
	case KERN_KDWRITEMAP:
		return kd_with_fd(value, kd_map_to_sink, NULL);
	case KERN_KDREADCURTHRMAP:
		return kd_current_thread_map(req);
	case KERN_KDSET_TYPEFILTER:
		return kd_set_typefilter(req);
	case KERN_KDBUFWAIT:
		if (value > 0) {
			error = kd_wait_half();
			if (error != 0) {
				return error;
			}
		}
		req->oldidx = 1;
		return 0;
	case KERN_KDCPUMAP:
		return kd_cpu_map(req, false);
	case KERN_KDCPUMAP_EXT:
		return kd_cpu_map(req, true);
	case KERN_KDSET_EDM:
		return kd_edm(req, true);
	case KERN_KDGET_EDM:
		return kd_edm(req, false);
	case KERN_KDTEST:
		/*
		 * Measured: ENOTSUP for tests 1, 2, 3, 5 and 8 (the reference is
		 * a RELEASE kernel; the DEVELOPMENT tests are not provided).
		 */
	default:
		return ENOTSUP;
	}
}

static int
sysctl_kdebug_ops SYSCTL_HANDLER_ARGS
{
#pragma unused(oidp)
	int *name = arg1;
	int namelen = arg2;
	int op, value, error;

	if (namelen < 1) {
		return ENOTSUP;
	}
	op = name[0];
	/* A missing value acts as a negative one (measured: EINVAL). */
	value = (namelen > 1) ? name[1] : -1;

	ktrace_lock();
	error = kd_op_reads(op) ? ktrace_read_check() :
	    ktrace_configure(KTRACE_KDEBUG);
	if (error == 0) {
		error = kd_sysctl_op(op, value, namelen > 1, req);
	}
	ktrace_unlock();
	return error;
}

SYSCTL_PROC(_kern, KERN_KDEBUG, kdebug,
    CTLTYPE_NODE | CTLFLAG_RD | CTLFLAG_LOCKED, 0, 0, sysctl_kdebug_ops,
    NULL, "");

#pragma mark - System calls

/*
 * With tracing off the calls do nothing and succeed, without looking at
 * their arguments (measured).
 */
static int
kd_user_event(uint32_t code, uint64_t a1, uint64_t a2, uint64_t a3,
    uint64_t a4)
{
	if (!kd_tracing()) {
		return 0;
	}
	if (KDBG_EXTRACT_CLASS(code) == DBG_TRACE) {
		return EPERM;
	}
	kd_emit(code, (uintptr_t)a1, (uintptr_t)a2, (uintptr_t)a3,
	    (uintptr_t)a4, 0, false, 0);
	return 0;
}

int
kdebug_trace64(__unused struct proc *p, struct kdebug_trace64_args *uap,
    __unused int32_t *retval)
{
	return kd_user_event(uap->code, uap->arg1, uap->arg2, uap->arg3,
	           uap->arg4);
}

int
kdebug_trace(__unused struct proc *p, struct kdebug_trace_args *uap,
    __unused int32_t *retval)
{
	return kd_user_event(uap->code, uap->arg1, uap->arg2, uap->arg3,
	           uap->arg4);
}

int
kdebug_trace_string(__unused struct proc *p,
    struct kdebug_trace_string_args *uap, uint64_t *retval)
{
	uint64_t str_id = uap->str_id;
	char *buf = NULL;
	size_t len = 0;
	int error;

	*retval = 0;
	if (!kd_tracing()) {
		return 0;
	}
	if (KDBG_EXTRACT_CLASS(uap->debugid) == DBG_TRACE) {
		return EPERM;
	}
	/*
	 * A debugid the class filter drops returns 0, without error and without
	 * events, before any other argument is looked at (measured: a new
	 * string, a reused ID, an invalidation and a DBG_FUNC_START debugid all
	 * return 0 when filtered; the last is EINVAL when not filtered).
	 */
	if (!kd_class_allows(uap->debugid, false)) {
		return 0;
	}
	if (uap->str != USER_ADDR_NULL) {
		size_t done = 0;

		buf = kalloc_data(KD_STR_MAX + 1, Z_WAITOK | Z_ZERO);
		if (buf == NULL) {
			return ENOMEM;
		}
		error = copyinstr(uap->str, buf, KD_STR_MAX + 1, &done);
		if (error == ENAMETOOLONG) {
			error = 0;
			done = KD_STR_MAX + 1;
		}
		if (error != 0) {
			kfree_data(buf, KD_STR_MAX + 1);
			return error;
		}
		len = strnlen(buf, KD_STR_MAX);
	}
	error = kd_trace_string(uap->debugid, &str_id,
	    (buf != NULL) ? buf : NULL, len);
	if (buf != NULL) {
		kfree_data(buf, KD_STR_MAX + 1);
	}
	if (error == 0) {
		*retval = str_id;
	}
	return error;
}

/*
 * Maps the typefilter, read-only, into the caller; libsyscall checks it
 * before making a system call. It works with tracing off.
 */
int
kdebug_typefilter(__unused struct proc *p, struct kdebug_typefilter_args *uap,
    __unused int32_t *retval)
{
	mach_vm_offset_t uaddr = 0;
	mach_vm_size_t size = KDBG_TYPEFILTER_BITMAP_SIZE;
	kern_return_t kr;
	ipc_port_t entry;
	int error;

	if (uap->addr == USER_ADDR_NULL || uap->size == USER_ADDR_NULL) {
		return EINVAL;
	}

	ktrace_lock();
	kd_typefilter_alloc();
	if (kd_typefilter == NULL) {
		ktrace_unlock();
		return ENOMEM;
	}
	if (kd_typefilter_entry == IPC_PORT_NULL) {
		kr = mach_make_memory_entry_64(kernel_map, &size,
		    (mach_vm_offset_t)(uintptr_t)kd_typefilter,
		    MAP_MEM_VM_SHARE | VM_PROT_READ, &entry, IPC_PORT_NULL);
		if (kr != KERN_SUCCESS) {
			ktrace_unlock();
			return ENOMEM;
		}
		kd_typefilter_entry = entry;
	}
	entry = kd_typefilter_entry;
	ktrace_unlock();

	kr = mach_vm_map_kernel(get_task_map(current_task()), &uaddr,
	    KDBG_TYPEFILTER_BITMAP_SIZE, 0, VM_MAP_KERNEL_FLAGS_ANYWHERE(),
	    entry, 0, FALSE, VM_PROT_READ, VM_PROT_READ, VM_INHERIT_SHARE);
	if (kr != KERN_SUCCESS) {
		return ENOMEM;
	}

	if (proc_is64bit(current_proc())) {
		error = copyout(&uaddr, uap->addr, sizeof(uint64_t));
	} else {
		uint32_t a32 = (uint32_t)uaddr;
		error = copyout(&a32, uap->addr, sizeof(a32));
	}
	if (error != 0) {
		(void)mach_vm_deallocate(get_task_map(current_task()), uaddr,
		    KDBG_TYPEFILTER_BITMAP_SIZE);
	}
	return error;
}
