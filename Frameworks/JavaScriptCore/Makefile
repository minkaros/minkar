# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# JavaScriptCore.framework: WPE WebKit's JavaScriptCore (BSD/lib/wpewebkit,
# private in /usr/lib/webkit) re-exported for its C API (JSContextRef.h,
# JSValueRef.h, JSObjectRef.h, JSTypedArray.h...), with the two functions of
# JSStringRefCF.h WPE does not build, and the Objective-C API (JSContext,
# JSValue, JSManagedValue, JSVirtualMachine, JSExport), Minkar's own, on
# that C API. The headers are WebKit's own (Headers, BSD-2-Clause, from the
# commit BSD/lib/wpewebkit builds). Built in WebKit.framework's stage,
# after BSD (the top Makefile). Its version is WPE WebKit's.

MK_WERROR = no
FRAMEWORK = JavaScriptCore
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
FMWK_CURRENT_VERSION = 2.54.2
FMWK_BUNDLE_ID = com.apple.JavaScriptCore
SRCS = JSStringRefCF.c JSContext.m JSValue.m JSManagedValue.m JSVirtualMachine.m JSCWrapper.m
HEADERS = Headers/JavaScriptCore.h Headers/JavaScript.h Headers/JSBase.h Headers/JSContextRef.h \
	Headers/JSStringRef.h Headers/JSObjectRef.h Headers/JSTypedArray.h Headers/JSValueRef.h \
	Headers/JSStringRefCF.h Headers/WebKitAvailability.h Headers/JSContext.h Headers/JSValue.h \
	Headers/JSManagedValue.h Headers/JSVirtualMachine.h Headers/JSExport.h
SUBDIR =

WPE_DYLIB =	${MINKAR_SDKROOT}/usr/lib/webkit/libWPEWebKit-2.0.1.dylib
.if (make(all) || make(install) || empty(.TARGETS)) && !exists(${WPE_DYLIB})
.error JavaScriptCore.framework: WPE WebKit is not in the SDK (build BSD/lib/wpewebkit first)
.endif
# The headers as <JavaScriptCore/...>, from the source tree.
_INCLUDE_LINKS != mkdir -p ${.OBJDIR}/include && ln -sfn ${.CURDIR}/Headers ${.OBJDIR}/include/JavaScriptCore; echo
CFLAGS += -I${.OBJDIR}/include -I${.CURDIR} -fobjc-arc -fblocks
LDFLAGS += -framework Foundation -framework CoreFoundation -lobjc -lffi \
	-Wl,-reexport_library,${WPE_DYLIB}

fmwk-install-hook:
.for dir in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${dir}/System/Library/Frameworks
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${dir}/System/Library/Frameworks
.endfor

.include <minkar.framework.mk>
