# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Contacts.framework: the user's contacts. Minkar has no contacts database
# yet, so access is never authorized and the store has no contacts; the
# fetch request, the formatter and the labeled values work on their own.

MK_WERROR = no
FRAMEWORK = Contacts
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = CNContactStore.m CNContactFetchRequest.m CNContactFormatter.m CNLabeledValue.m
HEADERS = Contacts.h CNContactStore.h CNContactFetchRequest.h CNContactFormatter.h CNLabeledValue.h CNContact.h \
	CNError.h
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
