# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# mount_apfs: ours, mounting APFS volumes with the apfs kext, in
# /sbin as on the reference platform.

SUBDIR =
MK_WERROR = no
WARNS ?= 3
PROG =	mount_apfs
SRCS =	mount_apfs.c
MAN =
LIBUTIL =	${ROOT_SOURCE_DIR}/BSD/lib/libutil
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -I${LIBUTIL}
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -L${ROOT_BINARY_DIR}${LIBUTIL} -lutil

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/sbin
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/sbin/mount_apfs

.include <bsd.prog.mk>
