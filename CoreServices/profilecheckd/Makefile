# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# profilecheckd, the provisioning profile service (Docs/ProvisioningProfiles.md).

SUBDIR = tests
MK_WERROR = no
WARNS ?= 2
MK_PIE = no
MK_DEBUG_FILES = no
PROG =	profilecheckd
SRCS =	profilecheckd.c check.c match.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-incompatible-sysroot -Wno-nullability-completeness \
	-I${ROOT_SOURCE_DIR}/Kernel/Extensions/MinkarCodeIntegrity
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework Security -framework CoreFoundation

CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/usr/libexec
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/usr/libexec/${PROG}
	${CODESIGN} -f -s - -i org.minkar.profilecheckd \
	    --entitlements ${.CURDIR}/profilecheckd.entitlements ${SYSROOT_DIR}/usr/libexec/${PROG}

CFLAGS += -O2
.include <bsd.prog.mk>
