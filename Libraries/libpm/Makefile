# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# libpmenergy and libpmsample: two libraries that define nothing. Electron's
# crash reporting helper (in VSCodium, a designated app) links both and
# uses none of their symbols, so it only needs them to exist. The
# compatibility (1.0.0) and current (2.0.0) versions are the ones the
# app's load commands record (19 Dec 2026, group cr/vscodium-libs).

SUBDIR =
MK_MANCOMPRESS = no
MAN =
LIBS = pmenergy pmsample

LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-compatibility_version,1.0.0 -Wl,-current_version,2.0.0

all: ${LIBS:S/^/${.OBJDIR}\/lib/:S/$/.dylib/}

${.OBJDIR}/empty.c:
	echo '/* Nothing: the library only has to exist. */' > ${.TARGET}

.for l in ${LIBS}
${.OBJDIR}/lib${l}.dylib: ${.OBJDIR}/empty.c ${.CURDIR}/Makefile
	${CC} -Os -fuse-ld=${LD} -dynamiclib -o ${.TARGET} ${.OBJDIR}/empty.c \
		-Wl,-install_name,/usr/lib/lib${l}.dylib ${LDFLAGS}
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/usr/lib
	rsync -c ${.TARGET} ${d}/usr/lib/
.endfor
.endfor

CLEANFILES += empty.c ${LIBS:S/^/lib/:S/$/.dylib/}

.include <bsd.prog.mk>
