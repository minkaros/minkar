# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Gate BC's keyboard, bckeys, and bcunlock, which opens the tests' user's
# keychain, in /usr/local/tests/bc.

SUBDIR =
DEST =	${SYSROOT_DIR}/usr/local/tests/bc
KEYS_FLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -Wno-incompatible-sysroot

all: install-keys

bcunlock: ${.CURDIR}/bcunlock.c
	${CC} ${KEYS_FLAGS} -I${ROOT_SOURCE_DIR}/Frameworks/Security/minkar -O2 -Wall -fuse-ld=${LD} -o ${.TARGET} ${.ALLSRC} \
	    -framework CoreFoundation

bckeys: ${.CURDIR}/bckeys.c
	${CC} ${KEYS_FLAGS} -O2 -Wall -fuse-ld=${LD} -framework ApplicationServices -framework CoreGraphics \
	    -framework CoreFoundation -o ${.TARGET} ${.ALLSRC}

install-keys: .PHONY bckeys bcunlock
	mkdir -p ${DEST}
	install -C -m 0755 bckeys ${DEST}/bckeys
	install -C -m 0755 bcunlock ${DEST}/bcunlock

CLEANFILES += bckeys bcunlock

.include <bsd.prog.mk>
