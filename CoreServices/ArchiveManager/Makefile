# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Archive Manager (Atlas, A10), in /System/Library/CoreServices/Applications
# as the reference keeps its archive utility.

SUBDIR =
APP =		ArchiveManager
APP_INSTALL_DIR = /System/Library/CoreServices/Applications
SRCS =		main.m AMAppDelegate.m AMExpander.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc -lcompression
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/ArchiveManagerHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/ArchiveManager.png

.include <minkar.app.mk>
