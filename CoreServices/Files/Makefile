# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Files, the file manager (Atlas.md, K1): windows that browse the file
# system with a sidebar, icon, list and column views, navigation and opening.
# loginwindow starts it (SessionApplications).

SUBDIR =
APP =		Files
APP_INSTALL_DIR = /System/Library/CoreServices
SRCS =		main.m FilesOperations.m FilesDesktop.m FilesItem.m FilesIcons.m FilesBrowserView.m FilesColumnView.m FilesSidebarView.m \
		FilesWindowController.m FilesInfoWindow.m FilesSegmentedControl.m FilesCommands.m FilesPathBar.m FilesPreferences.m FilesFind.m FilesRename.m
FRAMEWORKS =	Cocoa CoreServices CoreGraphics ApplicationServices
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot \
		-Wno-nullability-completeness
LDFLAGS +=	-lobjc
# The Spanish texts (the English ones are the keys), and the icon
# (CFBundleIconFile), from the Faience icon theme (GPL-3; its source is
# in SystemLibrary/Icons).
RESOURCES =	${.CURDIR}/es.lproj ${.CURDIR}/Files.png

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.app.mk>
