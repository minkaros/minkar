# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# CoreBluetooth.framework: Bluetooth Low Energy. Minkar has no Bluetooth
# adapter support, so both managers report CBManagerStateUnsupported, as the
# documentation describes for a platform without Bluetooth Low Energy, and
# never find, connect or advertise anything. UUIDs (CBUUID) are complete.

MK_WERROR = no
FRAMEWORK = CoreBluetooth
FMWK_VERSION = A
# The versions VSCodium's load command records (~/vscodium-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 195.7.0
SRCS = CBUUID.m CBManager.m
HEADERS = CoreBluetooth.h CBManager.h CBUUID.h CBAdvertisementData.h CBCentralManager.h CBPeripheralManager.h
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
