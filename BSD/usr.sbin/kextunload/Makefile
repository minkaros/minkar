# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# kextunload: ours, through IOKit's OSKext functions, in /sbin as on macOS.

SUBDIR =
MK_WERROR = no
WARNS ?= 2
PROG =	kextunload
SRCS =	kextunload.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -I${MINKAR_SDKROOT}/usr/local/include
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework CoreFoundation -framework IOKit

# Signed with its entitlement; the image build puts it in the trust cache
# (Docs/ADR/0001-Kernel-Entitlements.md).
CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/sbin ${SYSROOT_DIR}/usr/share/man/man8
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/sbin/kextunload
	${CODESIGN} -f -s - -i org.minkar.kextunload \
	    --entitlements ${.CURDIR}/kextunload.entitlements ${SYSROOT_DIR}/sbin/kextunload
	install -C -m 0444 ${.CURDIR}/kextunload.8 ${SYSROOT_DIR}/usr/share/man/man8/

.include <bsd.prog.mk>
