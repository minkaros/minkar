# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ifconfig: show and configure network interfaces (architecture plan, Phase 2).

SUBDIR =

PROG =	ifconfig
SRCS =	ifconfig.c
MAN =

CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wall -Wextra -Wno-nullability-completeness
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/sbin
	rsync -cL ${PROG} ${SYSROOT_DIR}/sbin/

.include <bsd.prog.mk>
