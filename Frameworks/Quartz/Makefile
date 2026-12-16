# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Quartz.framework: an umbrella that re-exports QuickLook.framework (the
# requests generators answer), QuickLookUI.framework (the preview panel,
# which was here until 16 Dec 2026), QuartzCore.framework and
# PDFKit.framework. It has no code of its own.

MK_WERROR = no
FRAMEWORK = Quartz
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = Quartz.c
HEADERS = Quartz.h QuickLook.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
LDFLAGS += -F${FMWKS} \
	-Wl,-reexport_framework,QuickLook -Wl,-reexport_framework,QuickLookUI \
	-Wl,-reexport_framework,QuartzCore -Wl,-reexport_framework,PDFKit

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
