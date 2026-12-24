# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ServicesTestProvider, the provider of Services' tests, in
# /usr/local/tests/services (services-test.sh installs it).

SUBDIR =
APP =		ServicesTestProvider
APP_INSTALL_DIR = /usr/local/tests/services
SRCS =		main.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc

.include <minkar.app.mk>
