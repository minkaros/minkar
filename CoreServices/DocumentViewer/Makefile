# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Document Viewer (Atlas, A6b), in /System/Applications.

SUBDIR =
APP =		DocumentViewer
APP_INSTALL_DIR = /System/Applications
SRCS =		main.m DVAppDelegate.m DVDocument.m DVWindowController.m
FRAMEWORKS =	Cocoa PDFKit
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/DocumentViewerHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/DocumentViewer.png

.include <minkar.app.mk>
