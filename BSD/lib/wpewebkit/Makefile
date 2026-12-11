# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# WPE WebKit (WebKit W2), from WebKit's sources at WPE WebKit 2.54.2's
# commit (MANIFEST): WebCore, the web content and network processes and
# the WPE platform's headless display, in /usr/lib/webkit (private: W3
# builds WebKit.framework on it). Its processes talk over Unix sockets, not
# Mach and XPC; it draws with Skia on Mesa's EGL. Media is not GStreamer's:
# <audio>, <video> and Web Audio play on the system's AVFoundation and
# AudioToolbox (patch 0012, AU6). The patches make it build
# for API 19 (10.15) on Minkar's toolchain: JavaScriptCore's own first
# (patches/jsc), then WebKit's. Its jsc shell (build/bin/jsc), which
# links JavaScriptCore statically, is what gate W1 runs; it is not
# installed.

SUBDIR =
EXTLIB =	wpewebkit
# The longest part of the BSD stage, and its end: a job for every CPU,
# without the load limit the other builds have (NESTED_LOAD), which fill
# whatever it leaves. Held to bmake's 20 jobs and the load limit, it took
# 2976 s on the 24-thread build host instead of 1930 s with ninja's
# default of 26 jobs.
NINJA_JOBS =	-j${MINKAR_NCPU}
EXTLIB_SYSTEM =	cmake
JSC_PATCHES =	0001-libpas-unfair-lock-flags-where-public.patch \
		0002-wtf-exception-port-option-where-the-kernel-has-it.patch \
		0003-jsconly-darwin-framework-search-path.patch \
		0004-wtf-packed-includes-mach-vm-types.patch \
		0005-wtf-jsconly-darwin-time-zone-notifications.patch \
		0006-cmake-codesign-executable.patch
EXTLIB_PATCHES = ${JSC_PATCHES:@p@jsc/${p}@} \
		0001-cmake-wpe-on-darwin-without-cocoa-bundles.patch \
		0002-cmake-glib-include-dir-in-sysroot.patch \
		0003-wtf-wpe-on-darwin.patch \
		0004-webcore-crypto-wpe-on-darwin.patch \
		0005-webkit-ipc-unix-sockets-on-darwin.patch \
		0006-webkit-c-api-headers-wpe-on-darwin.patch \
		0007-egl-surfaceless-display-without-native-type.patch \
		0008-wpe-backing-store-without-libdrm.patch \
		0009-skia-sources-the-library-uses.patch \
		0010-webkit-ipc-glib-stream-sockets-on-darwin.patch \
		0011-webkit-glib-content-types-as-mime-types.patch \
		0012-webcore-media-on-minkar-avfoundation.patch \
		0013-webcore-skia-no-image-atlases-on-minkar.patch \
		0014-webkit-auxiliary-processes-without-app-descriptors.patch \
		0015-wpe-inspector-resources-only-with-the-inspector-ui.patch \
		0016-webkit-shared-serializers-in-six-files.patch \
		0017-webkit-reuse-precompiled-header-on-darwin.patch \
		0018-wtf-precompiled-prefix-header-on-darwin.patch \
		0019-skia-precompiled-headers-on-darwin.patch
# Libraries of WebKit's own (BSD/lib, private) are in the SDK's
# usr/local/webkit and /usr/lib/webkit. No Web Inspector: neither the
# remote inspector nor its user interface, a developer's tool nothing in
# Minkar uses (its resources were never installed); packing them took
# about three minutes, before WebCore could start (patch 0015).
EXTLIB_OPTIONS = -DPORT=WPE -DDEVELOPER_MODE=OFF \
		-DCMAKE_INCLUDE_PATH=${PRIVATE_DEV}/include -DCMAKE_LIBRARY_PATH=${PRIVATE_LIB} \
		-DCMAKE_INSTALL_LIBEXECDIR=lib/webkit \
		-DENABLE_DOCUMENTATION=OFF -DENABLE_INTROSPECTION=OFF -DENABLE_JOURNALD_LOG=OFF \
		-DENABLE_WPE_PLATFORM=ON -DENABLE_WPE_PLATFORM_HEADLESS=ON \
		-DENABLE_WPE_PLATFORM_DRM=OFF -DENABLE_WPE_PLATFORM_WAYLAND=OFF \
		-DENABLE_WPE_LEGACY_API=OFF -DENABLE_WPE_QT_API=OFF \
		-DUSE_ATK=OFF -DUSE_FLITE=OFF -DUSE_GBM=OFF -DUSE_LIBDRM=OFF \
		-DUSE_LIBBACKTRACE=OFF -DUSE_LIBHYPHEN=OFF -DUSE_AVIF=OFF -DUSE_LCMS=OFF \
		-DUSE_JPEGXL=OFF -DUSE_WOFF2=ON -DUSE_GSTREAMER=OFF -DUSE_GSTREAMER_GL=OFF \
		-DENABLE_VIDEO=ON -DENABLE_WEB_AUDIO=ON -DUSE_MINKAR_MEDIA=ON \
		-DMINKAR_MEDIA_INCLUDE_DIR=${MINKAR_SDKROOT}/usr/local/media/include \
		-DMINKAR_MEDIA_LIBRARY_DIR=${MINKAR_SDKROOT}/usr/lib/media \
		-DENABLE_MEDIA_SOURCE=OFF -DENABLE_MEDIA_STREAM=OFF \
		-DENABLE_MEDIA_RECORDER=OFF -DENABLE_WEB_CODECS=OFF -DENABLE_ENCRYPTED_MEDIA=OFF \
		-DENABLE_SPEECH_SYNTHESIS=OFF -DENABLE_GAMEPAD=OFF -DENABLE_WEBDRIVER=OFF \
		-DENABLE_PDFJS=OFF -DENABLE_SPELLCHECK=OFF -DENABLE_BUBBLEWRAP_SANDBOX=OFF \
		-DUSE_SYSPROF_CAPTURE=OFF -DENABLE_WEBGL=OFF -DENABLE_GPU_PROCESS=OFF \
		-DENABLE_API_TESTS=OFF -DENABLE_MINIBROWSER=OFF \
		-DENABLE_REMOTE_INSPECTOR=OFF -DENABLE_WEBINSPECTORUI=OFF \
		-DUSE_SYSTEM_MALLOC=OFF -DUSE_SYSTEM_UNIFDEF=ON -DUNIFDEF_EXECUTABLE=/usr/bin/unifdef \
		-DMig_EXECUTABLE=${TC}/mig -DWEBKIT_CODESIGN_EXECUTABLE=${TC}/codesign
# With ccache (MINKAR_CCACHE=yes): WebKit's files use precompiled headers
# (-include-pch), which ccache will not cache with its strict default.
# With pch_defines and time_macros it does, and hashes the .pch file's
# contents with the rest. The headers are built without timestamps and
# checked by content, so that a header cached in an earlier build matches
# the sources of this one. time_macros leaves out the only two users of
# the time macros, mimalloc's banner (__DATE__, __TIME__) and JSC's
# bytecode cache version (__TIMESTAMP__): from the cache, they keep the
# date of the build that compiled them, with the same sources.
# gperf goes through gperf-full-paths.sh, which names the .gperf file of
# five tables (CSS properties and values, HTTP header names, the
# selectors' pseudo-classes and pseudo-elements) by its full path in
# their #line directives: by a relative one, ccache gave up on every file
# that includes one, and they were compiled again in every build,
# WebCore's longest unified source among them.
.if ${MINKAR_CCACHE:Uno} == "yes"
PCH_FLAGS =	-Xclang -fno-pch-timestamp -fpch-validate-input-files-content
EXTLIB_ENV =	MINKAR_CCACHE_SLOPPINESS=pch_defines,time_macros \
		CFLAGS="${PCH_FLAGS}" CXXFLAGS="${PCH_FLAGS}"
GPERF_WRAPPER =	${.OBJDIR}/gperf-full-paths
EXTLIB_OPTIONS += -DGPERF_EXECUTABLE=${GPERF_WRAPPER}
.endif
# One library (the WPE platform is in it); its processes in /usr/lib/webkit,
# and the injected bundle the web process loads.
EXTLIB_LIBS =	libWPEWebKit-2.0.1.dylib
EXTLIB_MODULES = lib/webkit/wpe-webkit-2.0/WPEWebProcess \
		lib/webkit/wpe-webkit-2.0/WPENetworkProcess \
		lib/wpe-webkit-2.0/injected-bundle/libWPEInjectedBundle.so
EXTLIB_LICENSES = Source/WebCore/LICENSE-LGPL-2.1 Source/WebCore/LICENSE-APPLE

.include <minkar.extlib.mk>

.if ${MINKAR_CCACHE:Uno} == "yes"
${BUILD}/.minkar-setup: ${GPERF_WRAPPER}
${GPERF_WRAPPER}: ${.CURDIR}/gperf-full-paths.sh
	cp ${.CURDIR}/gperf-full-paths.sh ${.TARGET}
	chmod 0755 ${.TARGET}
.endif
