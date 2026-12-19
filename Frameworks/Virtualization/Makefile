# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Virtualization.framework: virtual machines, their configurations and the
# view that shows them. The configuration classes are complete; Minkar's
# kernel offers no virtualization to processes, so VZVirtualMachine is not
# supported, no configuration validates and no machine ever starts.

MK_WERROR = no
FRAMEWORK = Virtualization
FMWK_VERSION = A
# The versions UTM's load command records (~/iina-utm-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 308.1.7
SRCS = VZConfiguration.m VZVirtualMachine.m VZVirtualMachineView.m VZSwift.m
HEADERS = Virtualization.h VZConfiguration.h VZVirtualMachine.h VZVirtualMachineView.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework AppKit -framework Foundation -framework vmnet -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
