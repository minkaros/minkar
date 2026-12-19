# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# PIP.framework (private): PIPViewController's name and noisy stubs (see
# PIP.h). Installed in /System/Library/PrivateFrameworks, as the reference's.

MK_WERROR = no
FRAMEWORK = PIP
FMWK_INSTALL_DIR = /System/Library/PrivateFrameworks
FMWK_VERSION = A
# The versions the app's load command records (~/iina-utm-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 160.2.2
SRCS = PIP.m
HEADERS = PIP.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS}
LDFLAGS += -F${FMWKS} -framework AppKit -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${SYSROOT_DIR}${FMWK_INSTALL_DIR}
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}${FMWK_INSTALL_DIR}

CFLAGS += -O2
.include <minkar.framework.mk>
