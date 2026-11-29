# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Disks (Atlas, A7), in /System/Applications/Utilities.

SUBDIR =
APP =		Disks
APP_INSTALL_DIR = /System/Applications/Utilities
SRCS =		main.m DKAppDelegate.m DKWindowController.m DKDisk.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/DisksHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/Disks.png

.include <minkar.app.mk>
