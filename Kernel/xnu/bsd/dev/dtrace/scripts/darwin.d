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

/* lwpsinfo_t's pr_state, with pr_sname's letter */
inline char SSLEEP = 1;		/* 'S' */
#pragma D binding "1.0" SSLEEP
inline char SRUN = 2;		/* 'R' */
#pragma D binding "1.0" SRUN
inline char SZOMB = 3;		/* 'Z' */
#pragma D binding "1.0" SZOMB
inline char SSTOP = 4;		/* 'T' */
#pragma D binding "1.0" SSTOP
inline char SIDL = 5;		/* 'I' */
#pragma D binding "1.0" SIDL
inline char SONPROC = 6;	/* 'O' */
#pragma D binding "1.0" SONPROC
inline char SWAIT = 7;		/* 'W' */
#pragma D binding "1.0" SWAIT

/* struct thread's state bits and modes (osfmk/kern/thread.h, sched.h) */
inline int MINKAR_TH_WAIT = 0x01;
inline int MINKAR_TH_SUSP = 0x02;
inline int MINKAR_TH_RUN = 0x04;
inline int MINKAR_TH_TERMINATE = 0x10;
inline int MINKAR_TH_IDLE = 0x80;
inline int MINKAR_TH_MODE_REALTIME = 1;
inline int MINKAR_TH_MODE_FIXED = 2;
inline int MINKAR_P_LP64 = 0x00000004;	/* bsd/sys/proc.h */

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
	dev_t		pr_ttydev;	/* controlling terminal, or -1 */
	string		pr_fname;	/* name of the executable */
	string		pr_psargs;	/* the start of the argument list */
	int		pr_argc;	/* initial argument count */
	user_addr_t	pr_argv;	/* initial argument vector */
	user_addr_t	pr_envp;	/* initial environment vector */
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
	pr_ttydev = (dev_t)-1;
	pr_fname = stringof(P->p_comm);
	pr_psargs = stringof(P->p_comm);
	pr_argc = P->p_argc;
	pr_argv = P->p_dtrace_argv;
	pr_envp = P->p_dtrace_envp;
	pr_dmodel = (P->p_flag & MINKAR_P_LP64) ? PR_MODEL_LP64 : PR_MODEL_ILP32;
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
	    (T->state & MINKAR_TH_TERMINATE) ? SZOMB :
	    (T->state & MINKAR_TH_SUSP) ? SSTOP :
	    (T->state & MINKAR_TH_WAIT) ? SSLEEP :
	    (T->state & MINKAR_TH_IDLE) ? SIDL :
	    (T == curthread) ? SONPROC :
	    (T->state & MINKAR_TH_RUN) ? SRUN : SWAIT;
	pr_sname =
	    (T->state & MINKAR_TH_TERMINATE) ? 'Z' :
	    (T->state & MINKAR_TH_SUSP) ? 'T' :
	    (T->state & MINKAR_TH_WAIT) ? 'S' :
	    (T->state & MINKAR_TH_IDLE) ? 'I' :
	    (T == curthread) ? 'O' :
	    (T->state & MINKAR_TH_RUN) ? 'R' : 'W';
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
