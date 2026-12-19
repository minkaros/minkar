# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# MetalFX.framework: upscaling, denoising and frame interpolation on a
# Metal device. The descriptors are complete; Minkar has no Metal device
# yet (MTLCreateSystemDefaultDevice returns nil), so no device is
# supported and no effect is made (each maker gives nil).

MK_WERROR = no
FRAMEWORK = MetalFX
FMWK_VERSION = A
# The versions UTM's load command records (~/iina-utm-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 1.0.0
SRCS = MTLFXDescriptors.m
HEADERS = MetalFX.h MTLFXDescriptors.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework Metal -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

CFLAGS += -O2
.include <minkar.framework.mk>
