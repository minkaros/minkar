# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# kextload: ours, through IOKit's OSKext functions, in /sbin as on macOS.

SUBDIR =
MK_WERROR = no
WARNS ?= 2
PROG =	kextload
SRCS =	kextload.c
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
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/sbin/kextload
	${CODESIGN} -f -s - -i org.minkar.kextload \
	    --entitlements ${.CURDIR}/kextload.entitlements ${SYSROOT_DIR}/sbin/kextload
	install -C -m 0444 ${.CURDIR}/kextload.8 ${SYSROOT_DIR}/usr/share/man/man8/

.include <bsd.prog.mk>
