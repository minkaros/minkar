/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The io provider's arguments: bufinfo_t, devinfo_t and fileinfo_t, and
 * the translators that fill them from the kernel's struct buf, with the
 * buffer flags (B_*) and open flags (O_*) scripts compare with.
 *
 * Written for Minkar in a clean room, from the kernel's structures (its
 * own headers) and what D scripts get from the library it replaces:
 * every name, value, type, member offset and size, measured one by one.
 */

#pragma D depends_on library darwin.d

/* The b_flags of struct buf. */
inline int B_WRITE = 0x0;
inline int B_READ = 0x1;
inline int B_ASYNC = 0x2;
inline int B_NOCACHE = 0x4;
inline int B_DELWRI = 0x8;
inline int B_LOCKED = 0x10;
inline int B_PHYS = 0x20;
inline int B_CLUSTER = 0x40;
inline int B_PAGEIO = 0x80;
inline int B_META = 0x100;
inline int B_RAW = 0x200;
inline int B_FUA = 0x400;
inline int B_PASSIVE = 0x800;

/* The flags of open(2), as fi_oflags has them. */
inline int O_RDONLY = 0x0;
inline int O_WRONLY = 0x1;
inline int O_RDWR = 0x2;
inline int O_ACCMODE = 0x3;
inline int O_NONBLOCK = 0x4;
inline int O_APPEND = 0x8;
inline int O_SHLOCK = 0x10;
inline int O_EXLOCK = 0x20;
inline int O_ASYNC = 0x40;
inline int O_SYNC = 0x80;
inline int O_NOFOLLOW = 0x100;
inline int O_CREAT = 0x200;
inline int O_TRUNC = 0x400;
inline int O_EXCL = 0x800;
inline int O_EVTONLY = 0x8000;
inline int O_NOCTTY = 0x20000;
inline int O_DIRECTORY = 0x100000;
inline int O_SYMLINK = 0x200000;

typedef long long offset_t;

typedef struct bufinfo {
	int		b_flags;	/* B_* */
	size_t		b_bcount;	/* bytes asked for */
	caddr_t		b_addr;		/* the data */
	uint64_t	b_lblkno;	/* block in the file */
	uint64_t	b_blkno;	/* block on the device */
	size_t		b_resid;	/* bytes not transferred */
	size_t		b_bufsize;
	caddr_t		b_iodone;	/* completion routine */
	int		b_error;
	dev_t		b_edev;		/* the device */
} bufinfo_t;

typedef struct devinfo {
	int		dev_major;
	int		dev_minor;
	int		dev_instance;
	string		dev_name;
	string		dev_statname;
	string		dev_pathname;
} devinfo_t;

typedef struct fileinfo {
	string		fi_name;
	string		fi_dirname;
	string		fi_pathname;
	offset_t	fi_offset;
	string		fi_fs;
	string		fi_mount;
	int		fi_oflags;
} fileinfo_t;

translator bufinfo_t < struct buf *B > {
	b_flags = B->b_flags;
	b_bcount = B->b_bcount;
	b_addr = (caddr_t)B->b_datap;
	b_lblkno = B->b_lblkno;
	b_blkno = B->b_blkno;
	b_resid = B->b_resid;
	b_bufsize = B->b_bufsize;
	b_iodone = (caddr_t)B->b_iodone;
	b_error = B->b_error;
	b_edev = B->b_dev;
};

translator devinfo_t < struct buf *B > {
	dev_major = getmajor(B->b_dev);
	dev_minor = getminor(B->b_dev);
	dev_instance = getminor(B->b_dev);
	dev_name = "??";
	dev_statname = "??";
	dev_pathname = "??";
};

translator fileinfo_t < struct buf *B > {
	fi_name = B->b_vp->v_name == NULL ? "<unknown>" :
	    stringof(B->b_vp->v_name);
	fi_dirname = B->b_vp->v_parent == NULL ? "<unknown>" :
	    B->b_vp->v_parent->v_name == NULL ? "<unknown>" :
	    stringof(B->b_vp->v_parent->v_name);
	fi_pathname = "??";
	fi_offset = B->b_lblkno;
	fi_fs = B->b_vp->v_mount == NULL ? "<unknown>" :
	    stringof(B->b_vp->v_mount->mnt_vfsstat.f_fstypename);
	fi_mount = B->b_vp->v_mount == NULL ? "<unknown>" :
	    stringof(B->b_vp->v_mount->mnt_vfsstat.f_mntonname);
	fi_oflags = 0;
};
