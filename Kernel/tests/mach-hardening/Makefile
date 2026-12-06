# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# mach-hardening: the helper of minkar-tests' image/mach-hardening.sh (see
# mach-hardening.c), in /usr/local/tests. A file of the sysroot, so the
# image build signs it and puts it in the trust cache: it runs as a
# platform binary. Built in the CoreServices stage, after IOKit and
# SystemConfiguration.

SUBDIR =
MK_WERROR = no
WARNS ?= 2
MK_PIE = no
MK_DEBUG_FILES = no
PROG =	mach-hardening
SRCS =	mach-hardening.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-DPRIVATE -I${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/PrivateHeaders \
	-Wno-nullability-completeness -Wno-incompatible-sysroot -Wno-deprecated-declarations \
	-Wno-unguarded-availability-new
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework SystemConfiguration -framework IOKit -framework CoreFoundation

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/usr/local/tests
	install -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/usr/local/tests/mach-hardening

.include <bsd.prog.mk>
