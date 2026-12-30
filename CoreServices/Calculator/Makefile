# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Calculator (Atlas, A9), in /System/Applications.

SUBDIR =
APP =		Calculator
APP_INSTALL_DIR = /System/Applications
SRCS =		main.m CLAppDelegate.m CLWindowController.m CLTapeController.m CLEngine.m \
		CLKey.m CLDisplayView.m BarToolbar.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
# The bar's height (BarToolbar), shared by Atlas's apps.
.PATH:		${.CURDIR}/../AppsCommon
CFLAGS +=	-I${.CURDIR}/../AppsCommon -fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
CFLAGS +=	-O2
LDFLAGS +=	-lobjc
RESOURCES =	${.CURDIR}/en.lproj ${.CURDIR}/es.lproj ${.CURDIR}/CalculatorHelp.help \
		${ROOT_SOURCE_DIR}/SystemLibrary/Icons/png/apps/Calculator.png

.include <minkar.app.mk>
