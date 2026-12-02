/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * kdebug: the kernel's event trace. Events (a debugid, four arguments,
 * the thread, the processor and the time) are kept in per-processor
 * chains of storage units, filtered by class (a typefilter), by debugid
 * range or value and by process, and read by the tracing tool through
 * the KERN_KDEBUG sysctls, or written to a file in the RAW (v1) or v3
 * formats. Also here: the kdebug_trace* system calls, trace strings,
 * the thread and processor maps, events from coprocessors (IOPs), and
 * tracing from boot.
 *
 * Written for Minkar in a clean room, from <sys/kdebug.h>,
 * <sys/kdebug_kernel.h>, <sys/kdebug_private.h>, the kernel's users of
 * these interfaces (ktrace, kperf, exec, threads, panic, shutdown), and
 * what the file it replaces does as seen from user space and at boot:
 * every control operation, its errors and flags, the event and string
 * encodings, the maps, the file formats, wrapping and the boot-time
 * configuration, measured one by one.
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/errno.h>
#include <sys/kernel.h>
#include <sys/proc_internal.h>
#include <sys/kauth.h>
#include <sys/sysctl.h>
#include <sys/sysproto.h>
#include <sys/vnode.h>
#include <sys/vnode_internal.h>
#include <sys/fcntl.h>
#include <sys/file_internal.h>
#include <sys/kdebug.h>
#include <sys/kdebug_private.h>
#include <sys/ktrace.h>

#include <mach/mach_types.h>
#include <mach/vm_map.h>
#include <mach/mach_vm.h>
#include <mach/memory_object_types.h>
#include <mach/host_info.h>
#include <kern/clock.h>
#include <kern/cpu_number.h>
#include <kern/cpu_data.h>
#include <kern/debug.h>
#include <kern/kalloc.h>
#include <kern/locks.h>
#include <kern/processor.h>
#include <kern/task.h>
#include <kern/thread.h>
#include <kern/telemetry.h>
#include <vm/vm_kern.h>
#include <vm/vm_map.h>
#include <machine/machine_routines.h>
#include <kperf/kperf.h>

#if defined(__x86_64__)
extern void commpage_update_kdebug_state(void);
#endif

#include <libkern/OSAtomic.h>

extern void task_act_iterate_wth_args(task_t, void (*)(thread_t, void *), void *);
extern kern_return_t mach_make_memory_entry_64(vm_map_t, memory_object_size_t *,
    memory_object_offset_t, vm_prot_t, ipc_port_t *, ipc_port_t);
extern void ipc_port_release_send(ipc_port_t);
extern unsigned int kdebug_serial;
extern unsigned int max_ncpus;
extern void IOSleep(unsigned int milliseconds);
extern kern_return_t host_info(host_t, host_flavor_t, host_info_t, mach_msg_type_number_t *);
extern int threads_count;
extern boolean_t kperf_kdebug_active;
extern void kperf_kdebug_handler(uint32_t debugid, uintptr_t *starting_fp);
extern bool early_boot;

#pragma mark - state

/* The events of a storage unit, and the units. */
#define EVENTS_PER_UNIT         2048
#define MIN_UNITS_PER_CPU       4
#define BOOT_EVENTS             (256 * EVENTS_PER_UNIT)  /* 524288 */
#define KD_NO_UNIT              UINT32_MAX

/* The 32 bytes of a string traced with its id, and of each later event. */
#define STR_FIRST_BYTES         16
#define STR_NEXT_BYTES          32
#define MAX_STRING              4096

struct kd_unit {
	uint32_t        next;           /* the next unit of the chain */
	uint32_t        written;        /* events written */
	uint32_t        read;           /* events read */
	kd_buf          events[EVENTS_PER_UNIT];
};

struct kd_cpu {
	uint32_t        head;           /* oldest unit */
	uint32_t        tail;           /* unit being written */
	uint32_t        lost;           /* events lost on this processor */
	uint32_t        pad;
};

static struct {
	uint32_t        flags;          /* KDBG_* */
	int             nolog;          /* events are not being kept */
	uint32_t        free_head;      /* the free units */
	uint32_t        units;          /* how many units there are */
	uint32_t        ncpus;          /* processors (and IOPs) with chains */
	uint64_t        oldest_time;    /* the oldest event kept, after a wrap */
	bool            continuous;     /* timestamps in continuous time */
	bool            lost_events;    /* events were lost since the last read */
	uint32_t        used;           /* units holding events */
} kd_ctrl = {
	.flags = KDBG_LOCKINIT | KDBG_LP64,
	.nolog = 1,
	.free_head = KD_NO_UNIT,
};

unsigned int kdebug_enable = 0;
int nkdbufs = 0;

static struct kd_unit *kd_units;        /* all the units */
static vm_size_t kd_units_size;
static struct kd_cpu *kd_cpus;
static vm_size_t kd_cpus_size;
static kd_buf *kd_copybuf;              /* for copying events out */
#define KD_COPYBUF_EVENTS       8192

static lck_grp_t *kd_lck_grp;
static lck_spin_t *kd_spin;             /* the units */

/* Range and value checks (KDBG_RANGECHECK, KDBG_VALCHECK). */
static uint32_t kdlog_beg, kdlog_end;
static uint32_t kdlog_value[4];

/* The typefilter: a bit per class and subclass. */
static uint8_t *kd_typefilter;          /* KDBG_TYPEFILTER_BITMAP_SIZE */
static ipc_port_t kd_typefilter_port;   /* a memory entry for user space */

/* The thread map of the session, and its size in entries. */
static kd_threadmap *kd_map;
static vm_size_t kd_map_size;
static unsigned int kd_map_count;

/* Coprocessors that trace through kernel_debug_enter. */
struct kd_iop {
	kd_callback_t   callback;
	uint32_t        cpu_id;
	struct kd_iop   *next;
};
static struct kd_iop *kd_iops;
static uint32_t kd_iop_count;

/* String ids: the boot count in the high bits, a counter below. */
static uint64_t kd_str_counter;

/* Early boot events, before the buffers exist. */
#define EARLY_EVENTS            1024
static kd_buf kd_early[EARLY_EVENTS];
static uint32_t kd_early_count;
static bool kd_early_overflow;
static bool kd_early_done;

static bool kd_inited;

static int kd_typefilter_alloc(void);
extern int mach_to_bsd_errno(kern_return_t);

#pragma mark - helpers

static uint64_t
kd_time(void)
{
	return kd_ctrl.continuous ? mach_continuous_time() : mach_absolute_time();
}

/* The processors there are (what the maps show), then the IOPs. */
static uint32_t
kd_real_cpus(void)
{
	host_basic_info_data_t hinfo;
	mach_msg_type_number_t count = HOST_BASIC_INFO_COUNT;

	if (host_info((host_t)1 /* BSD_HOST */, HOST_BASIC_INFO, (host_info_t)&hinfo, &count) !=
	    KERN_SUCCESS || hinfo.logical_cpu_max <= 0) {
		return 1;
	}
	return (uint32_t)hinfo.logical_cpu_max;
}

static uint32_t
kd_cpu_count(void)
{
	return kd_real_cpus() + kd_iop_count;
}

/* The chains cover every processor that may ever run, then the IOPs. */
static uint32_t
kd_chain_count(void)
{
	uint32_t n = (uint32_t)max_ncpus;

	return (n > kd_real_cpus() ? n : kd_real_cpus()) + kd_iop_count;
}

static void
kd_lock_init(void)
{
	if (kd_lck_grp != NULL) {
		return;
	}
	kd_lck_grp = lck_grp_alloc_init("kdebug", LCK_GRP_ATTR_NULL);
	kd_spin = lck_spin_alloc_init(kd_lck_grp, LCK_ATTR_NULL);
}

static void
kd_iop_notify(kd_callback_type type, void *arg)
{
	for (struct kd_iop *iop = kd_iops; iop != NULL; iop = iop->next) {
		iop->callback.func(iop->callback.context, type, arg);
	}
}

/* Update what user space sees in the comm page. */
static void
kd_commpage_update(void)
{
#if defined(__x86_64__)
	commpage_update_kdebug_state();
#endif
}

uint32_t
kdebug_commpage_state(void)
{
	uint32_t state = 0;

	if (kdebug_enable) {
		state |= KDEBUG_COMMPAGE_ENABLE_TRACE;
		if (kd_ctrl.flags & KDBG_TYPEFILTER_CHECK) {
			state |= KDEBUG_COMMPAGE_ENABLE_TYPEFILTER;
		}
	}
	return state;
}

bool
kdebug_using_continuous_time(void)
{
	return (kdebug_enable & KDEBUG_ENABLE_CONT_TIME) != 0;
}

#pragma mark - storage

/* Takes a unit for a processor; with kd_spin held. */
static bool
kd_take_unit(uint32_t cpu)
{
	uint32_t u = kd_ctrl.free_head;
	struct kd_cpu *c = &kd_cpus[cpu];

	if (u == KD_NO_UNIT) {
		if (kd_ctrl.flags & KDBG_NOWRAP) {
			kd_ctrl.nolog = 1;
			return false;
		}
		/* Steal the oldest unit any processor has. */
		uint64_t oldest = UINT64_MAX;
		uint32_t victim = KD_NO_UNIT;
		for (uint32_t i = 0; i < kd_ctrl.ncpus; i++) {
			uint32_t h = kd_cpus[i].head;
			if (h == KD_NO_UNIT || h == kd_cpus[i].tail) {
				continue;
			}
			struct kd_unit *unit = &kd_units[h];
			uint64_t t = unit->events[unit->read].timestamp;
			if (t < oldest) {
				oldest = t;
				victim = i;
			}
		}
		if (victim == KD_NO_UNIT) {
			return false;
		}
		u = kd_cpus[victim].head;
		kd_cpus[victim].head = kd_units[u].next;
		struct kd_unit *next = &kd_units[kd_cpus[victim].head];
		kd_ctrl.oldest_time = next->events[next->read].timestamp;
		kd_ctrl.flags |= KDBG_WRAPPED;
		kd_ctrl.lost_events = true;
	} else {
		kd_ctrl.free_head = kd_units[u].next;
		kd_ctrl.used++;
	}

	kd_units[u].next = KD_NO_UNIT;
	kd_units[u].written = 0;
	kd_units[u].read = 0;
	if (c->tail == KD_NO_UNIT) {
		c->head = c->tail = u;
	} else {
		kd_units[c->tail].next = u;
		c->tail = u;
	}

	return true;
}

bool
allocate_storage_unit(int cpu)
{
	bool ok;
	boolean_t s = ml_set_interrupts_enabled(FALSE);

	lck_spin_lock_grp(kd_spin, kd_lck_grp);
	ok = kd_units != NULL && (uint32_t)cpu < kd_ctrl.ncpus && kd_take_unit((uint32_t)cpu);
	lck_spin_unlock(kd_spin);
	ml_set_interrupts_enabled(s);
	return ok;
}

void
release_storage_unit(int cpu, uint32_t unit)
{
	boolean_t s = ml_set_interrupts_enabled(FALSE);

	lck_spin_lock_grp(kd_spin, kd_lck_grp);
	if (kd_units != NULL && (uint32_t)cpu < kd_ctrl.ncpus &&
	    kd_cpus[cpu].head == unit && unit != KD_NO_UNIT) {
		struct kd_cpu *c = &kd_cpus[cpu];
		c->head = kd_units[unit].next;
		if (c->head == KD_NO_UNIT) {
			c->tail = KD_NO_UNIT;
		}
		kd_units[unit].next = kd_ctrl.free_head;
		kd_ctrl.free_head = unit;
		kd_ctrl.used--;
	}
	lck_spin_unlock(kd_spin);
	ml_set_interrupts_enabled(s);
}

/* Stores an event for a processor (or IOP). */
static void
kd_store(uint32_t cpu, uint32_t debugid, uintptr_t a1, uintptr_t a2,
    uintptr_t a3, uintptr_t a4, uintptr_t a5, uint64_t timestamp)
{
	boolean_t s = ml_set_interrupts_enabled(FALSE);

	lck_spin_lock_grp(kd_spin, kd_lck_grp);
	if (kd_units == NULL || kd_ctrl.nolog || cpu >= kd_ctrl.ncpus) {
		goto out;
	}

	struct kd_cpu *c = &kd_cpus[cpu];
	if (c->tail == KD_NO_UNIT || kd_units[c->tail].written >= EVENTS_PER_UNIT) {
		if (!kd_take_unit(cpu)) {
			c->lost++;
			goto out;
		}
	}

	struct kd_unit *unit = &kd_units[c->tail];
	kd_buf *kd = &unit->events[unit->written++];
	kd->timestamp = timestamp;
	kd->arg1 = a1;
	kd->arg2 = a2;
	kd->arg3 = a3;
	kd->arg4 = a4;
	kd->arg5 = a5;
	kd->debugid = debugid;
	kd->cpuid = cpu;
	kd->unused = 0;
out:
	lck_spin_unlock(kd_spin);
	ml_set_interrupts_enabled(s);
}

#pragma mark - filtering

static bool
kd_typefilter_allows(uint32_t debugid)
{
	uint32_t csc = KDBG_EXTRACT_CSC(debugid);

	return kd_typefilter != NULL && (kd_typefilter[csc / 8] >> (csc % 8)) & 1;
}

/* Whether an event passes the class, range and value checks. */
static bool
kd_event_allowed(uint32_t debugid)
{
	uint32_t flags = kd_ctrl.flags;

	if (flags & KDBG_TYPEFILTER_CHECK) {
		return kd_typefilter_allows(debugid);
	}
	if (flags & KDBG_RANGECHECK) {
		return debugid >= kdlog_beg && debugid <= kdlog_end;
	}
	if (flags & KDBG_VALCHECK) {
		uint32_t id = debugid & KDBG_EVENTID_MASK;
		return id == kdlog_value[0] || id == kdlog_value[1] ||
		       id == kdlog_value[2] || id == kdlog_value[3];
	}
	return true;
}

/* Whether the current process is traced, under the pid checks. */
static bool
kd_proc_allowed(void)
{
	uint32_t flags = kd_ctrl.flags;
	proc_t p;

	if (!(flags & (KDBG_PIDCHECK | KDBG_PIDEXCLUDE))) {
		return true;
	}
	p = current_proc();
	if (p == NULL) {
		return (flags & KDBG_PIDCHECK) == 0;
	}
	if (flags & KDBG_PIDCHECK) {
		return p->p_kdebug != 0;
	}
	return p->p_kdebug == 0;
}

bool
kdebug_debugid_enabled(uint32_t debugid)
{
	if (!(kdebug_enable & KDEBUG_ENABLE_TRACE) || kd_ctrl.nolog) {
		return false;
	}
	return kd_event_allowed(debugid);
}

bool
kdebug_debugid_explicitly_enabled(uint32_t debugid)
{
	if (kd_ctrl.flags & KDBG_TYPEFILTER_CHECK) {
		return kd_typefilter_allows(debugid);
	}
	if (kd_ctrl.flags & KDBG_RANGECHECK) {
		return debugid >= kdlog_beg && debugid <= kdlog_end;
	}
	if (kd_ctrl.flags & KDBG_VALCHECK) {
		return kd_event_allowed(debugid);
	}
	return false;
}

#pragma mark - tracing

/*
 * The common path of every kernel event: the filters, kperf, then the
 * processor's chain. DBG_TRACE events bypass the process checks.
 */
static void
kd_trace(uint32_t debugid, uintptr_t a1, uintptr_t a2, uintptr_t a3,
    uintptr_t a4, uintptr_t a5, uint64_t flags)
{
	if (!(kdebug_enable & KDEBUG_ENABLE_TRACE) || kd_ctrl.nolog || kd_units == NULL) {
		return;
	}
	if ((flags & KDBG_FLAG_FILTERED) && !(kd_ctrl.flags & (KDBG_TYPEFILTER_CHECK |
	    KDBG_RANGECHECK | KDBG_VALCHECK))) {
		return;
	}
	if (!kd_event_allowed(debugid)) {
		return;
	}
	if (KDBG_EXTRACT_CLASS(debugid) != DBG_TRACE &&
	    !(flags & KDBG_FLAG_NOPROCFILT) && !kd_proc_allowed()) {
		return;
	}
	if (kperf_kdebug_active) {
		kperf_kdebug_handler(debugid, __builtin_frame_address(0));
	}
	kd_store((uint32_t)cpu_number(), debugid, a1, a2, a3, a4, a5, kd_time());
}

void
kernel_debug(uint32_t debugid, uintptr_t a1, uintptr_t a2, uintptr_t a3,
    uintptr_t a4, __unused uintptr_t a5)
{
	kd_trace(debugid, a1, a2, a3, a4, (uintptr_t)thread_tid(current_thread()), 0);
}

void
kernel_debug1(uint32_t debugid, uintptr_t a1, uintptr_t a2, uintptr_t a3,
    uintptr_t a4, uintptr_t a5)
{
	kd_trace(debugid, a1, a2, a3, a4, a5, 0);
}

void
kernel_debug_flags(uint32_t debugid, uintptr_t a1, uintptr_t a2, uintptr_t a3,
    uintptr_t a4, uint64_t flags)
{
	kd_trace(debugid, a1, a2, a3, a4, (uintptr_t)thread_tid(current_thread()), flags);
}

void
kernel_debug_filtered(uint32_t debugid, uintptr_t a1, uintptr_t a2,
    uintptr_t a3, uintptr_t a4)
{
	kernel_debug_flags(debugid, a1, a2, a3, a4, KDBG_FLAG_FILTERED);
}

/* An event from a coprocessor, with its own time and thread. */
void
kernel_debug_enter(uint32_t coreid, uint32_t debugid, uint64_t timestamp,
    uintptr_t a1, uintptr_t a2, uintptr_t a3, uintptr_t a4, uintptr_t threadid)
{
	if (!(kdebug_enable & KDEBUG_ENABLE_TRACE) || kd_ctrl.nolog ||
	    !kd_event_allowed(debugid)) {
		return;
	}
	kd_store(coreid, debugid, a1, a2, a3, a4, threadid, timestamp);
}

int
kernel_debug_register_callback(kd_callback_t callback)
{
	struct kd_iop *iop = kalloc(sizeof(*iop));

	if (iop == NULL) {
		return 0;
	}
	iop->callback = callback;
	iop->next = NULL;

	ktrace_lock();
	/* The IOP's core numbers follow the processors'. */
	iop->cpu_id = (uint32_t)max_ncpus + kd_iop_count;
	kd_iop_count++;
	iop->next = kd_iops;
	kd_iops = iop;
	ktrace_unlock();
	return (int)iop->cpu_id;
}

#pragma mark - early boot

void
kernel_debug_early(uint32_t debugid, uintptr_t a1, uintptr_t a2, uintptr_t a3,
    uintptr_t a4)
{
	if (kd_units != NULL && !kd_ctrl.nolog) {
		kd_trace(debugid, a1, a2, a3, a4, (uintptr_t)thread_tid(current_thread()), 0);
		return;
	}
	if (kd_early_done) {
		return;
	}
	if (kd_early_count >= EARLY_EVENTS) {
		kd_early_overflow = true;
		return;
	}
	kd_buf *kd = &kd_early[kd_early_count++];
	kd->timestamp = mach_absolute_time();
	kd->arg1 = a1;
	kd->arg2 = a2;
	kd->arg3 = a3;
	kd->arg4 = a4;
	kd->arg5 = 0;
	kd->debugid = debugid;
	kd->cpuid = 0;
}

/* Up to 16 bytes of a string as an early TRACE_INFO_STRING event. */
void
kernel_debug_string_early(const char *message)
{
	uintptr_t a[4] = { 0 };
	size_t len = strlen(message);

	if (len > sizeof(a)) {
		len = sizeof(a);
	}
	memcpy(a, message, len);
	kernel_debug_early(TRACE_INFO_STRING, a[0], a[1], a[2], a[3]);
}

/* Moves the early events into the buffers. */
static void
kd_copy_early(void)
{
	for (uint32_t i = 0; i < kd_early_count; i++) {
		kd_buf *kd = &kd_early[i];
		kd_store(0, kd->debugid, kd->arg1, kd->arg2, kd->arg3, kd->arg4, 0, kd->timestamp);
	}
	if (kd_early_overflow) {
		kd_store(0, TRACE_LOST_EVENTS, 0, 0, 0, 0, 0, mach_absolute_time());
	}
	kd_early_done = true;
}

void
kdebug_free_early_buf(void)
{
	kd_early_done = true;
}

#pragma mark - strings

/* Traces a string as TRACE_STRING_GLOBAL events, 16 then 32 bytes each. */
static void
kd_trace_string_events(uint32_t debugid, uint64_t str_id, const char *str,
    size_t len)
{
	uintptr_t args[4];
	uint32_t func;
	size_t done;

	memset(args, 0, sizeof(args));
	args[0] = debugid;
	args[1] = (uintptr_t)str_id;
	done = len > STR_FIRST_BYTES ? STR_FIRST_BYTES : len;
	memcpy(&args[2], str, done);
	func = DBG_FUNC_START | (done == len ? DBG_FUNC_END : 0);
	kernel_debug_flags(TRACE_STRING_GLOBAL | func, args[0], args[1], args[2],
	    args[3], KDBG_FLAG_NOPROCFILT);

	while (done < len) {
		size_t n = len - done > STR_NEXT_BYTES ? STR_NEXT_BYTES : len - done;
		memset(args, 0, sizeof(args));
		memcpy(args, str + done, n);
		done += n;
		kernel_debug_flags(TRACE_STRING_GLOBAL | (done == len ? DBG_FUNC_END : 0),
		    args[0], args[1], args[2], args[3], KDBG_FLAG_NOPROCFILT);
	}
}

static uint64_t
kd_new_str_id(void)
{
	uint64_t n = OSAddAtomic64(1, (volatile SInt64 *)&kd_str_counter) + 1;

	return ((uint64_t)(uint32_t)proc_selfpid() << 48) | (n & 0xffffffffffffULL);
}

/* Shared by kernel_debug_string and the system call: str may be NULL. */
static int
kd_string(uint32_t debugid, uint64_t *str_id, const char *str, size_t len)
{
	if ((debugid & KDBG_FUNC_MASK) != 0) {
		return EINVAL;
	}
	if (str == NULL && *str_id == 0) {
		return EINVAL;
	}
	if (str != NULL && len == 0) {
		return EINVAL;
	}
	if (!kdebug_debugid_enabled(debugid)) {
		*str_id = 0;
		return 0;
	}
	if (*str_id == 0) {
		*str_id = kd_new_str_id();
	} else if ((*str_id >> 48) == 0) {
		return EINVAL;
	}
	kd_trace_string_events(debugid, *str_id, str, str ? len : 0);
	return 0;
}

int
kernel_debug_string(uint32_t debugid, uint64_t *str_id, const char *str)
{
	if (str_id == NULL) {
		return EINVAL;
	}
	return kd_string(debugid, str_id, str, str ? strnlen(str, MAX_STRING) : 0);
}

/* A short string (a thread's name...) as a single run of events. */
void
kernel_debug_string_simple(uint32_t eventid, const char *str)
{
	if (!kdebug_enable) {
		return;
	}
	size_t len = strnlen(str, MAX_STRING);
	uintptr_t args[4];
	size_t done = 0;
	bool first = true;

	do {
		size_t n = len - done > sizeof(args) ? sizeof(args) : len - done;
		memset(args, 0, sizeof(args));
		memcpy(args, str + done, n);
		done += n;
		uint32_t func = (first ? DBG_FUNC_START : 0) | (done >= len ? DBG_FUNC_END : 0);
		kernel_debug_flags(eventid | func, args[0], args[1], args[2], args[3], 0);
		first = false;
	} while (done < len);
}

/* The process's name in four words, for TRACE_STRING_* events. */
void
kdbg_trace_string(struct proc *p, long *a1, long *a2, long *a3, long *a4)
{
	long args[4] = { 0 };

	if (p == NULL) {
		*a1 = *a2 = *a3 = *a4 = 0;
		return;
	}
	strlcpy((char *)args, proc_best_name(p), sizeof(args));
	*a1 = args[0];
	*a2 = args[1];
	*a3 = args[2];
	*a4 = args[3];
}

void
kdbg_trace_data(struct proc *p, long *arg_pid, long *arg_uniqueid)
{
	if (p == NULL) {
		*arg_pid = 0;
		*arg_uniqueid = 0;
		return;
	}
	*arg_pid = p->p_pid;
	*arg_uniqueid = (long)p->p_uniqueid;
}

#pragma mark - system calls

/* Whether user space may trace this debugid at all. */
static int
kd_user_debugid_check(uint32_t debugid)
{
	if (KDBG_EXTRACT_CLASS(debugid) == DBG_TRACE) {
		return EPERM;
	}
	return 0;
}

int
kdebug_trace(struct proc *p, struct kdebug_trace_args *uap, int32_t *retval)
{
	struct kdebug_trace64_args a = {
		.code = uap->code,
		.arg1 = uap->arg1,
		.arg2 = uap->arg2,
		.arg3 = uap->arg3,
		.arg4 = uap->arg4,
	};
	return kdebug_trace64(p, &a, retval);
}

int
kdebug_trace64(__unused struct proc *p, struct kdebug_trace64_args *uap,
    __unused int32_t *retval)
{
	int error;

	if ((error = kd_user_debugid_check(uap->code)) != 0) {
		return error;
	}
	if (kdebug_enable == 0) {
		return 0;
	}
	kernel_debug(uap->code, (uintptr_t)uap->arg1, (uintptr_t)uap->arg2,
	    (uintptr_t)uap->arg3, (uintptr_t)uap->arg4, 0);
	return 0;
}

int
kdebug_trace_string(__unused struct proc *p, struct kdebug_trace_string_args *uap,
    uint64_t *retval)
{
	char str[MAX_STRING];
	size_t len = 0;
	uint64_t id = uap->str_id;
	int error;

	if ((error = kd_user_debugid_check(uap->debugid)) != 0) {
		return error;
	}
	if (uap->str != USER_ADDR_NULL) {
		error = copyinstr(uap->str, str, sizeof(str), &len);
		if (error == ENAMETOOLONG) {
			str[sizeof(str) - 1] = '\0';
			len = sizeof(str);
		} else if (error != 0) {
			return error;
		}
		len = len > 0 ? len - 1 : 0;    /* without the NUL */
	} else if (id == 0) {
		return EINVAL;
	}
	error = kd_string(uap->debugid, &id, uap->str != USER_ADDR_NULL ? str : NULL, len);
	if (error == 0) {
		*retval = id;
	}
	return error;
}

int
kdebug_typefilter(__unused struct proc *p, struct kdebug_typefilter_args *uap,
    __unused int *retval)
{
	mach_vm_offset_t addr = 0;
	kern_return_t kr;
	int error;

	/* Only once a typefilter has been set; it stays allocated after. */
	ktrace_lock();
	error = kd_typefilter == NULL ? EINVAL : 0;
	ktrace_unlock();
	if (error != 0) {
		return error;
	}
	kr = mach_vm_map_kernel(current_map(), &addr, KDBG_TYPEFILTER_BITMAP_SIZE, 0,
	    VM_FLAGS_ANYWHERE, VM_MAP_KERNEL_FLAGS_NONE, VM_KERN_MEMORY_NONE,
	    kd_typefilter_port, 0, FALSE, VM_PROT_READ, VM_PROT_READ, VM_INHERIT_SHARE);
	if (kr != KERN_SUCCESS) {
		return mach_to_bsd_errno(kr);
	}
	return copyout(&addr, uap->addr, sizeof(addr));
}

#pragma mark - buffers

/* Frees the buffers; with the ktrace lock held. */
static void
kd_free_buffers(void)
{
	boolean_t s = ml_set_interrupts_enabled(FALSE);
	struct kd_unit *units;
	struct kd_cpu *cpus;
	vm_size_t usize, csize;

	lck_spin_lock_grp(kd_spin, kd_lck_grp);
	units = kd_units;
	cpus = kd_cpus;
	usize = kd_units_size;
	csize = kd_cpus_size;
	kd_units = NULL;
	kd_cpus = NULL;
	kd_units_size = kd_cpus_size = 0;
	kd_ctrl.units = 0;
	kd_ctrl.ncpus = 0;
	kd_ctrl.free_head = KD_NO_UNIT;
	kd_ctrl.nolog = 1;
	kd_ctrl.flags &= ~(KDBG_BUFINIT | KDBG_WRAPPED);
	lck_spin_unlock(kd_spin);
	ml_set_interrupts_enabled(s);

	if (units != NULL) {
		kmem_free(kernel_map, (vm_offset_t)units, usize);
	}
	if (cpus != NULL) {
		kfree(cpus, csize);
	}
	if (kd_copybuf != NULL) {
		kmem_free(kernel_map, (vm_offset_t)kd_copybuf, KD_COPYBUF_EVENTS * sizeof(kd_buf));
		kd_copybuf = NULL;
	}
	nkdbufs = 0;
}

/* Allocates the buffers for nkdbufs events (at least MIN_UNITS_PER_CPU each). */
static int
kd_alloc_buffers(uint32_t min_units)
{
	uint32_t ncpus = kd_chain_count();
	uint32_t units = (uint32_t)nkdbufs / EVENTS_PER_UNIT;
	vm_offset_t addr;

	if (units < min_units) {
		units = min_units;
	}
	if (units < kd_cpu_count() * MIN_UNITS_PER_CPU) {
		units = kd_cpu_count() * MIN_UNITS_PER_CPU;
	}

	kd_units_size = round_page((vm_size_t)units * sizeof(struct kd_unit));
	if (kmem_alloc(kernel_map, &addr, kd_units_size, VM_KERN_MEMORY_DIAG) != KERN_SUCCESS) {
		kd_units_size = 0;
		return ENOSPC;
	}
	kd_units = (struct kd_unit *)addr;
	kd_cpus_size = sizeof(struct kd_cpu) * ncpus;
	kd_cpus = kalloc(kd_cpus_size);
	if (kmem_alloc(kernel_map, &addr, KD_COPYBUF_EVENTS * sizeof(kd_buf), VM_KERN_MEMORY_DIAG) != KERN_SUCCESS ||
	    kd_cpus == NULL) {
		kd_free_buffers();
		return ENOSPC;
	}
	kd_copybuf = (kd_buf *)addr;

	for (uint32_t i = 0; i < units; i++) {
		kd_units[i].next = i + 1 < units ? i + 1 : KD_NO_UNIT;
	}
	for (uint32_t i = 0; i < ncpus; i++) {
		kd_cpus[i].head = kd_cpus[i].tail = KD_NO_UNIT;
		kd_cpus[i].lost = 0;
	}
	kd_ctrl.free_head = 0;
	kd_ctrl.used = 0;
	kd_ctrl.units = units;
	kd_ctrl.ncpus = ncpus;
	kd_ctrl.oldest_time = 0;
	kd_ctrl.lost_events = false;
	kd_ctrl.flags |= KDBG_BUFINIT;
	nkdbufs = (int)(units * EVENTS_PER_UNIT);
	return 0;
}

/* Reads up to max events in time order into kd_copybuf. */
static uint32_t
kd_read_events(uint32_t max)
{
	uint32_t n = 0;
	boolean_t s = ml_set_interrupts_enabled(FALSE);

	lck_spin_lock_grp(kd_spin, kd_lck_grp);
	if (kd_ctrl.lost_events && n < max) {
		kd_buf *kd = &kd_copybuf[n++];
		memset(kd, 0, sizeof(*kd));
		kd->timestamp = kd_ctrl.oldest_time;
		kd->debugid = TRACE_LOST_EVENTS;
		kd_ctrl.lost_events = false;
		kd_ctrl.flags &= ~KDBG_WRAPPED;
	}
	while (n < max) {
		uint32_t best = KD_NO_UNIT;
		uint64_t best_t = UINT64_MAX;

		for (uint32_t i = 0; i < kd_ctrl.ncpus; i++) {
			uint32_t u = kd_cpus[i].head;
			while (u != KD_NO_UNIT && kd_units[u].read >= kd_units[u].written) {
				if (u == kd_cpus[i].tail || kd_units[u].written < EVENTS_PER_UNIT) {
					u = KD_NO_UNIT;
					break;
				}
				/* A fully read unit goes back to the free list. */
				kd_cpus[i].head = kd_units[u].next;
				kd_units[u].next = kd_ctrl.free_head;
				kd_ctrl.free_head = u;
				kd_ctrl.used--;
				u = kd_cpus[i].head;
			}
			if (u == KD_NO_UNIT) {
				continue;
			}
			uint64_t t = kd_units[u].events[kd_units[u].read].timestamp;
			if (t < best_t) {
				best_t = t;
				best = i;
			}
		}
		if (best == KD_NO_UNIT) {
			break;
		}
		struct kd_unit *unit = &kd_units[kd_cpus[best].head];
		kd_copybuf[n++] = unit->events[unit->read++];
	}
	lck_spin_unlock(kd_spin);
	ml_set_interrupts_enabled(s);
	return n;
}

/* Copies up to *count events out, to user memory or a file. */
static int
kd_copy_out(user_addr_t buf, vnode_t vp, vfs_context_t ctx, off_t *offset,
    size_t *count)
{
	size_t want = *count, done = 0;
	int error = 0;

	while (done < want) {
		uint32_t chunk = (uint32_t)MIN(want - done, KD_COPYBUF_EVENTS);
		uint32_t n = kd_read_events(chunk);
		if (n == 0) {
			break;
		}
		if (vp != NULL) {
			error = vn_rdwr(UIO_WRITE, vp, (caddr_t)kd_copybuf, (int)(n * sizeof(kd_buf)),
			    *offset, UIO_SYSSPACE, IO_NODELOCKED | IO_UNIT,
			    vfs_context_ucred(ctx), NULL, vfs_context_proc(ctx));
			*offset += n * sizeof(kd_buf);
		} else {
			error = copyout(kd_copybuf, buf + done * sizeof(kd_buf), n * sizeof(kd_buf));
		}
		if (error != 0) {
			break;
		}
		done += n;
		if (n < chunk) {
			break;
		}
	}
	*count = done;
	return error;
}

#pragma mark - typefilter

/* Allocates the typefilter and its memory entry; with the ktrace lock held. */
static int
kd_typefilter_alloc(void)
{
	vm_offset_t addr;
	memory_object_size_t size = KDBG_TYPEFILTER_BITMAP_SIZE;

	if (kd_typefilter != NULL) {
		return 0;
	}
	if (kmem_alloc(kernel_map, &addr, KDBG_TYPEFILTER_BITMAP_SIZE, VM_KERN_MEMORY_DIAG) != KERN_SUCCESS) {
		return ENOMEM;
	}
	memset((void *)addr, 0, KDBG_TYPEFILTER_BITMAP_SIZE);
	if (mach_make_memory_entry_64(kernel_map, &size, addr, VM_PROT_READ, &kd_typefilter_port,
	    IPC_PORT_NULL) != KERN_SUCCESS) {
		kmem_free(kernel_map, addr, KDBG_TYPEFILTER_BITMAP_SIZE);
		return ENOMEM;
	}
	kd_typefilter = (uint8_t *)addr;
	return 0;
}

/* Every class 7 (DBG_TRACE) subclass is always traced. */
static void
kd_typefilter_force(void)
{
	memset(kd_typefilter + (DBG_TRACE << 8) / 8, 0xff, 256 / 8);
}

static void
kd_typefilter_set(const uint8_t *bits)
{
	memcpy(kd_typefilter, bits, KDBG_TYPEFILTER_BITMAP_SIZE);
	kd_typefilter_force();
	kd_ctrl.flags &= ~(KDBG_RANGECHECK | KDBG_VALCHECK | KDBG_CKTYPES);
	kd_ctrl.flags |= KDBG_TYPEFILTER_CHECK;
	kd_commpage_update();
	kd_iop_notify(KD_CALLBACK_TYPEFILTER_CHANGED, kd_typefilter);
}

static void
kd_typefilter_clear(void)
{
	if (kd_typefilter != NULL) {
		memset(kd_typefilter, 0, KDBG_TYPEFILTER_BITMAP_SIZE);
	}
	kd_ctrl.flags &= ~KDBG_TYPEFILTER_CHECK;
}

/*
 * A filter description from boot-args: classes ("C1") and class-subclass
 * pairs ("S0x0101"), separated by commas.
 */
static void
kd_typefilter_parse(const char *desc, uint8_t *bits)
{
	while (desc != NULL && *desc != '\0') {
		char kind = *desc++;
		char *end;
		unsigned long v = strtoul(desc, &end, 0);

		if (end == desc) {
			break;
		}
		if (kind == 'C' && v <= KDBG_CLASS_MAX) {
			memset(bits + (v << 8) / 8, 0xff, 256 / 8);
		} else if (kind == 'S' && v <= KDBG_CSC_MAX) {
			bits[v / 8] |= (uint8_t)(1 << (v % 8));
		}
		desc = end;
		if (*desc == ',') {
			desc++;
		}
	}
}

#pragma mark - thread maps

struct kd_map_ctx {
	kd_threadmap    *map;
	unsigned int    count;
	unsigned int    max;
	int             pid;
	const char      *name;
};

static void
kd_map_thread(thread_t thread, void *arg)
{
	struct kd_map_ctx *ctx = arg;

	if (ctx->count >= ctx->max) {
		return;
	}
	kd_threadmap *e = &ctx->map[ctx->count++];
	e->thread = (uintptr_t)thread_tid(thread);
	e->valid = ctx->pid;
	strlcpy(e->command, ctx->name, sizeof(e->command));
}

/* Fills map with up to max entries for every thread; returns how many. */
static unsigned int
kd_fill_map(kd_threadmap *map, unsigned int max)
{
	struct kd_map_ctx ctx = { .map = map, .max = max };
	proc_t p;

	proc_list_lock();
	ALLPROC_FOREACH(p) {
		task_t task = p->task;
		if (task == TASK_NULL || (p->p_lflag & P_LEXIT)) {
			continue;
		}
		ctx.pid = p->p_pid == 0 ? 1 : p->p_pid;
		ctx.name = p->p_comm;
		task_act_iterate_wth_args(task, kd_map_thread, &ctx);
	}
	proc_list_unlock();
	return ctx.count;
}

/* The session's map: (threads + 256) entries, rounded up to a page. */
static void
kd_make_map(void)
{
	vm_offset_t addr;
	unsigned int slots;

	if (kd_map != NULL) {
		return;
	}
	slots = (unsigned int)(round_page(((vm_size_t)threads_count + 256) *
	    sizeof(kd_threadmap)) / sizeof(kd_threadmap));
	kd_map_size = slots * sizeof(kd_threadmap);
	if (kmem_alloc(kernel_map, &addr, kd_map_size, VM_KERN_MEMORY_DIAG) != KERN_SUCCESS) {
		kd_map_size = 0;
		return;
	}
	memset((void *)addr, 0, kd_map_size);
	kd_map = (kd_threadmap *)addr;
	kd_map_count = slots;
	kd_fill_map(kd_map, slots);
	kd_ctrl.flags |= KDBG_MAPINIT;
}

static void
kd_free_map(void)
{
	if (kd_map != NULL) {
		kmem_free(kernel_map, (vm_offset_t)kd_map, kd_map_size);
	}
	kd_map = NULL;
	kd_map_size = 0;
	kd_map_count = 0;
	kd_ctrl.flags &= ~KDBG_MAPINIT;
}

/* The processor map: the processors, then the IOPs. */
static size_t
kd_cpumap_size(void)
{
	return sizeof(kd_cpumap_header) + kd_cpu_count() * sizeof(kd_cpumap);
}

static void
kd_fill_cpumap(void *buf, bool header)
{
	uint32_t n = kd_real_cpus();
	kd_cpumap *map = buf;

	if (header) {
		kd_cpumap_header *h = buf;
		h->version_no = RAW_VERSION1;
		h->cpu_count = kd_cpu_count();
		map = (kd_cpumap *)(h + 1);
	}
	for (uint32_t i = 0; i < n; i++) {
		map[i].cpu_id = i;
		map[i].flags = 0;
		memset(map[i].name, 0, sizeof(map[i].name));
		strlcpy(map[i].name, "AP", sizeof(map[i].name));
	}
	for (struct kd_iop *iop = kd_iops; iop != NULL; iop = iop->next) {
		kd_cpumap *m = &map[n + (iop->cpu_id - (uint32_t)max_ncpus)];
		m->cpu_id = iop->cpu_id;
		m->flags = KDBG_CPUMAP_IS_IOP;
		memset(m->name, 0, sizeof(m->name));
		strlcpy(m->name, iop->callback.iop_name, sizeof(m->name));
	}
}

int
kdbg_cpumap_init_internal(void *buf, uint32_t *size)
{
	if (*size < kd_cpumap_size()) {
		return EINVAL;
	}
	kd_fill_cpumap(buf, true);
	*size = (uint32_t)kd_cpumap_size();
	return 0;
}

#pragma mark - files

/* v3 chunks: a tag, a sub-tag and the payload's length. */
#define V3_HEADER_TAG           0x00001000
#define V3_CPU_MAP_TAG          0x00001c00
#define V3_THREAD_MAP_TAG       0x00001d00
#define V3_EVENTS_TAG           0x00001e00
#define V3_SUB_TAG              1

struct kd_chunk_header {
	uint32_t        tag;
	uint32_t        sub_tag;
	uint64_t        length;
};

struct kd_v3_header {
	uint32_t        timebase_numer;
	uint32_t        timebase_denom;
	uint64_t        timestamp;
	uint64_t        walltime_secs;
	uint32_t        walltime_usecs;
	int32_t         timezone_minuteswest;
	int32_t         timezone_dst;
	uint32_t        flags;
};

off_t RAW_file_offset;

static int
kd_write(vnode_t vp, vfs_context_t ctx, const void *buf, size_t len)
{
	int error = vn_rdwr(UIO_WRITE, vp, (caddr_t)(uintptr_t)buf, (int)len, RAW_file_offset,
	    UIO_SYSSPACE, IO_NODELOCKED | IO_UNIT, vfs_context_ucred(ctx), NULL,
	    vfs_context_proc(ctx));
	if (error == 0) {
		RAW_file_offset += len;
	}
	return error;
}

int
kdbg_write_v3_chunk_header(user_addr_t buf, uint32_t tag, uint32_t sub_tag,
    uint64_t length, vnode_t vp, vfs_context_t ctx)
{
	struct kd_chunk_header h = { .tag = tag, .sub_tag = sub_tag, .length = length };

	if (vp != NULL) {
		return kd_write(vp, ctx, &h, sizeof(h));
	}
	return copyout(&h, buf, sizeof(h));
}

static int
kd_write_v3_header(vnode_t vp, vfs_context_t ctx)
{
	uint32_t ncpus = kd_cpu_count();
	size_t cpusize = ncpus * sizeof(kd_cpumap);
	struct kd_v3_header h = {
		.timebase_numer = 1, .timebase_denom = 1,
		.flags = KDBG_LP64 >> 8,
	};
	void *cpus;
	int error;

	cpus = kalloc(cpusize);
	if (cpus == NULL) {
		return ENOMEM;
	}
	kd_fill_cpumap(cpus, false);
	error = kdbg_write_v3_chunk_header(0, V3_HEADER_TAG, V3_SUB_TAG,
	    sizeof(h) + sizeof(struct kd_chunk_header) + cpusize, vp, ctx);
	if (error == 0) {
		error = kd_write(vp, ctx, &h, sizeof(h));
	}
	if (error == 0) {
		error = kdbg_write_v3_chunk_header(0, V3_CPU_MAP_TAG, V3_SUB_TAG, cpusize, vp, ctx);
	}
	if (error == 0) {
		error = kd_write(vp, ctx, cpus, cpusize);
	}
	kfree(cpus, cpusize);
	return error;
}

/* The thread map chunk: the valid entries only. */
static int
kd_write_v3_map(vnode_t vp, vfs_context_t ctx)
{
	unsigned int valid = 0;

	for (unsigned int i = 0; i < kd_map_count; i++) {
		if (kd_map[i].valid != 0) {
			valid++;
		}
	}
	int error = kdbg_write_v3_chunk_header(0, V3_THREAD_MAP_TAG, V3_SUB_TAG,
	    valid * sizeof(kd_threadmap), vp, ctx);
	for (unsigned int i = 0; error == 0 && i < kd_map_count; i++) {
		if (kd_map[i].valid != 0) {
			error = kd_write(vp, ctx, &kd_map[i], sizeof(kd_threadmap));
		}
	}
	return error;
}

int
kdbg_write_v3_event_chunk_header(user_addr_t buf, uint32_t tag, uint64_t length,
    vnode_t vp, vfs_context_t ctx)
{
	uint64_t zero = 0;
	int error = kdbg_write_v3_chunk_header(buf, tag, V3_SUB_TAG,
	    length + sizeof(zero), vp, ctx);

	if (error == 0 && vp != NULL) {
		error = kd_write(vp, ctx, &zero, sizeof(zero));
	}
	return error;
}

/* The RAW (v1) map: header, map entries, processor map, then zeros to a page. */
static int
kd_write_v1_map(vnode_t vp, vfs_context_t ctx)
{
	RAW_header h = { .version_no = RAW_VERSION1, .thread_count = (int)kd_map_count };
	clock_sec_t secs;
	clock_usec_t usecs;
	size_t cpusize = kd_cpumap_size(), total, pad;
	void *cpus;
	int error;

	clock_get_calendar_microtime(&secs, &usecs);
	h.TOD_secs = secs;
	h.TOD_usecs = usecs;
	error = kd_write(vp, ctx, &h, sizeof(h));
	if (error == 0) {
		error = kd_write(vp, ctx, kd_map, kd_map_count * sizeof(kd_threadmap));
	}
	cpus = kalloc(cpusize);
	if (cpus == NULL) {
		return ENOMEM;
	}
	kd_fill_cpumap(cpus, true);
	if (error == 0) {
		error = kd_write(vp, ctx, cpus, cpusize);
	}
	kfree(cpus, cpusize);

	total = sizeof(h) + kd_map_count * sizeof(kd_threadmap) + cpusize;
	pad = round_page(total) - total;
	if (error == 0 && pad > 0) {
		void *zeros = kalloc(pad);
		if (zeros == NULL) {
			return ENOMEM;
		}
		memset(zeros, 0, pad);
		error = kd_write(vp, ctx, zeros, pad);
		kfree(zeros, pad);
	}
	return error;
}

/* Opens the file behind a descriptor for writing. */
static int
kd_file_begin(int fd, vnode_t *vpp, struct fileproc **fpp, vfs_context_t ctx)
{
	proc_t p = current_proc();
	int error;

	proc_fdlock(p);
	error = fp_lookup(p, fd, fpp, 1);
	if (error != 0) {
		proc_fdunlock(p);
		return error;
	}
	if (FILEGLOB_DTYPE((*fpp)->f_fglob) != DTYPE_VNODE) {
		fp_drop(p, fd, *fpp, 1);
		proc_fdunlock(p);
		return EBADF;
	}
	*vpp = (vnode_t)(*fpp)->f_fglob->fg_data;
	if ((error = vnode_getwithref(*vpp)) != 0) {
		fp_drop(p, fd, *fpp, 1);
		proc_fdunlock(p);
		return error;
	}
	RAW_file_offset = (*fpp)->f_fglob->fg_offset;
	proc_fdunlock(p);
	(void)ctx;
	return 0;
}

static void
kd_file_end(int fd, vnode_t vp, struct fileproc *fp)
{
	proc_t p = current_proc();

	fp->f_fglob->fg_offset = RAW_file_offset;
	vnode_put(vp);
	proc_fdlock(p);
	fp_drop(p, fd, fp, 1);
	proc_fdunlock(p);
}

/* Writes the session to a file at panic or shutdown, in the v3 format. */
void
kdbg_dump_trace_to_file(const char *path)
{
	vfs_context_t ctx = vfs_context_kernel();
	vnode_t vp;
	size_t count;

	ktrace_lock();
	if (!(kdebug_enable & KDEBUG_ENABLE_TRACE) || kd_units == NULL) {
		ktrace_unlock();
		return;
	}
	kd_ctrl.nolog = 1;
	kdebug_enable = 0;
	kd_commpage_update();
	if (vnode_open(path, O_CREAT | FWRITE | O_NOFOLLOW, 0600, 0, &vp, ctx) == 0) {
		RAW_file_offset = 0;
		kd_make_map();
		if (kd_write_v3_header(vp, ctx) == 0 && kd_map != NULL &&
		    kd_write_v3_map(vp, ctx) == 0) {
			count = (size_t)kd_ctrl.units * EVENTS_PER_UNIT;
			if (kdbg_write_v3_event_chunk_header(0, V3_EVENTS_TAG, 0, vp, ctx) == 0) {
				off_t start = RAW_file_offset;
				RAW_file_offset += 0;
				kd_copy_out(0, vp, ctx, &RAW_file_offset, &count);
				(void)start;
			}
		}
		VNOP_FSYNC(vp, MNT_WAIT, ctx);
		vnode_close(vp, FWRITE, ctx);
	}
	ktrace_unlock();
	sync(PROC_NULL, NULL, NULL);
}

#pragma mark - control

static void
kd_disable(void)
{
	kd_ctrl.nolog = 1;
	kdebug_enable &= KDEBUG_ENABLE_SERIAL;
	kd_commpage_update();
	kd_iop_notify(KD_CALLBACK_KDEBUG_DISABLED, NULL);
}

static int
kd_enable(unsigned int value)
{
	if (!(kd_ctrl.flags & KDBG_BUFINIT)) {
		return EINVAL;
	}
	kd_make_map();
	if (!kd_early_done) {
		kd_copy_early();
	}
	kdebug_enable = KDEBUG_ENABLE_TRACE | (value & KDEBUG_ENABLE_SERIAL) |
	    (kd_ctrl.continuous ? KDEBUG_ENABLE_CONT_TIME : 0);
	kd_ctrl.nolog = 0;
	if (kd_ctrl.oldest_time == 0) {
		kd_ctrl.oldest_time = kd_time();
	}
	kd_commpage_update();
	kd_iop_notify(KD_CALLBACK_KDEBUG_ENABLED, NULL);
	return 0;
}

/* Everything back to the state before SETUP; with the ktrace lock held. */
static void
kd_remove(void)
{
	kd_disable();
	kd_free_buffers();
	kd_free_map();
	kd_typefilter_clear();
	kd_ctrl.flags &= KDBG_INIT | KDBG_FREERUN | KDBG_LOCKINIT | KDBG_LP64;
	kd_ctrl.oldest_time = 0;
	kdlog_beg = kdlog_end = 0;
	memset(kdlog_value, 0, sizeof(kdlog_value));
	kd_commpage_update();
}

void
kdebug_reset(void)
{
	ktrace_assert_lock_held();
	kd_remove();
}

void
kernel_debug_disable(void)
{
	if (kdebug_enable) {
		kd_disable();
	}
}

static int
kd_set_reg(kd_regtype *kr)
{
	switch (kr->type & (KDBG_CKTYPES | KDBG_VALCHECK)) {
	case KDBG_CLASSTYPE:
		kdlog_beg = kr->value1 << KDBG_CLASS_OFFSET;
		kdlog_end = kr->value2 << KDBG_CLASS_OFFSET;
		break;
	case KDBG_SUBCLSTYPE:
		kdlog_beg = (kr->value1 << KDBG_CLASS_OFFSET) | (kr->value2 << KDBG_SUBCLASS_OFFSET);
		kdlog_end = kdlog_beg + (1U << KDBG_SUBCLASS_OFFSET);
		break;
	case KDBG_RANGETYPE:
		kdlog_beg = kr->value1;
		kdlog_end = kr->value2;
		break;
	case KDBG_VALCHECK:
		kdlog_value[0] = kr->value1;
		kdlog_value[1] = kr->value2;
		kdlog_value[2] = kr->value3;
		kdlog_value[3] = kr->value4;
		kd_ctrl.flags &= ~(KDBG_RANGECHECK | KDBG_CKTYPES | KDBG_TYPEFILTER_CHECK);
		kd_ctrl.flags |= KDBG_VALCHECK;
		return 0;
	case KDBG_TYPENONE:
		kd_ctrl.flags &= ~(KDBG_RANGECHECK | KDBG_VALCHECK | KDBG_CKTYPES | KDBG_TYPEFILTER_CHECK);
		kdlog_beg = kdlog_end = 0;
		return 0;
	default:
		return EINVAL;
	}
	kd_ctrl.flags &= ~(KDBG_VALCHECK | KDBG_CKTYPES | KDBG_TYPEFILTER_CHECK);
	kd_ctrl.flags |= KDBG_RANGECHECK | (kr->type & KDBG_CKTYPES);
	return 0;
}

static int
kd_set_pid(kd_regtype *kr, bool exclude)
{
	proc_t p = proc_find((int)kr->value1);

	if (p == PROC_NULL) {
		return ESRCH;
	}
	if (exclude) {
		kd_ctrl.flags &= ~KDBG_PIDCHECK;
		kd_ctrl.flags |= KDBG_PIDEXCLUDE;
	} else {
		kd_ctrl.flags &= ~KDBG_PIDEXCLUDE;
		kd_ctrl.flags |= KDBG_PIDCHECK;
	}
	p->p_kdebug = kr->value2 ? 1 : 0;
	proc_rele(p);
	return 0;
}

/*
 * Whether the buffers have reached their threshold (half the units in
 * use), checking every millisecond for up to ms milliseconds (0: once).
 */
static int
kd_wait(size_t *sizep)
{
	uint64_t ms = *sizep;
	int reached = 0;

	for (uint64_t waited = 0;; waited++) {
		reached = kd_units != NULL && kd_ctrl.used >= kd_ctrl.units / 2;
		if (reached || waited >= ms) {
			break;
		}
		IOSleep(1);
	}
	*sizep = reached ? 1 : 0;
	return 0;
}

int
kdbg_control(int *name, u_int namelen, user_addr_t where, size_t *sizep)
{
	unsigned int value = namelen > 1 ? (unsigned int)name[1] : 0;
	int op = name[0];
	size_t size = *sizep;
	int error = 0;

	kd_lock_init();
	ktrace_lock();

	if (op == KERN_KDGETBUF) {
		kbufinfo_t info;

		if ((error = ktrace_read_check()) != 0) {
			goto out;
		}
		if (size < sizeof(info) || where == USER_ADDR_NULL) {
			error = EINVAL;
			goto out;
		}
		info.nkdbufs = nkdbufs;
		info.nolog = kd_ctrl.nolog;
		info.flags = kd_ctrl.flags;
		info.nkdthreads = (int)kd_map_count;
		info.bufid = ktrace_get_owning_pid();
		if (info.bufid == 0) {
			info.bufid = -1;
		}
		error = copyout(&info, where, sizeof(info));
		*sizep = sizeof(info);
		goto out;
	}

	if ((error = ktrace_configure(KTRACE_KDEBUG)) != 0) {
		goto out;
	}

	switch (op) {
	case KERN_KDEFLAGS:
		kd_ctrl.flags |= value & KDBG_USERFLAGS;
		break;
	case KERN_KDDFLAGS:
		kd_ctrl.flags &= ~(value & KDBG_USERFLAGS);
		break;
	case KERN_KDENABLE:
		if (value == 0) {
			if (kdebug_enable) {
				kd_disable();
			}
		} else if (value == KDEBUG_ENABLE_TRACE || value == KDEBUG_ENABLE_PPT) {
			error = kd_enable(KDEBUG_ENABLE_TRACE);
		} else {
			error = EINVAL;
		}
		break;
	case KERN_KDSETBUF:
		nkdbufs = (int)value;
		break;
	case KERN_KDSETUP:
		{
			int n = nkdbufs;
			kd_disable();
			kd_free_buffers();
			kd_free_map();
			kd_typefilter_clear();
			nkdbufs = n;
			error = kd_alloc_buffers(0);
		}
		kd_commpage_update();
		break;
	case KERN_KDREMOVE:
		/* Gives up ktrace's ownership too; ktrace calls kdebug_reset. */
		ktrace_reset(KTRACE_KDEBUG);
		kd_remove();
		break;
	case KERN_KDSETREG: {
		kd_regtype kr;
		if (size < sizeof(kr) || where == USER_ADDR_NULL) {
			error = EINVAL;
			break;
		}
		if ((error = copyin(where, &kr, sizeof(kr))) == 0) {
			error = kd_set_reg(&kr);
		}
		break;
	}
	case KERN_KDGETREG:
		error = EINVAL;
		break;
	case KERN_KDREADTR:
		if (!(kd_ctrl.flags & KDBG_BUFINIT) || where == USER_ADDR_NULL) {
			error = EINVAL;
			break;
		}
		{
			/* The size is in bytes; what comes back is a count of events. */
			size_t count = *sizep / sizeof(kd_buf);
			error = kd_copy_out(where, NULL, NULL, NULL, &count);
			*sizep = count;
		}
		break;
	case KERN_KDPIDTR:
	case KERN_KDPIDEX: {
		kd_regtype kr;
		if (size < sizeof(kr) || where == USER_ADDR_NULL) {
			error = EINVAL;
			break;
		}
		if ((error = copyin(where, &kr, sizeof(kr))) == 0) {
			error = kd_set_pid(&kr, op == KERN_KDPIDEX);
		}
		break;
	}
	case KERN_KDTHRMAP:
		if (kd_map == NULL) {
			error = ENODATA;
			break;
		}
		if (where == USER_ADDR_NULL || size < kd_map_count * sizeof(kd_threadmap)) {
			error = EINVAL;
			break;
		}
		error = copyout(kd_map, where, kd_map_count * sizeof(kd_threadmap));
		*sizep = kd_map_count * sizeof(kd_threadmap);
		kd_free_map();
		break;
	case KERN_KDREADCURTHRMAP: {
		unsigned int max = (unsigned int)(threads_count + 256);
		vm_size_t msize = max * sizeof(kd_threadmap);
		kd_threadmap *map;
		unsigned int n;
		if (where == USER_ADDR_NULL) {
			error = EFAULT;
			break;
		}
		map = kalloc(msize);
		if (map == NULL) {
			error = ENOMEM;
			break;
		}
		n = kd_fill_map(map, max);
		if (size < n * sizeof(kd_threadmap)) {
			error = EINVAL;
		} else {
			error = copyout(map, where, n * sizeof(kd_threadmap));
			*sizep = n * sizeof(kd_threadmap);
		}
		kfree(map, msize);
		break;
	}
	case KERN_KDSET_TYPEFILTER: {
		uint8_t *bits;
		if (size != KDBG_TYPEFILTER_BITMAP_SIZE || where == USER_ADDR_NULL) {
			error = EINVAL;
			break;
		}
		if ((error = kd_typefilter_alloc()) != 0) {
			break;
		}
		bits = kalloc(KDBG_TYPEFILTER_BITMAP_SIZE);
		if (bits == NULL) {
			error = ENOMEM;
			break;
		}
		if ((error = copyin(where, bits, KDBG_TYPEFILTER_BITMAP_SIZE)) == 0) {
			kd_typefilter_set(bits);
		}
		kfree(bits, KDBG_TYPEFILTER_BITMAP_SIZE);
		break;
	}
	case KERN_KDBUFWAIT:
		ktrace_unlock();
		error = kd_wait(sizep);
		ktrace_lock();
		break;
	case KERN_KDCPUMAP: {
		size_t csize = kd_cpumap_size();
		void *buf;
		if (where == USER_ADDR_NULL) {
			*sizep = csize;
			break;
		}
		if (size < csize) {
			error = EINVAL;
			break;
		}
		buf = kalloc(csize);
		if (buf == NULL) {
			error = ENOMEM;
			break;
		}
		kd_fill_cpumap(buf, true);
		error = copyout(buf, where, csize);
		*sizep = csize;
		kfree(buf, csize);
		break;
	}
	case KERN_KDWRITETR:
	case KERN_KDWRITETR_V3:
	case KERN_KDWRITEMAP:
	case KERN_KDWRITEMAP_V3: {
		vfs_context_t ctx = vfs_context_current();
		struct fileproc *fp;
		vnode_t vp;
		int fd = (int)value;
		if ((op == KERN_KDWRITEMAP || op == KERN_KDWRITEMAP_V3) && kd_map == NULL) {
			kd_make_map();
		}
		if ((error = kd_file_begin(fd, &vp, &fp, ctx)) != 0) {
			break;
		}
		/*
		 * Writing the events takes all of them, whatever the count asked;
		 * the count back is the events written (v3: plus its 24 bytes of
		 * headers).
		 */
		switch (op) {
		case KERN_KDWRITETR: {
			size_t count = (size_t)kd_ctrl.units * EVENTS_PER_UNIT + 1;
			error = kd_copy_out(0, vp, ctx, &RAW_file_offset, &count);
			*sizep = count;
			break;
		}
		case KERN_KDWRITETR_V3: {
			off_t hdr = RAW_file_offset;
			size_t count = (size_t)kd_ctrl.units * EVENTS_PER_UNIT + 1;
			RAW_file_offset += sizeof(struct kd_chunk_header) + sizeof(uint64_t);
			error = kd_copy_out(0, vp, ctx, &RAW_file_offset, &count);
			if (error == 0) {
				off_t end = RAW_file_offset;
				RAW_file_offset = hdr;
				error = kdbg_write_v3_event_chunk_header(0, V3_EVENTS_TAG,
				    count * sizeof(kd_buf), vp, ctx);
				RAW_file_offset = end;
			}
			*sizep = count + sizeof(struct kd_chunk_header) + sizeof(uint64_t);
			break;
		}
		case KERN_KDWRITEMAP:
			error = kd_map != NULL ? kd_write_v1_map(vp, ctx) : ENODATA;
			break;
		case KERN_KDWRITEMAP_V3:
			error = kd_write_v3_header(vp, ctx);
			if (error == 0) {
				error = kd_map != NULL ? kd_write_v3_map(vp, ctx) : ENODATA;
			}
			break;
		}
		kd_file_end(fd, vp, fp);
		break;
	}
	case KERN_KDTEST:
	default:
		error = ENOTSUP;
		break;
	}
out:
	ktrace_unlock();
	return error;
}

#pragma mark - boot

/*
 * Starts tracing for n_events at boot or wake, owned by the kernel: with
 * a filter description, or the Mach class by default; wrapping or not.
 */
void
kdebug_trace_start(unsigned int n_events, const char *filterdesc, bool wrapping,
    bool at_wake)
{
	uint8_t *bits = NULL;

	if (n_events == 0) {
		return;
	}
	kd_lock_init();
	ktrace_start_single_threaded();
	ktrace_kernel_configure(KTRACE_KDEBUG);

	kd_remove();
	nkdbufs = BOOT_EVENTS;
	if (kd_alloc_buffers(BOOT_EVENTS / EVENTS_PER_UNIT) != 0) {
		goto out;
	}
	if (!wrapping) {
		kd_ctrl.flags |= KDBG_NOWRAP;
	}
	/* A filter if one was given; in serial mode, the Mach class by default. */
	const char *desc = filterdesc != NULL && filterdesc[0] != '\0' ? filterdesc :
	    kdebug_serial ? "C1" : NULL;
	if (desc != NULL && kd_typefilter_alloc() == 0) {
		bits = kalloc(KDBG_TYPEFILTER_BITMAP_SIZE);
		if (bits != NULL) {
			memset(bits, 0, KDBG_TYPEFILTER_BITMAP_SIZE);
			kd_typefilter_parse(desc, bits);
			kd_typefilter_set(bits);
			kfree(bits, KDBG_TYPEFILTER_BITMAP_SIZE);
		}
	}
	if (!at_wake) {
		kd_copy_early();
	}
	kd_ctrl.nolog = 0;
	kdebug_enable = KDEBUG_ENABLE_TRACE | (kdebug_serial ? KDEBUG_ENABLE_SERIAL : 0);
	kd_commpage_update();
	printf("kernel tracing started with %u events\n", n_events);
out:
	ktrace_end_single_threaded();
}

void
kdebug_init(unsigned int n_events, char *filterdesc, bool wrapping)
{
	kd_lock_init();
	kd_inited = true;
	if (kdebug_serial) {
		n_events = 1;
	}
	kdebug_trace_start(n_events, filterdesc, wrapping, false);
}

#pragma mark - sysctls

SYSCTL_NODE(_kern, OID_AUTO, kdbg, CTLFLAG_RW | CTLFLAG_LOCKED, 0, "kdbg");

static int kd_sysctl_debug;
SYSCTL_INT(_kern_kdbg, OID_AUTO, debug, CTLFLAG_RW | CTLFLAG_LOCKED,
    &kd_sysctl_debug, 0, "");

static int
kd_sysctl_oldest(__unused struct sysctl_oid *oidp, __unused void *arg1,
    __unused int arg2, struct sysctl_req *req)
{
	if (req->newptr != USER_ADDR_NULL) {
		return EPERM;
	}
	return sysctl_handle_quad(oidp, &kd_ctrl.oldest_time, 0, req);
}
SYSCTL_PROC(_kern_kdbg, OID_AUTO, oldest_time,
    CTLTYPE_QUAD | CTLFLAG_RD | CTLFLAG_LOCKED, 0, 0, kd_sysctl_oldest, "Q", "");

static int
kd_sysctl_continuous(__unused struct sysctl_oid *oidp, __unused void *arg1,
    __unused int arg2, struct sysctl_req *req)
{
	int value = kd_ctrl.continuous ? 1 : 0, changed = 0;
	int error = sysctl_io_number(req, value, sizeof(value), &value, &changed);

	if (error == 0 && changed) {
		kd_ctrl.continuous = value != 0;
	}
	return error;
}
SYSCTL_PROC(_kern_kdbg, OID_AUTO, experimental_continuous,
    CTLTYPE_INT | CTLFLAG_RW | CTLFLAG_LOCKED, 0, 0, kd_sysctl_continuous, "I", "");
