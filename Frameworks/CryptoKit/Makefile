# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# CryptoKit.framework (API 19) from swift-crypto (MANIFEST), built with
# the toolchain's Swift as the CryptoKit module, so that the names the
# designated apps' binaries import (iTerm2, IINA, UTM: ChaChaPoly,
# SymmetricKey, SHA256, HMAC, Curve25519...) are its own: a library
# evolution module (its .swiftinterface in the framework's Modules) and
# the framework's dylib, with what swift-crypto carries inside it (its
# BoringSSL and the Keccak code, imported @_implementationOnly so that
# programs do not need them, and the Swift wrapper over BoringSSL, built
# into the module).
# Programs link it through the module (-framework CryptoKit).
# swift-crypto's license and notice go with it, in Resources.
#
# On swift-crypto's sources: canImport(CryptoKit) becomes false (where the
# vendor's CryptoKit can be imported, Crypto only re-exports it: here
# Crypto is CryptoKit), Crypto.X becomes CryptoKit.X, CryptoBoringWrapper
# is built into the CryptoKit module (its import goes), and our patches
# (patches/) do without the Span API Minkar's Foundation lacks. The sources each
# part is built from are the lists of swift-crypto's own CMake files (for
# BoringSSL, its sources and its assembly for Darwin on x86_64).

SUBDIR =
FETCH =		sh ${ROOT_SOURCE_DIR}/BSD/lib/libdrm/fetch.sh
CACHE ?=	${ROOT_BINARY_DIR:U${.OBJDIR}}/src-cache
TC =		${TOOLCHAIN}/usr/bin
TRIPLE =	x86_64-apple-macosx26.0
MODTRIPLE =	x86_64-apple-macos
JOBS ?=		8

SRC =		${.OBJDIR}/swift-crypto
SOURCES =	${SRC}/Sources
COBJ =		${.OBJDIR}/objs
FMWK =		${.OBJDIR}/CryptoKit.framework
VERS =		${FMWK}/Versions/A
MODULE =	${VERS}/Modules/CryptoKit.swiftmodule

TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET
CFLAGS_C =	-O2 -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} -Wno-incompatible-sysroot \
		-fvisibility=hidden -Wno-shorten-64-to-32
# The experimental features swift-crypto's Package.swift turns on, and
# its package name, which SwiftPM gives its modules (package access).
SWIFTFLAGS =	-O -parse-as-library -language-mode 5 -target ${TRIPLE} \
		-sdk ${MINKAR_SDKROOT} -runtime-compatibility-version none \
		-enable-experimental-feature Lifetimes \
		-enable-experimental-feature SourceWarningControl \
		-D CRYPTO_IN_SWIFTPM -package-name swift_crypto \
		-I ${SOURCES}/CCryptoBoringSSL/include -I ${SOURCES}/CXKCPShims/include \
		-I ${SOURCES}/CXKCP/include -module-cache-path ${.OBJDIR}/module-cache

all: install-cryptokit

# Our patches to swift-crypto (patches/): where Minkar's Foundation lacks
# what it calls, and for building it with library evolution.
PATCHES =	0001-aead-open-without-data-mutablebytes.patch \
		0002-without-foundation-span-api.patch \
		0003-library-evolution-initializers.patch

${SRC}/.minkar-prepared: ${.CURDIR}/MANIFEST ${.CURDIR}/Makefile ${PATCHES:S,^,${.CURDIR}/patches/,}
	pristine=$$(${FETCH} ${.CURDIR}/MANIFEST ${CACHE}) && \
	rm -rf ${SRC} ${SRC}.part && mkdir -p ${SRC}.part/Sources && \
	cp -a $$pristine/Sources/CCryptoBoringSSL $$pristine/Sources/CXKCP \
	    $$pristine/Sources/CXKCPShims $$pristine/Sources/CryptoBoringWrapper \
	    $$pristine/Sources/Crypto ${SRC}.part/Sources/ && \
	rsync -cL $$pristine/LICENSE.txt $$pristine/NOTICE.txt ${SRC}.part/ && \
	for p in ${PATCHES}; do \
		patch -s -p1 -d ${SRC}.part < ${.CURDIR}/patches/$$p || exit 1; \
	done && \
	find ${SRC}.part/Sources/Crypto ${SRC}.part/Sources/CryptoBoringWrapper \
	    -name '*.swift' -exec sed -i -E \
	    -e 's/canImport\(CryptoKit\)/false/g' \
	    -e 's/\bCrypto\.([A-Z])/CryptoKit.\1/g' \
	    -e '/^import CryptoBoringWrapper$$/d' {} + && \
	mv ${SRC}.part/Sources/CryptoBoringWrapper/CryptoKitErrors_boring.swift \
	    ${SRC}.part/Sources/CryptoBoringWrapper/CryptoBoringWrapperErrors_boring.swift && \
	mv ${SRC}.part ${SRC}
	touch ${.TARGET}

# BoringSSL and the Keccak code: C, C++ and assembly, one object each,
# with -j${JOBS}. BoringSSL's sources are its CMake file's
# add_library(CCryptoBoringSSL ...) list (with the assembly it adds for
# every platform but Windows) and its block for Darwin on x86_64; the
# Keccak code's, CXKCP's add_library list and CXKCPShims's shims.c.
${COBJ}/.built: ${SRC}/.minkar-prepared
	rm -rf ${COBJ} && mkdir -p ${COBJ}
	cd ${SOURCES}/CCryptoBoringSSL && \
	{ awk '/^add_library\(CCryptoBoringSSL STATIC/ { f = 1; next } \
	      f { l = $$0; e = (l ~ /\)[ \t]*$$/); gsub(/[")]/, "", l); sub(/^[ \t]*/, "", l); \
	          sub(/^\$$<\$$<NOT:\$$<PLATFORM_ID:Windows>>:/, "", l); sub(/>$$/, "", l); \
	          if (l != "") print l; if (e) f = 0 }' CMakeLists.txt; \
	  awk '/^if\(CMAKE_SYSTEM_NAME STREQUAL Darwin AND CMAKE_SYSTEM_PROCESSOR MATCHES "amd64[|]x86_64"\)/ \
	      { f = 1; next } f && /^(elseif|endif)/ { f = 0 } \
	      f && /\.S/ { gsub(/[")]/, ""); print $$1 }' CMakeLists.txt; } > ${COBJ}/ssl.list
	test -s ${COBJ}/ssl.list
	cd ${SOURCES}/CCryptoBoringSSL && tr '\n' '\0' < ${COBJ}/ssl.list | \
	    xargs -0 -P ${JOBS} -I % sh -c 'o=${COBJ}/ssl-$$(echo % | tr / _).o; \
	    case % in \
	    *.cc) exec ${TOOLENV} ${TC}/clang++ -c -std=c++17 ${CFLAGS_C} -I include % -o $$o ;; \
	    *.c) exec ${TOOLENV} ${TC}/clang -c -std=c11 ${CFLAGS_C} -I include % -o $$o ;; \
	    *.S) exec ${TOOLENV} ${TC}/clang -c ${CFLAGS_C} -I include % -o $$o ;; \
	    esac'
	cd ${SOURCES}/CXKCP && \
	for f in $$(awk '/^add_library\(CXKCP STATIC/ { f = 1; next } \
	        f && /^\)/ { f = 0 } f { gsub(/"/, ""); print $$1 }' CMakeLists.txt); do \
		${TOOLENV} ${TC}/clang -c -std=c11 ${CFLAGS_C} -I include $$f \
		    -o ${COBJ}/xkcp-$$(echo $$f | tr / _).o || exit 1; \
	done
	${TOOLENV} ${TC}/clang -c -std=c11 ${CFLAGS_C} -I ${SOURCES}/CXKCPShims/include \
	    -I ${SOURCES}/CXKCP/include ${SOURCES}/CXKCPShims/shims.c -o ${COBJ}/xkcp-shims.o
	touch ${.TARGET}

# The CryptoKit module: Crypto's sources and, in the same module, the Swift
# wrapper over BoringSSL (CryptoBoringWrapper's), which Crypto's inlinable
# code calls, so that the framework installs no module but its own. Its
# Data+Span.swift and RandomBytes.swift are left out: Crypto's
# Data+ArraySpan.swift and RNG_boring.swift declare the same methods (and
# nothing calls the one RandomBytes.swift adds). Its CryptoKitErrors_boring.swift
# is renamed, as Crypto has a file of that name (one module, one name).
${.OBJDIR}/CryptoKit.o: ${SRC}/.minkar-prepared
	rm -rf ${MODULE} && mkdir -p ${MODULE}
	cd ${SOURCES}/Crypto && \
	{ awk '/^add_library\(Crypto$$/ { f = 1; next } f && /^\)/ { f = 0 } \
	    f { sub(/^[ \t]*"/, ""); sub(/"[ \t]*$$/, ""); print }' CMakeLists.txt; \
	  awk '/^add_library\(CryptoBoringWrapper STATIC/ { f = 1; next } f && /^\)/ { f = 0 } \
	    f { gsub(/"/, ""); sub(/^CryptoKitErrors_boring/, "CryptoBoringWrapperErrors_boring", $$1); \
	        if ($$1 != "Util/Data+Span.swift" && $$1 != "Util/RandomBytes.swift") \
	            print "../CryptoBoringWrapper/" $$1 }' \
	    ../CryptoBoringWrapper/CMakeLists.txt; } > ${.OBJDIR}/crypto.list && \
	test -s ${.OBJDIR}/crypto.list && \
	tr '\n' '\0' < ${.OBJDIR}/crypto.list | xargs -0 \
	${TOOLENV} ${TC}/swiftc -frontend -c ${SWIFTFLAGS} -enable-library-evolution \
	    -module-name CryptoKit \
	    -emit-module-path ${MODULE}/${MODTRIPLE}.swiftmodule \
	    -emit-module-interface-path ${MODULE}/${MODTRIPLE}.swiftinterface \
	    -emit-module-doc-path ${MODULE}/${MODTRIPLE}.swiftdoc \
	    -o ${.TARGET}
	# swiftc leaves an unchanged object as it was, with its old date.
	touch ${.TARGET}

# The install name and the compatibility version are what the designated
# apps' binaries load (the symbol inventory, 17 Dec 2026). The current
# version, 1.0.0, has no source: it is Minkar's own value.
${VERS}/CryptoKit: ${.OBJDIR}/CryptoKit.o ${COBJ}/.built ${.CURDIR}/Info.plist
	mkdir -p ${VERS}/Resources
	${TOOLENV} ${TC}/clang -dynamiclib -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -install_name /System/Library/Frameworks/CryptoKit.framework/Versions/A/CryptoKit \
	    -compatibility_version 1.0.0 -current_version 1.0.0 \
	    ${.OBJDIR}/CryptoKit.o ${COBJ}/*.o \
	    -L${MINKAR_SDKROOT}/usr/lib/swift -framework Foundation -lobjc -lc++ -o ${.TARGET}
	rsync -cL ${.CURDIR}/Info.plist ${VERS}/Resources/Info.plist
	rsync -cL ${SRC}/LICENSE.txt ${VERS}/Resources/LICENSE.swift-crypto
	rsync -cL ${SRC}/NOTICE.txt ${VERS}/Resources/NOTICE.swift-crypto
	ln -sfn A ${FMWK}/Versions/Current
	ln -sfn Versions/Current/CryptoKit ${FMWK}/CryptoKit
	ln -sfn Versions/Current/Modules ${FMWK}/Modules
	ln -sfn Versions/Current/Resources ${FMWK}/Resources

install-cryptokit: .PHONY ${VERS}/CryptoKit
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/System/Library/Frameworks
	rsync -rlc --delete ${FMWK} ${d}/System/Library/Frameworks/
.endfor

# cryptokit-test (test/): a program on the framework, built as an app
# would be, installed in the image's /usr/local/bin.
all: install-cryptokit-test
${.OBJDIR}/cryptokit-test: ${.CURDIR}/test/cryptokit-test.swift ${VERS}/CryptoKit
	${TOOLENV} ${TC}/swiftc -frontend -c -O -runtime-compatibility-version none \
	    -target ${TRIPLE} -sdk ${MINKAR_SDKROOT} -module-name main \
	    -F ${.OBJDIR} -module-cache-path ${.OBJDIR}/module-cache \
	    ${.CURDIR}/test/cryptokit-test.swift -o ${.TARGET}.o
	${TOOLENV} ${TC}/clang -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -F${.OBJDIR} -L${MINKAR_SDKROOT}/usr/lib/swift \
	    ${.TARGET}.o -Wl,-rpath,/usr/lib/swift -o ${.TARGET}

install-cryptokit-test: .PHONY ${.OBJDIR}/cryptokit-test
	mkdir -p ${SYSROOT_DIR}/usr/local/bin
	install -C -m 0755 ${.OBJDIR}/cryptokit-test ${SYSROOT_DIR}/usr/local/bin/cryptokit-test

clean: .PHONY
	rm -rf ${SRC} ${COBJ} ${FMWK} ${.OBJDIR}/*.o ${.OBJDIR}/*.list ${.OBJDIR}/cryptokit-test \
	    ${.OBJDIR}/module-cache

.include <bsd.prog.mk>
