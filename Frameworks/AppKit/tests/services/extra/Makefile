# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ServicesTestExtra: the provider's program with another Info.plist, the
# service bundle a test of NSUpdateDynamicServices adds to
# ~/Library/Services (services-test.sh).

SUBDIR =
.PATH:		${.CURDIR}/../provider
APP =		ServicesTestExtra
APP_INSTALL_DIR = /usr/local/tests/services
SRCS =		main.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc

.include <minkar.app.mk>
