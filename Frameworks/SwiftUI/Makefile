# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# SwiftUI.framework: Minkar's own public layer (Sources/SwiftUI, module
# SwiftUI, library evolution on), its names and signatures from the
# symbols the designated apps import (Docs/SwiftUI.md), on its engine:
# MinkarViewEngine and its AppKit backend, MinkarViewEngineAppKit, made
# from SwiftCrossUI (Engine/MANIFEST, Engine/prepare.sh). The engine's
# modules are private: linked into the framework, imported by the public
# layer @_implementationOnly, never installed. SwiftCrossUI's license goes
# with it, in Resources/LICENSE.SwiftCrossUI.

SUBDIR =
FETCH =		sh ${ROOT_SOURCE_DIR}/BSD/lib/libdrm/fetch.sh
CACHE ?=	${ROOT_BINARY_DIR:U${.OBJDIR}}/src-cache
TC =		${TOOLCHAIN}/usr/bin
TRIPLE =	x86_64-apple-macosx26.0
MODTRIPLE =	x86_64-apple-macos
FMWK =		${.OBJDIR}/SwiftUI.framework
VERS =		${FMWK}/Versions/A
MODULE =	${VERS}/Modules/SwiftUI.swiftmodule
TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET
SOURCES !=	ls ${.CURDIR}/Sources/SwiftUI/*.swift
ENGINE =	${.OBJDIR}/engine
ENGINE_MODS =	${.OBJDIR}/engine-modules
ENGINE_INPUTS !=	ls ${.CURDIR}/Engine/MANIFEST ${.CURDIR}/Engine/prepare.sh \
		    ${.CURDIR}/Engine/expand-macros.py ${.CURDIR}/Engine/KEEP \
		    ${.CURDIR}/Engine/patches/*.patch ${.CURDIR}/Engine/Minkar/*/*.swift
BASEFLAGS =	-O -parse-as-library -language-mode 5 -target ${TRIPLE} \
		-sdk ${MINKAR_SDKROOT} -runtime-compatibility-version none \
		-module-cache-path ${.OBJDIR}/module-cache
ENGINEFLAGS =	${BASEFLAGS} -package-name MinkarViewEngine -I ${ENGINE_MODS}
SWIFTFLAGS =	${BASEFLAGS} -enable-library-evolution -I ${ENGINE_MODS}

all: install-swiftui

# The engine's sources, from SwiftCrossUI's pinned release.
${ENGINE}/.prepared: ${ENGINE_INPUTS} ${.CURDIR}/Makefile
	pristine=$$(${FETCH} ${.CURDIR}/Engine/MANIFEST ${CACHE}) && \
	sh ${.CURDIR}/Engine/prepare.sh $$pristine ${ENGINE}.part && \
	rm -rf ${ENGINE} && mv ${ENGINE}.part ${ENGINE}
	cat ${.ALLSRC} | cksum > ${.TARGET}

${.OBJDIR}/MinkarViewEngine.o: ${ENGINE}/.prepared
	mkdir -p ${ENGINE_MODS}
	${TOOLENV} ${TC}/swiftc -frontend -c ${ENGINEFLAGS} -module-name MinkarViewEngine \
	    -emit-module-path ${ENGINE_MODS}/MinkarViewEngine.swiftmodule \
	    $$(find ${ENGINE}/Core -name '*.swift' | sort) -o ${.TARGET}
	touch ${.TARGET}

${.OBJDIR}/MinkarViewEngineAppKit.o: ${.OBJDIR}/MinkarViewEngine.o
	${TOOLENV} ${TC}/swiftc -frontend -c ${ENGINEFLAGS} -module-name MinkarViewEngineAppKit \
	    -emit-module-path ${ENGINE_MODS}/MinkarViewEngineAppKit.swiftmodule \
	    $$(find ${ENGINE}/AppKit -name '*.swift' | sort) -o ${.TARGET}
	touch ${.TARGET}

# DummyBackend, for the engine's tests only (never linked into the framework).
${.OBJDIR}/MinkarViewEngineDummy.o: ${.OBJDIR}/MinkarViewEngine.o
	${TOOLENV} ${TC}/swiftc -frontend -c ${ENGINEFLAGS} -module-name MinkarViewEngineDummy \
	    -emit-module-path ${ENGINE_MODS}/MinkarViewEngineDummy.swiftmodule \
	    $$(find ${ENGINE}/Dummy -name '*.swift' | sort) -o ${.TARGET}
	touch ${.TARGET}

# The engine's tests without a screen (Tests/SwiftUI/Engine): a program in
# /usr/local/tests, run by minkar-tests' image/swiftui-engine.sh.
ENGINE_TESTS_SRC !=	ls ${.CURDIR}/../../Tests/SwiftUI/Engine/*.swift
${.OBJDIR}/swiftui-engine-tests.o: ${ENGINE_TESTS_SRC} ${.OBJDIR}/MinkarViewEngineDummy.o
	${TOOLENV} ${TC}/swiftc -frontend -c ${ENGINEFLAGS} -module-name EngineTests \
	    ${ENGINE_TESTS_SRC} -o ${.TARGET}
	touch ${.TARGET}

${.OBJDIR}/swiftui-engine-tests: ${.OBJDIR}/swiftui-engine-tests.o ${.OBJDIR}/MinkarViewEngine.o \
	    ${.OBJDIR}/MinkarViewEngineDummy.o
	${TOOLENV} ${TC}/clang -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot ${.ALLSRC} \
	    -L${MINKAR_SDKROOT}/usr/lib/swift -framework Foundation -lobjc \
	    -Wl,-rpath,/usr/lib/swift -o ${.TARGET}

# The overlays it imports: a change to one (a protocol both declare, say)
# must rebuild it.
OVERLAYS =	${MINKAR_SDKROOT}/usr/lib/swift/libswiftFoundation.dylib \
		${MINKAR_SDKROOT}/usr/lib/swift/libswiftAppKit.dylib

${.OBJDIR}/SwiftUI.o: ${SOURCES} ${.CURDIR}/Makefile ${.OBJDIR}/MinkarViewEngineAppKit.o ${OVERLAYS}
	rm -rf ${MODULE} && mkdir -p ${MODULE}
	${TOOLENV} ${TC}/swiftc -frontend -c ${SWIFTFLAGS} -module-name SwiftUI \
	    -emit-module-path ${MODULE}/${MODTRIPLE}.swiftmodule \
	    -emit-module-interface-path ${MODULE}/${MODTRIPLE}.swiftinterface \
	    -emit-module-doc-path ${MODULE}/${MODTRIPLE}.swiftdoc \
	    ${SOURCES} -o ${.TARGET}
	# swiftc leaves an unchanged object as it was, with its old date.
	touch ${.TARGET}

${VERS}/SwiftUI: ${.OBJDIR}/SwiftUI.o ${.OBJDIR}/MinkarViewEngine.o \
	    ${.OBJDIR}/MinkarViewEngineAppKit.o ${.CURDIR}/Info.plist
	mkdir -p ${VERS}/Resources
	${TOOLENV} ${TC}/clang -dynamiclib -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -install_name /System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI \
	    -compatibility_version 1.0.0 -current_version 1.0.0 \
	    ${.OBJDIR}/SwiftUI.o ${.OBJDIR}/MinkarViewEngine.o \
	    ${.OBJDIR}/MinkarViewEngineAppKit.o -L${MINKAR_SDKROOT}/usr/lib/swift \
	    -framework AppKit -framework Foundation -framework CoreGraphics -lobjc -o ${.TARGET}
	rsync -cL ${.CURDIR}/Info.plist ${VERS}/Resources/Info.plist
	rsync -cL ${ENGINE}/LICENSE ${VERS}/Resources/LICENSE.SwiftCrossUI
	ln -sfn A ${FMWK}/Versions/Current
	ln -sfn Versions/Current/SwiftUI ${FMWK}/SwiftUI
	ln -sfn Versions/Current/Modules ${FMWK}/Modules
	ln -sfn Versions/Current/Resources ${FMWK}/Resources

install-swiftui: .PHONY ${VERS}/SwiftUI ${.OBJDIR}/swiftui-engine-tests
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/System/Library/Frameworks
	rsync -rlc --delete ${FMWK} ${d}/System/Library/Frameworks/
.endfor
	mkdir -p ${SYSROOT_DIR}/usr/local/tests
	rsync -c ${.OBJDIR}/swiftui-engine-tests ${SYSROOT_DIR}/usr/local/tests/

clean: .PHONY
	rm -rf ${FMWK} ${.OBJDIR}/*.o ${.OBJDIR}/swiftui-engine-tests ${.OBJDIR}/module-cache ${ENGINE} ${ENGINE_MODS}

.include <bsd.prog.mk>
