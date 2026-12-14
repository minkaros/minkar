# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# kextstart: ends IOKit's wait for kextd at boot (see kextstart.c).

SUBDIR =
MK_WERROR = no	# the SDK headers warn under -Wsystem-headers
PROG =	kextstart
MAN =
BINDIR = /usr/libexec

CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD =	-framework IOKit -framework CoreFoundation

# Signed with the catalogue-management entitlement; the image build puts it
# in the trust cache (Docs/ADR/0001-Kernel-Entitlements.md).
CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}${BINDIR}
	install -m 0555 ${PROG} ${SYSROOT_DIR}${BINDIR}/
	${CODESIGN} -f -s - -i org.minkar.kextstart \
	    --entitlements ${.CURDIR}/kextstart.entitlements ${SYSROOT_DIR}${BINDIR}/${PROG}

.include <bsd.prog.mk>
