/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * io.d: the io provider's argument views of the DTrace documentation
 * (bufinfo_t, devinfo_t, fileinfo_t), translated from the kernel's
 * struct buf (bsd/sys/buf_internal.h), as bsd/dev/dtrace/sdt_subr.c maps
 * the io probes' arguments, and the B_* flags of <sys/buf.h> and
 * bsd/sys/buf_internal.h for b_flags.
 *
 * Darwin keeps no path in a vnode: fi_pathname is "??/" followed by the
 * parent directory's name and the file's name. The device views come from
 * the file system the buffer's vnode lives on: dev_pathname is the device
 * it was mounted from, dev_statname that path's last component.
 *
 * It also has the documentation's fds[]: the fileinfo_t of each of the
 * current process's file descriptors, translated from its struct fileproc
 * (bsd/sys/file_internal.h), with the open(2) flags of <sys/fcntl.h> for
 * fi_oflags and the DTYPE_* descriptor types. The library does not depend
 * on the io provider, so fds[] is there when the kernel has none.
 *
 * Where no allowed input gives an interface value of this file (the D
 * libraries do not load on the reference build, so nothing of them can be
 * measured there), the value is marked MINKAR-INTERFACE-UNSOURCED-WAITING and
 * waits for a source.
 */

#pragma D depends_on library darwin.d
#pragma D depends_on module mach_kernel

inline int B_WRITE = 0x00000000;
#pragma D binding "1.0" B_WRITE
inline int B_READ = 0x00000001;
#pragma D binding "1.0" B_READ
inline int B_ASYNC = 0x00000002;
#pragma D binding "1.0" B_ASYNC
inline int B_NOCACHE = 0x00000004;
#pragma D binding "1.0" B_NOCACHE
inline int B_DELWRI = 0x00000008;
#pragma D binding "1.0" B_DELWRI
inline int B_LOCKED = 0x00000010;
#pragma D binding "1.0" B_LOCKED
inline int B_PHYS = 0x00000020;
#pragma D binding "1.0" B_PHYS
inline int B_CLUSTER = 0x00000040;
#pragma D binding "1.0" B_CLUSTER
inline int B_PAGEIO = 0x00000080;
#pragma D binding "1.0" B_PAGEIO
inline int B_META = 0x00000100;
#pragma D binding "1.0" B_META
inline int B_RAW = 0x00000200;
#pragma D binding "1.0" B_RAW
inline int B_FUA = 0x00000400;
#pragma D binding "1.0" B_FUA
inline int B_PASSIVE = 0x00000800;
#pragma D binding "1.0" B_PASSIVE
inline int B_IOSTREAMING = 0x00001000;
#pragma D binding "1.0" B_IOSTREAMING
inline int B_THROTTLED_IO = 0x00002000;
#pragma D binding "1.0" B_THROTTLED_IO
inline int B_ENCRYPTED_IO = 0x00004000;
#pragma D binding "1.0" B_ENCRYPTED_IO
inline int B_STATICCONTENT = 0x00008000;
#pragma D binding "1.0" B_STATICCONTENT
inline int B_CACHE = 0x00010000;
#pragma D binding "1.0" B_CACHE
inline int B_DONE = 0x00020000;
#pragma D binding "1.0" B_DONE
inline int B_INVAL = 0x00040000;
#pragma D binding "1.0" B_INVAL
inline int B_ERROR = 0x00080000;
#pragma D binding "1.0" B_ERROR
inline int B_EINTR = 0x00100000;
#pragma D binding "1.0" B_EINTR
inline int B_AGE = 0x00200000;
#pragma D binding "1.0" B_AGE
inline int B_CALL = 0x00800000;
#pragma D binding "1.0" B_CALL
inline int B_WASDIRTY = 0x02000000;
#pragma D binding "1.0" B_WASDIRTY

/*
 * The members, their order and types are illumos's bufinfo_t
 * (illumos-gate f28739e5d85ee5bb8b160d6adf16cde9d5a4b7c4,
 * usr/src/lib/libdtrace/common/io.d.in, CDDL-1.0). The order of
 * b_lblkno and b_blkno was also measured on Minkar's reference build
 * (2026-12-14) and is the same.
 */
typedef struct bufinfo {
	int		b_flags;	/* B_* flags */
	size_t		b_bcount;	/* number of bytes */
	caddr_t		b_addr;		/* buffer address */
	uint64_t	b_lblkno;	/* logical block number */
	uint64_t	b_blkno;	/* physical block number */
	size_t		b_resid;	/* bytes not transferred */
	size_t		b_bufsize;	/* size of the buffer */
	caddr_t		b_iodone;	/* completion routine */
	int		b_error;	/* errno, if any */
	dev_t		b_edev;		/* device */
} bufinfo_t;

translator bufinfo_t < struct buf *B > {
	b_flags = B->b_flags;
	b_bcount = B->b_bcount;
	b_addr = (caddr_t)B->b_datap;
	b_blkno = B->b_blkno;
	b_lblkno = B->b_lblkno;
	b_resid = B->b_resid;
	b_bufsize = B->b_bufsize;
	b_iodone = (caddr_t)B->b_iodone;
	b_error = B->b_error;
	b_edev = B->b_dev;
};

/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: what dev_name, dev_statname and
 * dev_pathname give.
 */
typedef struct devinfo {
	int		dev_major;	/* major number */
	int		dev_minor;	/* minor number */
	int		dev_instance;	/* the minor number */
	string		dev_name;	/* "disk" */
	string		dev_statname;	/* e.g. "disk0s2" */
	string		dev_pathname;	/* e.g. "/dev/disk0s2" */
} devinfo_t;

translator devinfo_t < struct buf *B > {
	dev_major = (B->b_dev >> 24) & 0xff;
	dev_minor = B->b_dev & 0xffffff;
	dev_instance = B->b_dev & 0xffffff;
	dev_name = "disk";
	dev_statname = (B->b_vp == NULL || B->b_vp->v_mount == NULL) ? "??" :
	    basename(stringof(B->b_vp->v_mount->mnt_vfsstat.f_mntfromname));
	dev_pathname = (B->b_vp == NULL || B->b_vp->v_mount == NULL) ? "<unknown>" :
	    stringof(B->b_vp->v_mount->mnt_vfsstat.f_mntfromname);
};

/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: what fi_name, fi_dirname, fi_pathname,
 * fi_offset and fi_mount give for a struct buf, and fi_name, fi_dirname,
 * fi_pathname and fi_mount for a vnode.
 */
typedef struct fileinfo {
	string		fi_name;	/* file name */
	string		fi_dirname;	/* parent directory's name */
	string		fi_pathname;	/* "??/" dirname "/" name */
	off_t		fi_offset;	/* offset in the file, -1 if unknown */
	string		fi_fs;		/* file system type */
	string		fi_mount;	/* where it is mounted */
	int		fi_oflags;	/* always 0 */
} fileinfo_t;

translator fileinfo_t < struct buf *B > {
	fi_name = (B->b_vp == NULL || B->b_vp->v_name == NULL) ? "<unknown>" :
	    stringof(B->b_vp->v_name);
	fi_dirname = (B->b_vp == NULL || B->b_vp->v_parent == NULL ||
	    B->b_vp->v_parent->v_name == NULL) ? "<unknown>" :
	    stringof(B->b_vp->v_parent->v_name);
	fi_pathname = strjoin("??/",
	    strjoin((B->b_vp == NULL || B->b_vp->v_parent == NULL ||
	    B->b_vp->v_parent->v_name == NULL) ? "<unknown>" :
	    stringof(B->b_vp->v_parent->v_name),
	    strjoin("/", (B->b_vp == NULL || B->b_vp->v_name == NULL) ?
	    "<unknown>" : stringof(B->b_vp->v_name))));
	fi_offset = -1;
	fi_fs = (B->b_vp == NULL || B->b_vp->v_mount == NULL) ? "<none>" :
	    stringof(B->b_vp->v_mount->mnt_vfsstat.f_fstypename);
	fi_mount = (B->b_vp == NULL || B->b_vp->v_mount == NULL) ? "<none>" :
	    stringof(B->b_vp->v_mount->mnt_vfsstat.f_mntonname);
	fi_oflags = 0;
};

/*
 * open(2) flags, as fi_oflags shows them (<sys/fcntl.h>). O_RDONLY is bound to
 * "1.0" as measured on Minkar's reference build (2026-12-14: it compiles under
 * -xversion=1.0). illumos (illumos-gate
 * f28739e5d85ee5bb8b160d6adf16cde9d5a4b7c4,
 * usr/src/lib/libdtrace/common/io.d.in, CDDL-1.0) and FreeBSD (release/14.2.0,
 * cddl/lib/libdtrace/io.d, CDDL-1.0) bind it, and the other ten flags they
 * define, to "1.1": they differ from the measurement.
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the D version the other flags, DTYPE_*
 * and fds are bound to ("1.0" here; fds could not be measured).
 */
inline int O_RDONLY = 0x00000000;
#pragma D binding "1.0" O_RDONLY
inline int O_WRONLY = 0x00000001;
#pragma D binding "1.0" O_WRONLY
inline int O_RDWR = 0x00000002;
#pragma D binding "1.0" O_RDWR
inline int O_ACCMODE = 0x00000003;
#pragma D binding "1.0" O_ACCMODE
inline int O_NONBLOCK = 0x00000004;
#pragma D binding "1.0" O_NONBLOCK
inline int O_APPEND = 0x00000008;
#pragma D binding "1.0" O_APPEND
inline int O_SHLOCK = 0x00000010;
#pragma D binding "1.0" O_SHLOCK
inline int O_EXLOCK = 0x00000020;
#pragma D binding "1.0" O_EXLOCK
inline int O_ASYNC = 0x00000040;
#pragma D binding "1.0" O_ASYNC
inline int O_SYNC = 0x00000080;
#pragma D binding "1.0" O_SYNC
inline int O_NOFOLLOW = 0x00000100;
#pragma D binding "1.0" O_NOFOLLOW
inline int O_CREAT = 0x00000200;
#pragma D binding "1.0" O_CREAT
inline int O_TRUNC = 0x00000400;
#pragma D binding "1.0" O_TRUNC
inline int O_EXCL = 0x00000800;
#pragma D binding "1.0" O_EXCL
inline int O_RESOLVE_BENEATH = 0x00001000;
#pragma D binding "1.0" O_RESOLVE_BENEATH
inline int O_EVTONLY = 0x00008000;
#pragma D binding "1.0" O_EVTONLY
inline int O_NOCTTY = 0x00020000;
#pragma D binding "1.0" O_NOCTTY
inline int O_DIRECTORY = 0x00100000;
#pragma D binding "1.0" O_DIRECTORY
inline int O_SYMLINK = 0x00200000;
#pragma D binding "1.0" O_SYMLINK
inline int O_NOFOLLOW_ANY = 0x20000000;
#pragma D binding "1.0" O_NOFOLLOW_ANY

/* descriptor types (bsd/sys/file_internal.h) */
inline int DTYPE_VNODE = 1;
#pragma D binding "1.0" DTYPE_VNODE
inline int DTYPE_SOCKET = 2;
#pragma D binding "1.0" DTYPE_SOCKET
inline int DTYPE_PSXSHM = 3;
#pragma D binding "1.0" DTYPE_PSXSHM
inline int DTYPE_PSXSEM = 4;
#pragma D binding "1.0" DTYPE_PSXSEM
inline int DTYPE_KQUEUE = 5;
#pragma D binding "1.0" DTYPE_KQUEUE
inline int DTYPE_PIPE = 6;
#pragma D binding "1.0" DTYPE_PIPE
inline int DTYPE_FSEVENTS = 7;
#pragma D binding "1.0" DTYPE_FSEVENTS

/*
 * The f_flag bits only the kernel sets, which are no open(2) flags:
 * FMARK, FDEFER, FWASLOCKED, FWASWRITTEN, FNOCACHE, FNORDAHEAD, FNODIRECT,
 * FENCRYPTED, FSINGLE_WRITER and FUNENCRYPTED (bsd/sys/fcntl.h).
 */
inline int MINKAR_FKERNEL = 0x168d7000;

/* The file views of a vnode, named as the struct buf ones above. */
translator fileinfo_t < struct vnode *V > {
	fi_name = (V == NULL || V->v_name == NULL) ? "<unknown>" :
	    stringof(V->v_name);
	fi_dirname = (V == NULL || V->v_parent == NULL ||
	    V->v_parent->v_name == NULL) ? "<unknown>" :
	    stringof(V->v_parent->v_name);
	fi_pathname = strjoin("??/",
	    strjoin((V == NULL || V->v_parent == NULL ||
	    V->v_parent->v_name == NULL) ? "<unknown>" :
	    stringof(V->v_parent->v_name),
	    strjoin("/", (V == NULL || V->v_name == NULL) ? "<unknown>" :
	    stringof(V->v_name))));
	fi_offset = -1;
	fi_fs = (V == NULL || V->v_mount == NULL) ? "<none>" :
	    stringof(V->v_mount->mnt_vfsstat.f_fstypename);
	fi_mount = (V == NULL || V->v_mount == NULL) ? "<none>" :
	    stringof(V->v_mount->mnt_vfsstat.f_mntonname);
	fi_oflags = 0;
};

/*
 * An open file. Only vnodes have names; any other descriptor (a socket, a
 * pipe, a kqueue...) and an unused descriptor read "<none>". The kernel
 * keeps the open flags as FREAD/FWRITE-based f_flag: fi_oflags turns them
 * back into open(2)'s O_* as <sys/fcntl.h>'s OFLAGS() does, without the
 * kernel's own bits.
 */
translator fileinfo_t < struct fileproc *F > {
	fi_name = (F == NULL) ? "<none>" :
	    (F->fp_glob->fg_ops->fo_type != DTYPE_VNODE) ? "<none>" :
	    xlate <fileinfo_t *> ((struct vnode *)F->fp_glob->fg_data)->fi_name;
	fi_dirname = (F == NULL) ? "<none>" :
	    (F->fp_glob->fg_ops->fo_type != DTYPE_VNODE) ? "<none>" :
	    xlate <fileinfo_t *> ((struct vnode *)F->fp_glob->fg_data)->fi_dirname;
	fi_pathname = (F == NULL) ? "<none>" :
	    (F->fp_glob->fg_ops->fo_type != DTYPE_VNODE) ? "<none>" :
	    xlate <fileinfo_t *> ((struct vnode *)F->fp_glob->fg_data)->fi_pathname;
	fi_offset = (F == NULL) ? -1 : F->fp_glob->fg_offset;
	fi_fs = (F == NULL) ? "<none>" :
	    (F->fp_glob->fg_ops->fo_type != DTYPE_VNODE) ? "<none>" :
	    xlate <fileinfo_t *> ((struct vnode *)F->fp_glob->fg_data)->fi_fs;
	fi_mount = (F == NULL) ? "<none>" :
	    (F->fp_glob->fg_ops->fo_type != DTYPE_VNODE) ? "<none>" :
	    xlate <fileinfo_t *> ((struct vnode *)F->fp_glob->fg_data)->fi_mount;
	fi_oflags = (F == NULL) ? 0 : ((F->fp_glob->fg_flag & 0x40000000 /* FEXEC */) ?
	    (F->fp_glob->fg_flag & ~O_ACCMODE) : (F->fp_glob->fg_flag - 1)) &
	    ~MINKAR_FKERNEL;
};

inline fileinfo_t fds[int fd] = xlate <fileinfo_t> (
    (fd >= 0 && fd < curproc->p_fd.fd_nfiles) ?
    curproc->p_fd.fd_ofiles[fd] : (struct fileproc *)NULL);
#pragma D attributes Stable/Stable/Common fds
#pragma D binding "1.0" fds
