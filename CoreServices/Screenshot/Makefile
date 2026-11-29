# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Screenshot (Atlas, A5), in /System/Applications/Utilities.

SUBDIR =
APP =		Screenshot
APP_INSTALL_DIR = /System/Applications/Utilities
SRCS =		main.m SSAppDelegate.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/ScreenshotHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/Screenshot.png

.include <minkar.app.mk>
