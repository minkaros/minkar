# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# AXTestProvider, the app the accessibility tests observe (ax-test.sh), in
# /usr/local/tests/accessibility.

SUBDIR =
APP =		AXTestProvider
APP_INSTALL_DIR = /usr/local/tests/accessibility
SRCS =		main.m
FRAMEWORKS =	Cocoa ApplicationServices
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc

.include <minkar.app.mk>
