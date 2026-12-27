# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# InteractionTest and interaction-test.sh (group cr/appkit-interaction-1:
# collection selection, text tables, the path control, saved table
# columns, Core Image's color images and contexts, object specifiers,
# dictionary descriptions), in /usr/local/tests/interaction. Built with
# Services' tests, after AppKit.

SUBDIR =
APP =		InteractionTest
APP_INSTALL_DIR = /usr/local/tests/interaction
SRCS =		main.m
FRAMEWORKS =	Cocoa CoreGraphics CoreImage
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc

.include <minkar.app.mk>

all: interaction-script
interaction-script: .PHONY
	mkdir -p ${SYSROOT_DIR}/usr/local/tests/interaction
	install -m 0555 ${.CURDIR}/interaction-test.sh ${SYSROOT_DIR}/usr/local/tests/interaction/
