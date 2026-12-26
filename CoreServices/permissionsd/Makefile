# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# permissionsd, which keeps whether each app may show notifications and
# record from the microphone (ADR 0010), and its launchd job. The messages
# are in Permissions.h; the agent that asks the user is PermissionAgent.

SUBDIR =
MK_WERROR = no
WARNS ?= 2
MK_PIE = no
MK_DEBUG_FILES = no
PROG =	permissionsd
SRCS =	permissionsd.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework Security -framework CoreFoundation -lbsm

CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/usr/libexec ${SYSROOT_DIR}/System/Library/LaunchDaemons
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/usr/libexec/${PROG}
	${CODESIGN} -f -s - -i org.minkar.permissionsd ${SYSROOT_DIR}/usr/libexec/${PROG}
	install -C -m 0644 -o 0 -g 0 ${.CURDIR}/org.minkar.permissionsd.plist \
	    ${SYSROOT_DIR}/System/Library/LaunchDaemons/

CFLAGS += -O2
.include <bsd.prog.mk>
