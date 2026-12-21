# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# JavaRuntimeSupport.framework: the JRSUI native controls a Java runtime's
# look and feel draws (JRSUIControl.h), in AppKit's control style. Group
# cr/cyberduck-skim-swift, 19 Dec 2026 (Cyberduck's Java runtime links it).

MK_WERROR = no
FRAMEWORK = JavaRuntimeSupport
FMWK_VERSION = A
# No designated app's load command was read for its versions: the lowest.
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 1.0.0
SRCS = JRSUIControl.m
HEADERS = JavaRuntimeSupport.h JRSUIConstants.h JRSUIControl.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc -fblocks
LDFLAGS += -F${FMWKS} -framework AppKit -framework Foundation -framework CoreGraphics \
	-framework CoreFoundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

CFLAGS += -O2
.include <minkar.framework.mk>
