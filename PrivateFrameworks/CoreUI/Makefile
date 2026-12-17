# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# CoreUI.framework, in /System/Library/PrivateFrameworks, empty (16 Dec
# 2026): LibreOffice's libvclplug_osxlo links it and imports nothing from
# it. Built in the Frameworks stage. Nothing goes in the SDK.

MK_WERROR = no
FRAMEWORK = CoreUI
FMWK_INSTALL_DIR = /System/Library/PrivateFrameworks
FMWK_VERSION = A
# The versions libvclplug_osxlo's load command records.
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 1011.4.0
SRCS = CoreUI.c
SUBDIR =

fmwk-install-hook:
	mkdir -p ${SYSROOT_DIR}${FMWK_INSTALL_DIR}
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}${FMWK_INSTALL_DIR}

.include <minkar.framework.mk>
