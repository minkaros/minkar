# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# keychaind, the users' keychains (ADR 0009), and its launchd job. The
# messages, and how an item is kept, are Security's (KeychainItem.h).
# tests/store-test.c runs on the host.

SUBDIR =
MK_WERROR = no
WARNS ?= 2
MK_PIE = no
MK_DEBUG_FILES = no
PROG =	keychaind
SRCS =	keychaind.c store.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-incompatible-sysroot -Wno-nullability-completeness \
	-I${ROOT_SOURCE_DIR}/Frameworks/Security/minkar \
	-F${MINKAR_SDKROOT}/System/Library/Frameworks/OpenDirectory.framework/Frameworks
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework Security -framework CoreFoundation -framework OpenDirectory \
	-lbsm -lcrypto

CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/usr/libexec ${SYSROOT_DIR}/System/Library/LaunchDaemons
	install -C -m 0555 -o 0 -g 0 ${PROG} ${SYSROOT_DIR}/usr/libexec/${PROG}
	${CODESIGN} -f -s - -i org.minkar.keychaind ${SYSROOT_DIR}/usr/libexec/${PROG}
	install -C -m 0644 -o 0 -g 0 ${.CURDIR}/org.minkar.keychaind.plist \
	    ${SYSROOT_DIR}/System/Library/LaunchDaemons/

CFLAGS += -O2
.include <bsd.prog.mk>
