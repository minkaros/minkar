# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# CoreML.framework: machine learning models. Multi-arrays, feature
# values, feature providers, configurations and compute devices are
# complete; Minkar cannot compile or run models, so loading, compiling,
# planning and predicting are noisy stubs that fail.

MK_WERROR = no
FRAMEWORK = CoreML
FMWK_VERSION = A
# The versions VSCodium's load command records (~/vscodium-libs-versiones.tsv).
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 1.0.0
SRCS = MLMultiArray.m MLFeatureValue.m MLModel.m
HEADERS = CoreML.h MLMultiArray.h MLFeatureValue.h MLFeatureProvider.h MLModel.h MLModelConfiguration.h MLComputeDevice.h MLModelError.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework Foundation -framework CoreVideo -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
