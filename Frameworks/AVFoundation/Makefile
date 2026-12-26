# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# AVFoundation.framework (AU5): media capture, assets and their reading,
# the sample buffer display layer. Minkar drives no camera or microphone
# yet (no capture devices); whether the app may record is the user's (ADR
# 0010, AVPermission.c). Speech synthesis is AVFAudio's, which it
# re-exports, so that binaries that import it from AVFoundation (where
# Minkar had it until 19 Dec 2026) still find it.
# Files are demuxed and decoded by FFmpeg in a process of their own,
# mediadecoder (MediaDecoder/MDClient.c).

MK_WERROR = no
FRAMEWORK = AVFoundation
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SRCS = AVCapture.m AVAsset.m AVAssetReader.m AVAssetWriter.m AVAssetImageGenerator.m AVMetadataItem.m AVError.m AVSettings.m AVTime.m AVPlaybackEngine.m AVPlayerItem.m AVPlayer.m \
	AVPlayerLayer.m AVAudioPlayer.m AVMinkarPlayback.m \
	AVSampleBufferDisplayLayer.m AVSampleBufferAudioRenderer.m AVMediaFormat.m MDClient.c MediaDecoderUser.c \
	AVPermission.c
HEADERS = AVFoundation.h AVMediaFormat.h AVCapture.h AVAsset.h AVAssetReader.h AVAssetWriter.h AVAssetImageGenerator.h AVAsynchronousKeyValueLoading.h \
	AVMetadataFormat.h AVMetadataItem.h AVError.h AVTime.h AVPlayer.h AVPlayerItem.h AVPlayerItemOutput.h AVPlayerLayer.h \
	AVAudioPlayer.h AVAudioSettings.h AVVideoSettings.h AVSpeech.h \
	AVSampleBufferDisplayLayer.h AVSampleBufferAudioRenderer.h
PRIVATE_HEADERS = AVMinkarPlayback.h
SUBDIR =

FMWKS = ${MINKAR_SDKROOT}/System/Library/Frameworks
CFLAGS += -I${.CURDIR:H} -F${FMWKS} -fobjc-arc -I${.CURDIR}/MediaDecoder -I${.OBJDIR}
LDFLAGS += -F${FMWKS} -framework Foundation -framework CoreMedia -framework CoreVideo -framework QuartzCore -framework VideoToolbox -framework IOKit \
	-framework IOSurface -framework CoreServices -framework CoreGraphics -framework AudioToolbox -lobjc \
	-Wl,-reexport_framework,AVFAudio
.PATH: ${.CURDIR}/MediaDecoder

# The client side of the media decoder's MIG interface (MDClient.c; the
# server is CoreServices/mediadecoder).
CLEANFILES += MediaDecoderUser.c MediaDecoderUser.h
MediaDecoderUser.c MediaDecoderUser.h: ${.CURDIR}/MediaDecoder/MediaDecoder.defs
	${MIG} -cc ${CC} -novouchers -mmacos-version-min=${MACOS_VERSION_MIN} \
	    -isysroot ${MINKAR_SDKROOT} -I${.CURDIR}/MediaDecoder \
	    -user MediaDecoderUser.c -header MediaDecoderUser.h \
	    -server /dev/null -sheader /dev/null ${.ALLSRC}
MDClient.o MediaDecoderUser.o: MediaDecoderUser.h
CFLAGS.MediaDecoderUser.c = -fvisibility=hidden
# Asking permissionsd (ADR 0010): its messages are CoreServices'.
CFLAGS.AVPermission.c = -I${ROOT_SOURCE_DIR}/CoreServices/permissionsd -fvisibility=hidden
CFLAGS.AVCapture.m = -I${ROOT_SOURCE_DIR}/CoreServices/permissionsd

fmwk-install-hook:
	mkdir -p ${MINKAR_SDKROOT}/System/Library/Frameworks \
	  ${SYSROOT_DIR}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${MINKAR_SDKROOT}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${SYSROOT_DIR}/System/Library/Frameworks

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.framework.mk>
