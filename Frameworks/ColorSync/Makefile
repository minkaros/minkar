# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ColorSync.framework: only a display's UUID so far (KeePassXC links it;
# 18 Dec 2026), from what CoreGraphics knows of the display.

MK_WERROR = no
FRAMEWORK = ColorSync
FMWK_VERSION = A
# KeePassXC 2.8.0 asks for 1.0.0 or later.
FMWK_COMPAT_VERSION = 1.0.0
SRCS = ColorSyncDevice.c ColorSyncProfile.c
HEADERS = ColorSync.h ColorSyncDevice.h ColorSyncProfile.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
# The headers say <ColorSync/...>: this directory, from its parent.
CFLAGS += -I${.CURDIR:H} -F${FMWKS}
LDFLAGS += -F${FMWKS} -framework CoreGraphics -framework CoreFoundation

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
