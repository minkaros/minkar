# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# UserNotifications.framework: the app's user notifications (requests, triggers, the delegate), delivered through NSUserNotificationCenter.

MK_WERROR = no
FRAMEWORK = UserNotifications
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = UserNotifications.m
HEADERS = UserNotifications.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc \
	-I${.CURDIR:H}/Foundation/NSUserNotification -I${ROOT_SOURCE_DIR}/CoreServices/permissionsd
LDFLAGS += -F${FMWKS} -framework Foundation -framework CoreFoundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.framework.mk>
