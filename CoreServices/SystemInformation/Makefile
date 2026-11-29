# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# System Information (Atlas, A8), in /System/Applications/Utilities.

SUBDIR =
APP =		SystemInformation
APP_INSTALL_DIR = /System/Applications/Utilities
SRCS =		main.m SIAppDelegate.m SIWindowController.m SIReport.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/SystemInformationHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/SystemInformation.png

.include <minkar.app.mk>
