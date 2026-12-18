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
 * mount_apfs: mount an APFS volume with the apfs kext (PureDarwin's,
 * Kernel/Extensions/apfs), read-write unless -o rdonly. The special file is
 * a volume's media as ApfsFileSystemDriver publishes it (diskNsM), or a
 * container's. The kext writes containers of 4096-byte blocks, unencrypted,
 * with one volume; it refuses the others.
 */

#include <sys/types.h>
#include <sys/mount.h>
#include <sys/param.h>

#include <err.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <mntopts.h>

/* The kext's mount argument (apfs_vfsops.c). */
struct apfs_mount_args {
	char *fspec;
};

static struct mntopt mopts[] = {
	MOPT_STDOPTS,
	MOPT_UPDATE,
	MOPT_FORCE,
	{ NULL, 0, 0, 0 }
};

static void
usage(void)
{
	fprintf(stderr, "usage: mount_apfs [-o options] special node\n");
	exit(1);
}

int
main(int argc, char *argv[])
{
	struct apfs_mount_args args;
	char node[MAXPATHLEN];
	int ch, mntflags = 0, altflags = 0;

	memset(&args, 0, sizeof(args));
	while ((ch = getopt(argc, argv, "o:")) != -1) {
		switch (ch) {
		case 'o':
			getmntopts(optarg, mopts, &mntflags, &altflags);
			break;
		default:
			usage();
		}
	}
	argc -= optind;
	argv += optind;
	if (argc != 2)
		usage();

	args.fspec = argv[0];
	if (realpath(argv[1], node) == NULL)
		err(1, "%s", argv[1]);
	if (mount("apfs", node, mntflags, &args) == -1) {
		if (errno == ENODEV || errno == EOPNOTSUPP)
			errx(1, "%s on %s: the apfs kext is not loaded",
			    args.fspec, node);
		if (errno == EINVAL)
			errx(1, "%s on %s: not an APFS volume, or one the apfs "
			    "kext does not support (encrypted, or of blocks "
			    "other than 4096 bytes)", args.fspec, node);
		err(1, "%s on %s", args.fspec, node);
	}
	return (0);
}
