# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ax-client, the client of the accessibility tests, in
# /usr/local/tests/accessibility: signed (ad hoc) as org.minkar.tests.ax-client,
# and a copy signed as another code (ax-client-other), which must not
# inherit the permission granted to the first. With the script.

MK_WERROR = no
WARNS ?= 2
MK_PIE = no
MK_DEBUG_FILES = no
PROG =	ax-client
SRCS =	main.c
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}
LDADD += -framework ApplicationServices -framework CoreFoundation

CODESIGN = python3 -B ${ROOT_SOURCE_DIR}/Developer/codesign/codesign.py
TESTS_DIR = ${SYSROOT_DIR}/usr/local/tests/accessibility

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${TESTS_DIR}
	install -m 0555 ${PROG} ${TESTS_DIR}/ax-client
	${CODESIGN} -f -s - -i org.minkar.tests.ax-client ${TESTS_DIR}/ax-client
	install -m 0555 ${PROG} ${TESTS_DIR}/ax-client-other
	${CODESIGN} -f -s - -i org.minkar.tests.ax-client-other ${TESTS_DIR}/ax-client-other
	install -m 0555 ${.CURDIR}/../ax-test.sh ${TESTS_DIR}/ax-test.sh

CFLAGS += -O2
.include <bsd.prog.mk>
