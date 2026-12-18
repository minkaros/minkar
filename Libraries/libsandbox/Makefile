# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# libsandbox.1: the functions of libsandbox the designated apps import
# (exports.txt), on Minkar's own sandbox: profiles are compiled with
# libsystem_sandbox's SBPL compiler (sbpl.c, built here too, not exported)
# into the form the kernel's MinkarSandbox policy enforces.

SUBDIR =
MK_WERROR = no
LIB = sandbox.1
SB_SRC = ${.CURDIR}/../Libsystem/libsystem_sandbox
.PATH: ${SB_SRC}
SRCS = libsandbox.c sbpl.c

CFLAGS = -Os --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -I${.CURDIR} -I${SB_SRC}
# The compatibility and current versions are Minkar's own: the tree's
# dyld does not compare compatibility versions.
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-install_name,/usr/lib/libsandbox.1.dylib \
	-Wl,-compatibility_version,1.0.0 -Wl,-current_version,1.0.0 \
	-Wl,-exported_symbols_list,${.CURDIR}/exports.txt

MK_MANCOMPRESS = no
MAN =

all: ${.OBJDIR}/libsandbox.1.dylib

${.OBJDIR}/libsandbox.1.dylib: lib${LIB}.a ${.CURDIR}/exports.txt ${.CURDIR}/Makefile
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
		-Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/usr/lib
	rsync -cL ${.TARGET} ${d}/usr/lib/
.endfor

.include <bsd.lib.mk>
