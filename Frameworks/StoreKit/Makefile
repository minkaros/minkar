# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# StoreKit.framework: in-app purchases. Minkar has no app store: payments
# are not allowed (canMakePayments is NO), and what needs the store
# (product requests, payments, restoring) is a noisy stub that fails.

MK_WERROR = no
FRAMEWORK = StoreKit
FMWK_VERSION = A
# The versions VSCodium's load command records (~/vscodium-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 379.0.0
SRCS = StoreKit.m
HEADERS = StoreKit.h SKError.h SKRequest.h SKProductsRequest.h SKProduct.h SKPayment.h SKPaymentTransaction.h SKPaymentQueue.h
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
