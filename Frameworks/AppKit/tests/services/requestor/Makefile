# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ServicesTestRequestor, the requestor of Services' tests
# (services-test.sh), in /usr/local/tests/services, with the script.

SUBDIR =
APP =		ServicesTestRequestor
APP_INSTALL_DIR = /usr/local/tests/services
SRCS =		main.m
FRAMEWORKS =	Cocoa
MK_WERROR =	no
CFLAGS +=	-fobjc-arc -g -std=gnu17 -Wno-incompatible-sysroot -Wno-nullability-completeness
LDFLAGS +=	-lobjc

.include <minkar.app.mk>

all: services-script
services-script: .PHONY
	mkdir -p ${SYSROOT_DIR}/usr/local/tests/services
	install -m 0555 ${.CURDIR}/../services-test.sh ${SYSROOT_DIR}/usr/local/tests/services/
