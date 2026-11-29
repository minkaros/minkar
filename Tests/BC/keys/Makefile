# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Gate BC's keyboard, bckeys, in /usr/local/tests/bc.

SUBDIR =
DEST =	${SYSROOT_DIR}/usr/local/tests/bc
KEYS_FLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -Wno-incompatible-sysroot

all: install-keys

bckeys: ${.CURDIR}/bckeys.c
	${CC} ${KEYS_FLAGS} -O2 -Wall -fuse-ld=${LD} -framework ApplicationServices -framework CoreGraphics \
	    -framework CoreFoundation -o ${.TARGET} ${.ALLSRC}

install-keys: .PHONY bckeys
	mkdir -p ${DEST}
	install -C -m 0755 bckeys ${DEST}/bckeys

CLEANFILES += bckeys

.include <bsd.prog.mk>
