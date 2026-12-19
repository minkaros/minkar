# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# SafariServices.framework: SFSafariApplication and SFSafariExtensionHandler.
# Minkar has no Safari: see SafariServices.h.

MK_WERROR = no
FRAMEWORK = SafariServices
FMWK_VERSION = A
# The versions the app's load command records (~/iina-utm-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 535.0.0
FMWK_CURRENT_VERSION = 624.2.5
SRCS = SafariServices.m
HEADERS = SafariServices.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS}
LDFLAGS += -F${FMWKS} -framework Foundation -lobjc
CFLAGS += -fobjc-arc -fblocks

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

CFLAGS += -O2
.include <minkar.framework.mk>
