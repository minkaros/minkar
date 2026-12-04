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
 */

#pragma D depends_on library darwin.d
#pragma D depends_on module mach_kernel
#pragma D depends_on provider io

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

typedef struct bufinfo {
	int		b_flags;	/* B_* flags */
	size_t		b_bcount;	/* number of bytes */
	caddr_t		b_addr;		/* buffer address */
	uint64_t	b_blkno;	/* physical block number */
	uint64_t	b_lblkno;	/* logical block number */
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
