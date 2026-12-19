# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Metal.framework, until the GPU track brings Metal (darling-metal and
# Indium, decided): there is no Metal device yet, so MTLCreateSystemDefaultDevice
# returns nil and MTLCopyAllDevices an empty array; the descriptors, which
# hold settings only, are complete.

MK_WERROR = no
FRAMEWORK = Metal
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = MTLDescriptors.m MTLStageInputOutputDescriptor.m MTLCommandDescriptors.m MTLMoreDescriptors.m \
	MTL4Descriptors.m
HEADERS = Metal.h MTLPixelFormat.h MTLDrawable.h MTLDescriptors.h MTLStageInputOutputDescriptor.h MTLCommandDescriptors.h \
	MTLMoreDescriptors.h MTL4Descriptors.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.framework.mk>
