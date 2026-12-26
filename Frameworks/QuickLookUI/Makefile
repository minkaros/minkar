# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# QuickLookUI.framework: Quick Look's preview panel (QLPreviewPanel, which
# was in Quartz before; Quartz re-exports this framework), and the
# classes of preview extensions (QLPreviewProvider, QLPreviewReply,
# QLPreviewReplyAttachment), which are noisy stubs: Minkar does not run
# .appex extensions. Only what the designated apps' binaries import.

MK_WERROR = no
FRAMEWORK = QuickLookUI
FMWK_VERSION = A
# The compatibility version the designated apps were linked against.
FMWK_COMPAT_VERSION = 1.0.0
# The current version is Minkar's own: it only has to satisfy the
# compatibility version 1.0.0 the designated apps ask for.
FMWK_CURRENT_VERSION = 1.0.0
SRCS = QLPreviewPanel.m QLPreviewProvider.m QLPreviewReply.m
HEADERS = QuickLookUI.h QLPreviewPanel.h QLPreviewProvider.h QLPreviewReply.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc
LDFLAGS += -F${FMWKS} -framework AppKit -framework CoreGraphics -framework Foundation -lobjc

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

.include <minkar.framework.mk>
