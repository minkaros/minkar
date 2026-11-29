# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Image Viewer (Atlas, A6a), in /System/Applications.

SUBDIR =
APP =		ImageViewer
APP_INSTALL_DIR = /System/Applications
SRCS =		main.m IVAppDelegate.m IVDocument.m IVWindowController.m IVImageView.m \
		IVInspector.m IVSlideshow.m
FRAMEWORKS =	Cocoa ImageIO
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/ImageViewerHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/ImageViewer.png

.include <minkar.app.mk>
