# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# libsystem_collections: os_map and os_set (<os/collections.h>), from
# Libc-1752 (Darwin 25), in ../libsystem_c/collections. Libnotify-348 uses
# them. Its public headers go into the SDK with the other Darwin 25
# headers (darwin25.mk, D25_HEADERS).

SUBDIR =
MK_WERROR = no
LIB = system_collections
COLLECTIONS = ${.CURDIR:H}/libsystem_c/collections
.PATH: ${COLLECTIONS}/Source
SRCS = collections_map.c collections_set.c

.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"
CFLAGS = -Os --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-nullability-completeness -I${COLLECTIONS}/Source ${D25_CFLAGS}

LDFLAGS = --target=${CpuArch}-apple-darwin -Wl,-syslibroot,${MINKAR_SDKROOT} \
	-mmacos-version-min=${MACOS_VERSION_MIN} -nostdlib -nodefaultlibs \
	-Wl,-current_version,1752.120.2 -Wl,-compatibility_version,1.0.0 \
	-umbrella System \
	-Wl,-install_name,/usr/lib/system/libsystem_collections.dylib \
	-L${MINKAR_SDKROOT}/usr/lib/system -lsystem_c -lsystem_malloc \
	-lsystem_platform -lsystem_kernel -lsystem_blocks -ldyld

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

${SRCS:R:S/$/.o/}: ${SDK25}/.stamp-${.CURDIR:T}
.include <bsd.lib.mk>
