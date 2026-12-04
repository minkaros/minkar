# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# md5 and the SHA digests (original, BSD-2: md5.c), on our libmd; shasum
# is the same program.

SUBDIR =
MK_WERROR = no
MAN =
PROG =	md5
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -I${ROOT_SOURCE_DIR}/BSD/lib/libmd \
	-I${ROOT_SOURCE_DIR}/BSD/lib/libbsdcompat/include -include bsdcompat.h
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} -fuse-ld=${LD}
LDADD += -L${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/BSD/lib/libmd -lmd \
	-L${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/BSD/lib/libbsdcompat -lbsdcompat

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/sbin ${SYSROOT_DIR}/usr/bin
	install -C -m 0555 ${PROG} ${SYSROOT_DIR}/sbin/
	# FreeBSD's sha1, sha256... names are left out: the reference system has
	# shasum (maintainer, 4 Dec 2026).
	ln -f ${SYSROOT_DIR}/sbin/md5 ${SYSROOT_DIR}/usr/bin/shasum

.include <bsd.prog.mk>
