# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Gate BC's watcher and runner, in /usr/local/tests/bc.

SUBDIR =
DEST =	${SYSROOT_DIR}/usr/local/tests/bc
WATCH_FLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -Wno-incompatible-sysroot

all: install-bc

bcwatch: ${.CURDIR}/bcwatch.c
	${CC} ${WATCH_FLAGS} -O2 -Wall -fuse-ld=${LD} -o ${.TARGET} ${.ALLSRC}

bccatch: ${.CURDIR}/bccatch.c
	${CC} ${WATCH_FLAGS} -O2 -Wall -fuse-ld=${LD} -o ${.TARGET} ${.ALLSRC}

install-bc: .PHONY bcwatch bccatch
	mkdir -p ${DEST}
	rm -f ${DEST}/bcprobe.dylib
	install -C -m 0755 bcwatch ${DEST}/bcwatch
	install -C -m 0755 bccatch ${DEST}/bccatch
	install -C -m 0755 ${.CURDIR}/../bc-run.sh ${DEST}/bc-run.sh
	install -C -m 0755 ${.CURDIR}/../bc-session.sh ${DEST}/bc-session.sh
	install -C -m 0644 ${.CURDIR}/../bc-lines.py ${DEST}/bc-lines.py
	install -C -m 0644 ${.CURDIR}/../bc.pdf ${DEST}/bc.pdf

CLEANFILES += bcwatch bccatch

.include <bsd.prog.mk>
