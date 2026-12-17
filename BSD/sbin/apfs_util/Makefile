# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# apfs.util (PureDarwin's, Kernel/_PROVENANCE) and the apfs.fs bundle:
# diskarbitrationd probes APFS volumes with apfs.util (name, UUID) and
# finds mount_apfs through the bundle.

SUBDIR =
MK_WERROR = no
WARNS ?= 3
PROG =	apfs.util
SRCS =	apfs.util.c
MAN =
FSB =	/System/Library/Filesystems/apfs.fs
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-address-of-packed-member \
	-Wno-nullability-completeness -Wno-deprecated-declarations
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}${FSB}/Contents/Resources
	install -C -m 0444 ${.CURDIR}/Info.plist ${SYSROOT_DIR}${FSB}/Contents/Info.plist
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}${FSB}/Contents/Resources/
.for t in mount_apfs
	ln -sfn ../../../../../../sbin/${t} ${SYSROOT_DIR}${FSB}/Contents/Resources/${t}
.endfor

.include <bsd.prog.mk>
