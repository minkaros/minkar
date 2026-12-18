# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Carbon.framework: CoreServices and ApplicationServices re-exported, and the parts of the classic toolbox still in use.

MK_WERROR = no
FRAMEWORK = Carbon
FMWK_VERSION = A
# The compatibility version is the highest a designated app's binary asks
# for (iTerm2 3.7.8 and VLC 3.0.24: 2.0.0; read from their load commands
# with otool -L on 16 Dec 2026). The current version stays as it was: it
# has no source yet.
FMWK_COMPAT_VERSION = 2.0.0
FMWK_CURRENT_VERSION = 1.0.0
SRCS = HIToolbox.c HIShape.c HITheme.c HIThemeMenu.c TextInputSources.c CarbonEvents.c
HEADERS = Carbon.h HIToolbox.h HIShape.h HITheme.h MacWindows.h Events.h TextInputSources.h CarbonEvents.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
# SkyLight: the hot keys are registered with the window server.
PFMWKS = ${MINKAR_SDKROOT}/System/Library/PrivateFrameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -F${PFMWKS} -I${MINKAR_SDKROOT}/usr/include/pixman-1
LDFLAGS += -F${FMWKS} -F${PFMWKS} -Wl,-reexport_framework,CoreServices -Wl,-reexport_framework,ApplicationServices -framework CoreFoundation -framework CoreGraphics -framework CoreText -framework SkyLight -lobjc -lpixman-1

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.framework.mk>
