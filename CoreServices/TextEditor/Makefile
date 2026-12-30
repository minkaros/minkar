# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Text Editor, Atlas's text editor: plain text documents in windows, opened
# from Files or `open` through LaunchServices (it declares plain text).
# Installed as /System/Applications/TextEditor.app.

SUBDIR =
APP =		TextEditor
APP_INSTALL_DIR = /System/Applications
SRCS =		main.m EditorDocumentWindow.m EditorFormatBar.m EditorTabBar.m BarToolbar.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
# The bar's height (BarToolbar), shared by Atlas's apps.
.PATH:		${.CURDIR}/../AppsCommon
CFLAGS +=	-I${.CURDIR}/../AppsCommon -fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc
# The Spanish texts (the English ones are the keys).
# The icon (CFBundleIconFile), from the Faience icon theme (GPL-3;
# its source is in SystemLibrary/Icons).
RESOURCES =	${.CURDIR}/es.lproj ${.CURDIR}/TextEditor.png

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.app.mk>
