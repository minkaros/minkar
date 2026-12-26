# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The Accessibility Agent: the window that asks the user before an
# application may control the others through accessibility, and its
# LaunchAgent.

SUBDIR =
APP =		AccessibilityAgent
APP_INSTALL_DIR = /System/Library/CoreServices
SRCS =		main.m
FRAMEWORKS =	AppKit Foundation Security
MK_WERROR =	no
# XPC's objects are libxpc's, not Objective-C objects ARC could manage.
CFLAGS +=	-fobjc-arc -DOS_OBJECT_USE_OBJC=0 -g -std=gnu17 -Wno-incompatible-sysroot \
		-Wno-nullability-completeness -I${.CURDIR:H} \
		-I${ROOT_SOURCE_DIR}/Frameworks/ApplicationServices
LDFLAGS +=	-lobjc -lbsm
RESOURCES =	${.CURDIR}/es.lproj

all: launchd-job

launchd-job: .PHONY
	mkdir -p ${SYSROOT_DIR}/System/Library/LaunchAgents
	install -C -m 0644 ${.CURDIR}/org.minkar.accessibilityagent.plist ${SYSROOT_DIR}/System/Library/LaunchAgents/

CFLAGS += -O2
.include <minkar.app.mk>
