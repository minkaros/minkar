# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The Default Application Agent: the window that asks the user before an
# application becomes the default for web links or web pages
# (../DefaultAppRequest.h), and its LaunchAgent.

SUBDIR =
APP =		DefaultAppAgent
APP_INSTALL_DIR = /System/Library/CoreServices
SRCS =		main.m
FRAMEWORKS =	AppKit Foundation
MK_WERROR =	no
# XPC's objects are libxpc's, not Objective-C objects ARC could manage.
CFLAGS +=	-fobjc-arc -DOS_OBJECT_USE_OBJC=0 -g -std=gnu17 -Wno-incompatible-sysroot \
		-Wno-nullability-completeness -I${.CURDIR:H} \
		-F${MINKAR_SDKROOT}/System/Library/Frameworks/CoreServices.framework/Frameworks
LDFLAGS +=	-lobjc -lbsm -framework CoreServices
RESOURCES =	${.CURDIR}/es.lproj

all: launchd-job

launchd-job: .PHONY
	mkdir -p ${SYSROOT_DIR}/System/Library/LaunchAgents
	install -C -m 0644 ${.CURDIR}/org.minkar.defaultappagent.plist ${SYSROOT_DIR}/System/Library/LaunchAgents/

CFLAGS += -O2
.include <minkar.app.mk>
