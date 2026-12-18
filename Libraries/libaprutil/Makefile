# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# libaprutil-1.0: the part of APR-util's interface the designated apps
# import (base64, apr_base64.h), written for Minkar from APR-util's
# public documentation; no APR code is in the tree. Only the functions
# the apps' binaries import are exported (exports.txt).

SUBDIR =
MK_WERROR = no
LIB = aprutil-1.0
SRCS = apr_base64.c

CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-I${.CURDIR} -Wall -Wextra
# The compatibility and current versions are Minkar's own: the tree's
# dyld does not compare compatibility versions.
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-install_name,/usr/lib/libaprutil-1.0.dylib \
	-Wl,-compatibility_version,4.0.0 -Wl,-current_version,4.0.0 \
	-Wl,-exported_symbols_list,${.CURDIR}/exports.txt

MK_MANCOMPRESS = no
MAN =

all: ${.OBJDIR}/libaprutil-1.0.dylib

${.OBJDIR}/libaprutil-1.0.dylib: lib${LIB}.a ${.CURDIR}/exports.txt ${.CURDIR}/Makefile
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
		-Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/usr/lib
	rsync -cL ${.TARGET} ${d}/usr/lib/
.endfor

.include <bsd.lib.mk>
