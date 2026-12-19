# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# CryptoTokenKit.framework: watching for cryptographic tokens (smart cards
# and the like). Minkar has no token drivers: no token is ever present.

MK_WERROR = no
FRAMEWORK = CryptoTokenKit
FMWK_VERSION = A
# The versions VSCodium's load command records (~/vscodium-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 0.0.0
FMWK_CURRENT_VERSION = 805.120.2
SRCS = TKTokenWatcher.m
HEADERS = CryptoTokenKit.h TKTokenWatcher.h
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
