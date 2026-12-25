# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ScriptingBridge.framework: controlling other applications through their
# scripting dictionaries (SBApplication, SBObject, SBElementArray). VLC's
# and UTM's interfaces link it. Applications are found, started and
# activated through LaunchServices; Apple events to them are not sent, as
# Minkar has no permission for one process to send them to another
# (SBObject.m): noisy stubs.

MK_WERROR = no
FRAMEWORK = ScriptingBridge
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = SBObject.m SBElementArray.m SBApplication.m
# SBPrivate.h is the classes' own, not installed.
HEADERS = ScriptingBridge.h SBObject.h SBElementArray.h SBApplication.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc \
	-F${FMWKS}/CoreServices.framework/Frameworks
LDFLAGS += -F${FMWKS} -framework Foundation -framework CoreServices -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
