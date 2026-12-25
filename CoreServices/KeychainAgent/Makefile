# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Keychain Agent: the window that asks for the login password when the
# user's keychain is locked (ADR 0009), and its LaunchAgent.

SUBDIR =
APP =		KeychainAgent
APP_INSTALL_DIR = /System/Library/CoreServices
SRCS =		main.m
FRAMEWORKS =	AppKit Foundation
MK_WERROR =	no
# XPC's objects are libxpc's, not Objective-C objects ARC could manage.
CFLAGS +=	-fobjc-arc -DOS_OBJECT_USE_OBJC=0 -g -std=gnu17 -Wno-incompatible-sysroot \
		-Wno-nullability-completeness -I${ROOT_SOURCE_DIR}/Frameworks/Security/minkar
LDFLAGS +=	-lobjc -lbsm
RESOURCES =	${.CURDIR}/es.lproj

all: launchd-job

launchd-job: .PHONY
	mkdir -p ${SYSROOT_DIR}/System/Library/LaunchAgents
	install -C -m 0644 ${.CURDIR}/org.minkar.keychainagent.plist ${SYSROOT_DIR}/System/Library/LaunchAgents/

CFLAGS += -O2
.include <minkar.app.mk>
