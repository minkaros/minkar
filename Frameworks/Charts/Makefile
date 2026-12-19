# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Charts.framework: Minkar's own (Sources/Charts, module Charts, library
# evolution on), its names and signatures from the symbols the designated
# apps import (Docs/SwiftUI.md), on SwiftUI.framework. A stage of its own,
# after Frameworks/SwiftUI (the top Makefile).

SUBDIR =
TC =		${TOOLCHAIN}/usr/bin
TRIPLE =	x86_64-apple-macosx26.0
MODTRIPLE =	x86_64-apple-macos
FMWK =		${.OBJDIR}/Charts.framework
VERS =		${FMWK}/Versions/A
MODULE =	${VERS}/Modules/Charts.swiftmodule
TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET
SOURCES !=	ls ${.CURDIR}/Sources/Charts/*.swift
SWIFTFLAGS =	-O -parse-as-library -language-mode 5 -target ${TRIPLE} \
		-sdk ${MINKAR_SDKROOT} -runtime-compatibility-version none \
		-module-cache-path ${.OBJDIR}/module-cache -enable-library-evolution

all: install-charts

${.OBJDIR}/Charts.o: ${SOURCES} ${.CURDIR}/Makefile \
	    ${MINKAR_SDKROOT}/System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI
	rm -rf ${MODULE} && mkdir -p ${MODULE}
	${TOOLENV} ${TC}/swiftc -frontend -c ${SWIFTFLAGS} -module-name Charts \
	    -emit-module-path ${MODULE}/${MODTRIPLE}.swiftmodule \
	    -emit-module-interface-path ${MODULE}/${MODTRIPLE}.swiftinterface \
	    -emit-module-doc-path ${MODULE}/${MODTRIPLE}.swiftdoc \
	    ${SOURCES} -o ${.TARGET}
	# swiftc leaves an unchanged object as it was, with its old date.
	touch ${.TARGET}

${VERS}/Charts: ${.OBJDIR}/Charts.o ${.CURDIR}/Info.plist
	mkdir -p ${VERS}/Resources
	${TOOLENV} ${TC}/clang -dynamiclib -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -install_name /System/Library/Frameworks/Charts.framework/Versions/A/Charts \
	    -compatibility_version 1.0.0 -current_version 1.0.0 \
	    ${.OBJDIR}/Charts.o -L${MINKAR_SDKROOT}/usr/lib/swift \
	    -framework SwiftUI -framework Foundation -framework CoreGraphics -o ${.TARGET}
	rsync -cL ${.CURDIR}/Info.plist ${VERS}/Resources/Info.plist
	ln -sfn A ${FMWK}/Versions/Current
	ln -sfn Versions/Current/Charts ${FMWK}/Charts
	ln -sfn Versions/Current/Modules ${FMWK}/Modules
	ln -sfn Versions/Current/Resources ${FMWK}/Resources

install-charts: .PHONY ${VERS}/Charts
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/System/Library/Frameworks
	rsync -rlc --delete ${FMWK} ${d}/System/Library/Frameworks/
.endfor

clean: .PHONY
	rm -rf ${FMWK} ${.OBJDIR}/*.o ${.OBJDIR}/module-cache

.include <bsd.prog.mk>
