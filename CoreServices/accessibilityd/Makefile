# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# accessibilityd, the broker of accessibility between processes, its launchd
# job, and accessibilityctl, the administrator's tool (Docs/Atlas.md,
# "Accessibility between processes"). The messages are ApplicationServices'
# (AXWire.h).

SUBDIR = tests
MK_WERROR = no
WARNS ?= 2
MK_PIE = no
MK_DEBUG_FILES = no
PROG =	accessibilityd
SRCS =	accessibilityd.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-incompatible-sysroot -Wno-nullability-completeness \
	-I${ROOT_SOURCE_DIR}/Frameworks/ApplicationServices
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework Security -framework CoreFoundation -lbsm

CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py

all: to-sysroot

accessibilityctl: accessibilityctl.c accessibilityd.h
	${CC} ${CFLAGS} ${LDFLAGS} -o ${.TARGET} ${.CURDIR}/accessibilityctl.c \
	    -framework Security -framework CoreFoundation

to-sysroot: ${PROG} accessibilityctl
	mkdir -p ${SYSROOT_DIR}/usr/libexec ${SYSROOT_DIR}/usr/sbin \
	    ${SYSROOT_DIR}/System/Library/LaunchDaemons
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/usr/libexec/${PROG}
	${CODESIGN} -f -s - -i org.minkar.accessibilityd ${SYSROOT_DIR}/usr/libexec/${PROG}
	install -C -m 0500 -o 0 -g 0 accessibilityctl ${SYSROOT_DIR}/usr/sbin/accessibilityctl
	${CODESIGN} -f -s - -i org.minkar.accessibilityctl ${SYSROOT_DIR}/usr/sbin/accessibilityctl
	mkdir -p ${SYSROOT_DIR}/usr/share/man/man8
	install -C -m 0444 -o 0 -g 0 ${.CURDIR}/accessibilityctl.8 ${SYSROOT_DIR}/usr/share/man/man8/
	install -C -m 0644 -o 0 -g 0 ${.CURDIR}/org.minkar.accessibilityd.plist \
	    ${SYSROOT_DIR}/System/Library/LaunchDaemons/

CLEANFILES += accessibilityctl
CFLAGS += -O2
.include <bsd.prog.mk>
