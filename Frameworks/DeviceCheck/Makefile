# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# DeviceCheck.framework: App Attest (DCAppAttestService). Attestation
# needs the vendor's servers and a hardware key Minkar does not have, so
# the service is not supported, as the documentation describes for a
# device without it.

MK_WERROR = no
FRAMEWORK = DeviceCheck
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = DCAppAttestService.m
HEADERS = DeviceCheck.h DCAppAttestService.h DCError.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
