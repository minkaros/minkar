/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * darwin.d: the process and thread views of the DTrace documentation
 * (psinfo_t, lwpsinfo_t, curpsinfo, curlwpsinfo and the lwpsinfo_t states),
 * translated from the kernel's struct proc and struct thread, and the
 * types the other D libraries (sched.d, ...) and the sdt providers' argument
 * mappings (bsd/dev/dtrace/sdt_subr.c) take from it.
 *
 * Darwin has no zones, projects, tasks in the Solaris sense, or processor
 * sets: their identifiers read 0, or -1 where the documentation gives -1
 * for "none".
 *
 * It also gives D programs the current process and its BSD thread
 * (curproc, uthread), the documentation's cwd and root, and the constants
 * those structures and the psinfo_t/lwpsinfo_t fields are read with:
 * the proc(4) pr_flag and pr_stype values (PR_*, SOBJ_*), and the kernel's
 * P_LP64, TH_* thread states and THREAD_TAG_* tags (bsd/sys/proc.h,
 * osfmk/kern/thread.h).
 *
 * Where no allowed input gives an interface value of this file (the
 * library does not load on the reference build, whose kernel lacks the
 * members it translates from, so nothing of it can be measured there), the
 * value is marked MINKAR-INTERFACE-UNSOURCED-WAITING and waits for a source.
 */

#pragma D depends_on module mach_kernel

typedef int psetid_t;
typedef int taskid_t;
typedef int projid_t;
typedef int poolid_t;
typedef short pri_t;
typedef struct processor disp_t;

/* pr_dmodel */
inline char PR_MODEL_ILP32 = 1;
#pragma D binding "1.0" PR_MODEL_ILP32
inline char PR_MODEL_LP64 = 2;
#pragma D binding "1.0" PR_MODEL_LP64

/*
 * lwpsinfo_t's pr_state, with pr_sname's letter. SIDL to SZOMB are the
 * kernel's process status values (bsd/sys/proc.h, "Status values").
 */
inline char SIDL = 1;		/* 'I' */
#pragma D binding "1.0" SIDL
inline char SRUN = 2;		/* 'R' */
#pragma D binding "1.0" SRUN
inline char SSLEEP = 3;		/* 'S' */
#pragma D binding "1.0" SSLEEP
inline char SSTOP = 4;		/* 'T' */
#pragma D binding "1.0" SSTOP
inline char SZOMB = 5;		/* 'Z' */
#pragma D binding "1.0" SZOMB
inline char SONPROC = 6;	/* 'O' */
#pragma D binding "1.0" SONPROC
inline char SWAIT = 7;		/* 'W' */
#pragma D binding "1.0" SWAIT

/*
 * pr_flag values (the proc(4) interface, as in the DTrace documentation's
 * psinfo_t and lwpsinfo_t). Every value and binding but PR_IDLE's is
 * illumos's (illumos-gate f28739e5d85ee5bb8b160d6adf16cde9d5a4b7c4,
 * usr/src/uts/common/sys/procfs.h and
 * usr/src/lib/libdtrace/common/procfs.d.in, CDDL-1.0).
 */
inline int PR_STOPPED = 0x00000001;	/* thread is stopped */
#pragma D binding "1.0" PR_STOPPED
inline int PR_ISTOP = 0x00000002;	/* stopped on an event of interest */
#pragma D binding "1.0" PR_ISTOP
inline int PR_DSTOP = 0x00000004;	/* a stop directive is in effect */
#pragma D binding "1.0" PR_DSTOP
inline int PR_STEP = 0x00000008;	/* a single-step directive is in effect */
#pragma D binding "1.0" PR_STEP
inline int PR_ASLEEP = 0x00000010;	/* sleeping in an interruptible wait */
#pragma D binding "1.0" PR_ASLEEP
inline int PR_PCINVAL = 0x00000020;	/* the pc is not a valid address */
#pragma D binding "1.0" PR_PCINVAL
inline int PR_ASLWP = 0x00000040;	/* obsolete, never set */
#pragma D binding "1.0" PR_ASLWP
inline int PR_AGENT = 0x00000080;	/* the agent thread */
#pragma D binding "1.0" PR_AGENT
inline int PR_DETACH = 0x00000100;	/* a detached thread */
#pragma D binding "1.0" PR_DETACH
inline int PR_DAEMON = 0x00000200;	/* a daemon thread */
#pragma D binding "1.0" PR_DAEMON
inline int PR_ISSYS = 0x00001000;	/* a system process */
#pragma D binding "1.0" PR_ISSYS
inline int PR_VFORKP = 0x00002000;	/* the parent of a vfork in progress */
#pragma D binding "1.0" PR_VFORKP
inline int PR_ORPHAN = 0x00004000;	/* its process image is gone */
#pragma D binding "1.0" PR_ORPHAN
inline int PR_FORK = 0x00100000;	/* inherit-on-fork is set */
#pragma D binding "1.0" PR_FORK
inline int PR_RLC = 0x00200000;		/* run-on-last-close is set */
#pragma D binding "1.0" PR_RLC
inline int PR_KLC = 0x00400000;		/* kill-on-last-close is set */
#pragma D binding "1.0" PR_KLC
inline int PR_ASYNC = 0x00800000;	/* asynchronous stop is set */
#pragma D binding "1.0" PR_ASYNC
inline int PR_MSACCT = 0x01000000;	/* microstate accounting is on */
#pragma D binding "1.0" PR_MSACCT
inline int PR_BPTADJ = 0x02000000;	/* breakpoint trap pc adjustment is on */
#pragma D binding "1.0" PR_BPTADJ
inline int PR_PTRACE = 0x04000000;	/* traced with ptrace(2) */
#pragma D binding "1.0" PR_PTRACE
inline int PR_MSFORK = 0x08000000;	/* microstate accounting inherited */
#pragma D binding "1.0" PR_MSFORK
/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: PR_IDLE's value and binding; illumos
 * gives 0x00000400 and "1.4". No translator here sets it.
 */
inline int PR_IDLE = 0x10000000;	/* an idle thread */
#pragma D binding "1.0" PR_IDLE

/* pr_stype values: the kind of object a thread sleeps on */
inline char SOBJ_NONE = 0;
#pragma D binding "1.0" SOBJ_NONE
inline char SOBJ_MUTEX = 1;
#pragma D binding "1.0" SOBJ_MUTEX
inline char SOBJ_RWLOCK = 2;
#pragma D binding "1.0" SOBJ_RWLOCK
inline char SOBJ_CV = 3;
#pragma D binding "1.0" SOBJ_CV
inline char SOBJ_SEMA = 4;
#pragma D binding "1.0" SOBJ_SEMA
inline char SOBJ_USER = 5;
#pragma D binding "1.0" SOBJ_USER
inline char SOBJ_USER_PI = 6;
#pragma D binding "1.0" SOBJ_USER_PI
inline char SOBJ_SHUTTLE = 7;
#pragma D binding "1.0" SOBJ_SHUTTLE

/* struct proc's p_flag (bsd/sys/proc.h) */
inline int P_LP64 = 0x00000004;		/* a 64-bit process */
#pragma D binding "1.0" P_LP64

/*
 * struct uthread's uu_flag: a thread lending its address space to a vfork
 * child. This kernel has no vfork(2): config/MASTER* do not set CONFIG_VFORK,
 * so trap 66 is nosys (bsd/kern/syscalls.master), bsd/kern/kern_fork.c has no
 * vfork path, libsystem_kernel makes no __vfork stub (its Makefile), and
 * libsystem_c's vfork() forks as fork() does (sys/fork.c, _do_fork). So no
 * thread has it. MINKAR-INTERFACE-UNSOURCED-WAITING: the value; this branch's
 * bsd/sys/user.h no longer defines UT_VFORK, and Darwin 19's (devel) is not in
 * this tree.
 */
inline int UT_VFORK = 0x40000000;
#pragma D binding "1.0" UT_VFORK

/* struct thread's state bits (osfmk/kern/thread.h) */
inline int TH_WAIT = 0x01;		/* queued for waiting */
#pragma D binding "1.0" TH_WAIT
inline int TH_SUSP = 0x02;		/* stopped or asked to stop */
#pragma D binding "1.0" TH_SUSP
inline int TH_RUN = 0x04;		/* running or on a run queue */
#pragma D binding "1.0" TH_RUN
inline int TH_UNINT = 0x08;		/* waiting uninterruptibly */
#pragma D binding "1.0" TH_UNINT
inline int TH_TERMINATE = 0x10;		/* halted at termination */
#pragma D binding "1.0" TH_TERMINATE
inline int TH_TERMINATE2 = 0x20;	/* on the termination queue */
#pragma D binding "1.0" TH_TERMINATE2
inline int TH_IDLE = 0x80;		/* a processor's idle thread */
#pragma D binding "1.0" TH_IDLE

/*
 * struct thread's thread_tag: values and type from osfmk/kern/thread.h
 * (lines 163-166, thread_tag_t, an options type of uint16_t; line 980,
 * the member).
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the binding version of the three tags. No
 * allowed input gives it, and the reference build's D libraries do not
 * load, so dtrace -xversion cannot measure it there.
 */
inline thread_tag_t THREAD_TAG_MAINTHREAD = 0x01;
#pragma D binding "1.0" THREAD_TAG_MAINTHREAD
inline thread_tag_t THREAD_TAG_CALLOUT = 0x02;
#pragma D binding "1.0" THREAD_TAG_CALLOUT
inline thread_tag_t THREAD_TAG_IOWORKLOOP = 0x04;
#pragma D binding "1.0" THREAD_TAG_IOWORKLOOP

/* osfmk/mach/mach_types.h */
inline processor_t PROCESSOR_NULL = (processor_t)0;
#pragma D binding "1.0" PROCESSOR_NULL

/* struct thread's scheduling modes (osfmk/kern/sched.h) */
inline int MINKAR_TH_MODE_REALTIME = 1;
inline int MINKAR_TH_MODE_FIXED = 2;

/*
 * The current thread's process, as current_proc() gives it
 * (bsd/kern/bsd_stubs.c): the thread's read-only proc pointer
 * (osfmk/kern/thread.h, tro_proc), or the kernel's process (kernproc,
 * bsd/kern/bsd_init.c) for a thread that has none. And its BSD thread
 * (bsd_kern.c's get_bsdthread_info).
 */
inline struct proc *curproc = (curthread->t_tro->tro_proc != NULL) ?
    curthread->t_tro->tro_proc : `kernproc;
#pragma D attributes Stable/Private/Common curproc
#pragma D binding "1.0" curproc

inline struct uthread *uthread =
    (struct uthread *)((uintptr_t)curthread + sizeof (struct thread));
#pragma D attributes Stable/Private/Common uthread
#pragma D binding "1.0" uthread

/*
 * cwd and root: the process's current and root directories. Darwin keeps
 * no path in a vnode, only its last component, so that is what they give
 * (as DTTk's pathopens.d expects). The root of a file system
 * (VROOT, bsd/sys/vnode_internal.h) is named by where it is mounted
 * ("/" for the boot volume, whose vnode carries the volume's name), and a
 * process with no directory (the kernel) gives "/".
 * MINKAR-INTERFACE-UNSOURCED-WAITING: what cwd and root give; neither can be
 * measured on the reference build.
 */
inline string cwd = (curproc->p_fd.fd_cdir == NULL) ? "/" :
    (curproc->p_fd.fd_cdir->v_flag & 0x000001 /* VROOT */) ?
    stringof(curproc->p_fd.fd_cdir->v_mount->mnt_vfsstat.f_mntonname) :
    (curproc->p_fd.fd_cdir->v_name == NULL) ? "/" :
    stringof(curproc->p_fd.fd_cdir->v_name);
#pragma D attributes Stable/Stable/Common cwd
#pragma D binding "1.0" cwd

inline string root = (curproc->p_fd.fd_rdir == NULL) ? "/" :
    (curproc->p_fd.fd_rdir->v_flag & 0x000001 /* VROOT */) ?
    stringof(curproc->p_fd.fd_rdir->v_mount->mnt_vfsstat.f_mntonname) :
    (curproc->p_fd.fd_rdir->v_name == NULL) ? "/" :
    stringof(curproc->p_fd.fd_rdir->v_name);
#pragma D attributes Stable/Stable/Common root
#pragma D binding "1.0" root

/*
 * psinfo_t and lwpsinfo_t: the members both have in common with illumos's
 * (illumos-gate f28739e5d85ee5bb8b160d6adf16cde9d5a4b7c4,
 * usr/src/uts/common/sys/procfs.h, CDDL-1.0) are in illumos's relative
 * order, with illumos's types except the ones named below. pr_sname's
 * letters for SSTOP, SSLEEP, SRUN, SONPROC, SZOMB and SWAIT are those of
 * illumos's lwpsinfo_t translator (usr/src/lib/libdtrace/common/procfs.d.in).
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the types of pr_fname, pr_psargs and
 * pr_clname (strings here, character arrays in illumos; FreeBSD's
 * psinfo.d, release/14.2.0, also has pr_psargs as a string) and of
 * pr_lwpid (uint64_t here, illumos's id_t is 32 bits); which of illumos's
 * members are left out; the Darwin members pr_uniqueid and pr_basepri;
 * pr_sname's 'I' for SIDL; and the values lwpsinfo_t's members are
 * translated from (pr_flag, pr_lwpid, pr_wchan, pr_state, pr_syscall,
 * pr_clname, pr_bindpro). FreeBSD orders lwpsinfo_t's members otherwise.
 * scripts/procfs.d's own header names no license, and the reference build
 * cannot load the library.
 */
typedef struct psinfo {
	int		pr_flag;	/* process flags (p_flag) */
	int		pr_nlwp;	/* number of threads */
	pid_t		pr_pid;		/* process id */
	pid_t		pr_ppid;	/* parent's process id */
	pid_t		pr_pgid;	/* process group id */
	pid_t		pr_sid;		/* session id */
	uid_t		pr_uid;		/* real user id */
	uid_t		pr_euid;	/* effective user id */
	gid_t		pr_gid;		/* real group id */
	gid_t		pr_egid;	/* effective group id */
	uintptr_t	pr_addr;	/* address of the struct proc */
	dev_t		pr_ttydev;	/* controlling terminal, or NODEV */
	string		pr_fname;	/* name of the executable */
	string		pr_psargs;	/* the start of the argument list */
	int		pr_argc;	/* initial argument count */
	uintptr_t	pr_argv;	/* initial argument vector */
	uintptr_t	pr_envp;	/* initial environment vector */
	char		pr_dmodel;	/* PR_MODEL_ILP32 or PR_MODEL_LP64 */
	taskid_t	pr_taskid;	/* always 0 */
	projid_t	pr_projid;	/* always 0 */
	poolid_t	pr_poolid;	/* always 0 */
	zoneid_t	pr_zoneid;	/* always 0 */
	uint64_t	pr_uniqueid;	/* Darwin: the process's unique id */
} psinfo_t;

translator psinfo_t < struct proc *P > {
	pr_flag = P->p_flag;
	pr_nlwp = ((struct task *)((uintptr_t)P + `proc_struct_size))->thread_count;
	pr_pid = P->p_pid;
	pr_ppid = P->p_ppid;
	pr_pgid = P->p_pgrpid;
	pr_sid = P->p_sessionid;
	pr_uid = P->p_ruid;
	pr_euid = P->p_uid;
	pr_gid = P->p_rgid;
	pr_egid = P->p_gid;
	pr_addr = (uintptr_t)P;
	/*
	 * The session's controlling terminal (bsd/sys/proc_internal.h:
	 * p_pgrp, pg_session, s_ttyp; bsd/sys/tty.h: t_dev), or NODEV
	 * (bsd/sys/param.h) for a process without one. A process has one
	 * only while P_CONTROLT (0x00000002, bsd/sys/proc.h) is set in its
	 * p_flag, as the kernel's own readers of the terminal decide
	 * (bsd/kern/kern_sysctl.c and proc_info.c, e_tdev; kern_acct.c,
	 * ac_tty); tty.c sets the flag when the terminal is attached and
	 * kern_proc.c clears it when a new session starts. The pointer
	 * tests only keep the translator from reading through NULL.
	 */
	pr_ttydev = ((P->p_flag & 0x00000002 /* P_CONTROLT */) == 0 ||
	    P->p_pgrp.__smr_ptr == NULL ||
	    P->p_pgrp.__smr_ptr->pg_session == NULL ||
	    P->p_pgrp.__smr_ptr->pg_session->s_ttyp == NULL) ? (dev_t)-1 :
	    P->p_pgrp.__smr_ptr->pg_session->s_ttyp->t_dev;
	pr_fname = stringof(P->p_comm);
	pr_psargs = stringof(P->p_comm);
	pr_argc = P->p_argc;
	pr_argv = P->p_dtrace_argv;
	pr_envp = P->p_dtrace_envp;
	pr_dmodel = (P->p_flag & P_LP64) ? PR_MODEL_LP64 : PR_MODEL_ILP32;
	pr_taskid = 0;
	pr_projid = 0;
	pr_poolid = 0;
	pr_zoneid = 0;
	pr_uniqueid = P->p_proc_ro->proc_data.p_uniqueid;
};

/* The process a thread belongs to (proc lwp-create's second argument). */
translator psinfo_t < struct thread *T > {
	pr_flag = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_flag;
	pr_nlwp = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_nlwp;
	pr_pid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_pid;
	pr_ppid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_ppid;
	pr_pgid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_pgid;
	pr_sid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_sid;
	pr_uid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_uid;
	pr_euid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_euid;
	pr_gid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_gid;
	pr_egid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_egid;
	pr_addr = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_addr;
	pr_ttydev = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_ttydev;
	pr_fname = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_fname;
	pr_psargs = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_psargs;
	pr_argc = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_argc;
	pr_argv = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_argv;
	pr_envp = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_envp;
	pr_dmodel = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_dmodel;
	pr_taskid = 0;
	pr_projid = 0;
	pr_poolid = 0;
	pr_zoneid = 0;
	pr_uniqueid = xlate <psinfo_t *> (T->t_tro->tro_proc)->pr_uniqueid;
};

typedef struct lwpsinfo {
	int		pr_flag;	/* thread scheduling flags (sched_flags) */
	uint64_t	pr_lwpid;	/* thread id */
	uintptr_t	pr_addr;	/* address of the struct thread */
	uintptr_t	pr_wchan;	/* event waited on, or 0 */
	char		pr_stype;	/* always 0 */
	char		pr_state;	/* SSLEEP, SRUN, ... */
	char		pr_sname;	/* pr_state's letter */
	char		pr_nice;	/* the process's nice value */
	short		pr_syscall;	/* always 0 */
	int		pr_pri;		/* scheduled priority */
	int		pr_basepri;	/* Darwin: base priority */
	string		pr_clname;	/* "RT", "FX" or "TS" */
	processorid_t	pr_onpro;	/* processor last run on, or -1 */
	processorid_t	pr_bindpro;	/* processor bound to, or -1 */
	psetid_t	pr_bindpset;	/* always -1 */
} lwpsinfo_t;

translator lwpsinfo_t < struct thread *T > {
	pr_flag = T->sched_flags;
	pr_lwpid = T->thread_id;
	pr_addr = (uintptr_t)T;
	pr_wchan = (uintptr_t)T->wait_event;
	pr_stype = 0;
	pr_state =
	    (T->state & TH_TERMINATE) ? SZOMB :
	    (T->state & TH_SUSP) ? SSTOP :
	    (T->state & TH_WAIT) ? SSLEEP :
	    (T->state & TH_IDLE) ? SIDL :
	    (T == curthread) ? SONPROC :
	    (T->state & TH_RUN) ? SRUN : SWAIT;
	pr_sname =
	    (T->state & TH_TERMINATE) ? 'Z' :
	    (T->state & TH_SUSP) ? 'T' :
	    (T->state & TH_WAIT) ? 'S' :
	    (T->state & TH_IDLE) ? 'I' :
	    (T == curthread) ? 'O' :
	    (T->state & TH_RUN) ? 'R' : 'W';
	pr_nice = T->t_tro->tro_proc->p_nice;
	pr_syscall = 0;
	pr_pri = T->sched_pri;
	pr_basepri = T->base_pri;
	pr_clname =
	    (T->sched_mode == MINKAR_TH_MODE_REALTIME) ? "RT" :
	    (T->sched_mode == MINKAR_TH_MODE_FIXED) ? "FX" : "TS";
	pr_onpro = (T->last_processor != NULL) ? T->last_processor->cpu_id : -1;
	pr_bindpro = (T->bound_processor != NULL) ? T->bound_processor->cpu_id : -1;
	pr_bindpset = -1;
};

inline psinfo_t *curpsinfo = xlate <psinfo_t *> (curthread->t_tro->tro_proc);
#pragma D attributes Stable/Stable/Common curpsinfo
#pragma D binding "1.0" curpsinfo

inline lwpsinfo_t *curlwpsinfo = xlate <lwpsinfo_t *> (curthread);
#pragma D attributes Stable/Stable/Common curlwpsinfo
#pragma D binding "1.0" curlwpsinfo
