# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Darwin 25's headers for the userland components already moved to Darwin 25
# (stage 3, block 1: each built against its own Darwin, while the SDK keeps
# Darwin 19's for the rest, until Libc moves). In order:
#   SDK25: those components' headers (D25_HEADERS below);
#   libsystem_kernel's MIG user headers and xnu's assembler macros
#     (EXTERNAL_HEADERS/architecture), both Darwin 25's;
#   what the kernel's build installs (KERNEL_SDKROOT): xnu's userland headers,
#     and its System.framework for <System/...> (only that framework: the
#     kernel root's IOKit.framework is the kernel's side).
# Then each Makefile's own, and the SDK's.
SDK25 =			${ROOT_BINARY_DIR}/Libraries/sdk25
LIBSYSTEM_KERNEL_OBJ =	${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_kernel
D25_CFLAGS =		-F${SDK25}/System/Library/Frameworks \
	-I${SDK25}/usr/local/include -I${SDK25}/usr/include \
	-I${LIBSYSTEM_KERNEL_OBJ}/mig_hdr/local/include \
	-I${LIBSYSTEM_KERNEL_OBJ}/mig_hdr/include \
	-I${LIBSYSTEM_KERNEL_OBJ}/xnu-external \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${KERNEL_SDKROOT}/usr/local/include -I${KERNEL_SDKROOT}/usr/include

# The headers of the components already on Darwin 25, all of them whichever
# builds first (libplatform's include libpthread's and the other way round),
# copied by content into SDK25 before a component's objects build (headers
# only); and what libsyscall installs of its own (os/), as Darwin 25's does.
LIBSYSTEM_SRC =		${ROOT_SOURCE_DIR}/Libraries/Libsystem
D25_HEADERS =		${LIBSYSTEM_SRC}/libsystem_platform/include:usr/include \
	${LIBSYSTEM_SRC}/libsystem_platform/private:usr/local/include \
	${LIBSYSTEM_SRC}/libsystem_pthread/include:usr/include \
	${LIBSYSTEM_SRC}/libsystem_pthread/private:usr/local/include \
	${LIBSYSTEM_SRC}/libsystem_malloc/include:usr/include \
	${LIBSYSTEM_SRC}/libsystem_malloc/private:usr/local/include \
	${LIBSYSTEM_SRC}/libdispatch/dispatch:usr/include/dispatch \
	${LIBSYSTEM_SRC}/libdispatch/os:usr/include/os \
	${LIBSYSTEM_SRC}/libdispatch/private:usr/local/include/dispatch \
	${XNU_SOURCE_DIR}/libsyscall/os:usr/local/include/os \
	${LIBSYSTEM_SRC}/libsystem_c/collections/PublicHeader:usr/include/os
# Libsystem's own <os/alloc_once_private.h>: the keys of os_alloc_once, which
# libplatform's <os/alloc_once_impl.h> leaves to it (Libsystem-1356's file).
D25_ALLOC_ONCE =	${LIBSYSTEM_SRC}/alloc_once_private.h
${SDK25}/.stamp-${.CURDIR:T}: .PHONY
	mkdir -p ${SDK25}/usr/include ${SDK25}/System/Library/Frameworks/System.framework
	ln -sfn ${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	    ${SDK25}/System/Library/Frameworks/System.framework/PrivateHeaders
.for pair in ${D25_HEADERS}
	mkdir -p ${SDK25}/${pair:C/^[^:]*://}
	rsync -rc --include='*/' --include='*.h' --exclude='*' \
	    ${pair:C/:.*$//}/ ${SDK25}/${pair:C/^[^:]*://}/
.endfor
	mkdir -p ${SDK25}/usr/local/include/os
	rsync -c ${D25_ALLOC_ONCE} ${SDK25}/usr/local/include/os/
