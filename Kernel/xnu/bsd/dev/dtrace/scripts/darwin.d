/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The process and thread views of D scripts: psinfo_t and lwpsinfo_t,
 * the translators that fill them from the kernel's proc and thread,
 * curpsinfo, curlwpsinfo, curproc, uthread, cwd and root, and the
 * constants that go with them. (sched.d has the processor's.)
 *
 * Written for Minkar in a clean room, from the kernel's structures (its
 * own headers) and what D scripts get from the library it replaces:
 * every name, type, member offset and size, and the members' values for
 * running, sleeping and stopped threads, kernel threads, and processes
 * with and without arguments, environment, terminal or session of their
 * own, measured one by one.
 */

/* Process states, as Solaris numbers them. */
inline int SIDL = 1;
inline int SRUN = 2;
inline int SSLEEP = 3;
inline int SSTOP = 4;
inline int SZOMB = 5;
inline int SONPROC = 6;

/* Data models. */
inline int PR_MODEL_ILP32 = 1;
inline int PR_MODEL_LP64 = 2;

/* The kernel's thread states (thread->state). */
inline int TH_WAIT = 0x01;
inline int TH_SUSP = 0x02;
inline int TH_RUN = 0x04;
inline int TH_UNINT = 0x08;
inline int TH_TERMINATE = 0x10;
inline int TH_IDLE = 0x80;

/* proc->p_flag: a 64-bit process. */
inline int P_LP64 = 0x4;

typedef int taskid_t;
typedef int projid_t;
typedef int poolid_t;
typedef int zoneid_t;
typedef int psetid_t;

typedef struct timespec timestruc_t;

typedef struct psinfo {
	int		pr_nlwp;	/* threads */
	pid_t		pr_pid;
	pid_t		pr_ppid;
	pid_t		pr_pgid;
	pid_t		pr_sid;		/* session */
	uid_t		pr_uid;		/* real */
	uid_t		pr_euid;	/* effective */
	gid_t		pr_gid;		/* real */
	gid_t		pr_egid;	/* effective */
	uintptr_t	pr_addr;	/* the proc */
	dev_t		pr_ttydev;	/* controlling terminal, or -1 */
	timestruc_t	pr_start;	/* not kept: 0 */
	char		pr_fname[16];
	char		pr_psargs[80];
	int		pr_argc;
	user_addr_t	pr_argv;
	user_addr_t	pr_envp;
	char		pr_dmodel;	/* PR_MODEL_* */
	taskid_t	pr_taskid;
	projid_t	pr_projid;
	poolid_t	pr_poolid;
	zoneid_t	pr_zoneid;
	struct timeval	pr_start_tv;	/* when the process started */
} psinfo_t;

typedef struct lwpsinfo {
	int		pr_flag;
	id_t		pr_lwpid;	/* thread ID */
	uintptr_t	pr_addr;	/* the thread */
	uintptr_t	pr_wchan;
	char		pr_stype;
	char		pr_state;
	char		pr_sname;
	short		pr_syscall;
	int		pr_pri;		/* scheduled priority */
	char		pr_clname[8];	/* "RT", "TS" or "SY" */
	int		pr_thstate;	/* thread->state, TH_* */
	processorid_t	pr_onpro;	/* last processor */
	processorid_t	pr_bindpro;
	psetid_t	pr_bindpset;
} lwpsinfo_t;

translator psinfo_t < struct proc *P > {
	pr_nlwp = ((struct task *)P->task)->thread_count;
	pr_pid = P->p_pid;
	pr_ppid = P->p_ppid;
	pr_pgid = P->p_pgrpid;
	pr_sid = P->p_pgrp->pg_session->s_sid;
	pr_uid = P->p_ruid;
	pr_euid = P->p_uid;
	pr_gid = P->p_rgid;
	pr_egid = P->p_gid;
	pr_addr = (uintptr_t)P;
	pr_ttydev = P->p_pgrp->pg_session->s_ttyvp == NULL ? (dev_t)-1 :
	    P->p_pgrp->pg_session->s_ttyp->t_dev;
	pr_start = *((timestruc_t *)`dtrace_zero);	/* not kept */
	pr_fname = P->p_comm;
	pr_psargs = P->p_comm;
	pr_argc = P->p_argc;
	pr_argv = P->p_dtrace_argv;
	pr_envp = P->p_dtrace_envp;
	pr_dmodel = (P->p_flag & P_LP64) ? PR_MODEL_LP64 : PR_MODEL_ILP32;
	pr_taskid = 0;
	pr_projid = 0;
	pr_poolid = 0;
	pr_zoneid = 0;
	pr_start_tv = P->p_start;
};

translator lwpsinfo_t < struct thread *T > {
	pr_flag = 0;
	pr_lwpid = T->thread_id;
	pr_addr = (uintptr_t)T;
	pr_wchan = 0;
	pr_stype = 0;
	pr_state = SRUN;
	pr_sname = 'R';
	pr_syscall = 0;
	pr_pri = T->sched_pri;
	pr_clname = (T->sched_mode & 0x1) ? "RT" :
	    (T->sched_mode & 0x2) ? "TS" : "SY";
	pr_thstate = T->state;
	pr_onpro = T->last_processor == NULL ? -1 : T->last_processor->cpu_id;
	pr_bindpro = -1;
	pr_bindpset = -1;
};

/* The current process, its BSD thread, and its directories' names. */
inline struct proc *curproc = (struct proc *)curthread->task->bsd_info;
inline struct uthread *uthread = (struct uthread *)curthread->uthread;
inline string cwd = stringof(curproc->p_fd->fd_cdir->v_name);
inline string root = curproc->p_fd->fd_rdir == NULL ? "/" :
    stringof(curproc->p_fd->fd_rdir->v_name);

inline psinfo_t *curpsinfo = xlate <psinfo_t *> (curproc);
inline lwpsinfo_t *curlwpsinfo = xlate <lwpsinfo_t *> (curthread);
