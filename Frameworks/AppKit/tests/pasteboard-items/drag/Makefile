# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# DragTest, the two apps (and the mouse) of pasteboard-items-test.sh, in
# /usr/local/tests/pasteboard-items, with the script.

SUBDIR =
APP =		DragTest
APP_INSTALL_DIR = /usr/local/tests/pasteboard-items
SRCS =		main.m
FRAMEWORKS =	Cocoa CoreGraphics
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc

.include <minkar.app.mk>

all: items-script
items-script: .PHONY
	mkdir -p ${SYSROOT_DIR}/usr/local/tests/pasteboard-items
	install -m 0555 ${.CURDIR}/../pasteboard-items-test.sh ${SYSROOT_DIR}/usr/local/tests/pasteboard-items/
