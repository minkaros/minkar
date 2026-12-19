# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# PCSC.framework: the PC/SC interface to smart card readers (WinSCard).
# Minkar has no reader driver yet, so the resource manager, in the
# calling process, knows no reader (see winscard.c).

MK_WERROR = no
FRAMEWORK = PCSC
FMWK_VERSION = A
# KeePassXC 2.8.0 asks for 0.0.0 or later.
FMWK_COMPAT_VERSION = 1.0.0
SRCS = winscard.c
HEADERS = PCSC.h wintypes.h pcsclite.h winscard.h
SUBDIR =

# The headers say <PCSC/...>: this directory, from its parent.
CFLAGS += -I${.CURDIR:H}

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
