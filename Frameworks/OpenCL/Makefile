# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# OpenCL.framework, empty (decided 16 Dec 2026): it exists so that what
# links it loads (LibreOffice's libclewlo, which imports nothing from it
# and looks the functions up at run time). No functions and no headers
# yet: a first step. A real OpenCL follows (compatibility means the
# functionality apps expect), its implementation still to be decided.

MK_WERROR = no
FRAMEWORK = OpenCL
FMWK_VERSION = A
# The versions libclewlo's load command records, 1.0.0 and 1.0.0.
FMWK_COMPAT_VERSION = 1.0.0
SRCS = OpenCL.c
SUBDIR =

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
