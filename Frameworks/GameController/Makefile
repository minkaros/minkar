# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# GameController.framework: game controllers. Minkar has no game
# controller driver: no controller is ever connected.

MK_WERROR = no
FRAMEWORK = GameController
FMWK_VERSION = A
# The versions VSCodium's load command records (~/vscodium-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 13.5.1
SRCS = GCController.m
HEADERS = GameController.h GCController.h GCExtendedGamepad.h GCHaptics.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
