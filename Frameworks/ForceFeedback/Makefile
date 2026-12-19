# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ForceFeedback.framework: force feedback devices. Minkar has no force
# feedback plug-in for any device: no device supports force feedback, so
# none can be opened.

MK_WERROR = no
FRAMEWORK = ForceFeedback
FMWK_VERSION = A
# The versions VSCodium's load command records (~/vscodium-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 1.0.2
SRCS = ForceFeedback.c
HEADERS = ForceFeedback.h ForceFeedbackConstants.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} 
LDFLAGS += -F${FMWKS} -framework CoreFoundation

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
