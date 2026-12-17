# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# QuickLookThumbnailing.framework: thumbnails of files for apps
# (QLThumbnailGenerator, QLThumbnailGenerationRequest,
# QLThumbnailRepresentation), from QuickLook's QLThumbnailImageCreate or
# the file's icon; and the classes of thumbnail extensions
# (QLThumbnailProvider, QLThumbnailReply), which are noisy stubs: Minkar
# does not run .appex extensions. Only what the designated apps' binaries
# import (IINA needs it to load).

MK_WERROR = no
FRAMEWORK = QuickLookThumbnailing
FMWK_VERSION = A
# The compatibility version the designated apps were linked against.
FMWK_COMPAT_VERSION = 1.0.0
# The current version is Minkar's own: it only has to satisfy the
# compatibility version 1.0.0 the designated apps ask for.
FMWK_CURRENT_VERSION = 1.0.0
SRCS = QLThumbnailGenerationRequest.m QLThumbnailRepresentation.m \
	QLThumbnailGenerator.m QLThumbnailProvider.m QLThumbnailReply.m
HEADERS = QuickLookThumbnailing.h QLThumbnailErrors.h \
	QLThumbnailGenerationRequest.h QLThumbnailRepresentation.h \
	QLThumbnailGenerator.h QLThumbnailProvider.h QLThumbnailReply.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc -Wno-nullability-completeness
LDFLAGS += -F${FMWKS} -framework AppKit -framework QuickLook \
	-framework CoreGraphics -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
