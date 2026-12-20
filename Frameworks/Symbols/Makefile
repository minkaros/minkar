# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Symbols.framework: re-exports the Symbols Swift module's library
# (Libraries/swift/overlays/Symbols), built before it. Group
# cr/cyberduck-skim-swift, 19 Dec 2026 (IINA binds the module's symbols to
# the framework).

MK_WERROR = no
FRAMEWORK = Symbols
FMWK_VERSION = A
# No designated app's load command was read for its versions: the lowest.
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 1.0.0
SRCS = Symbols.c
HEADERS =
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
LDFLAGS += -L${MINKAR_SDKROOT}/usr/lib/swift \
	-Wl,-reexport_library,${MINKAR_SDKROOT}/usr/lib/swift/libswiftSymbols.dylib

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

CFLAGS += -O2
.include <minkar.framework.mk>
