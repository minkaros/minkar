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
# BoringSSL, the Keccak code and the Swift wrapper over BoringSSL),
# imported @_implementationOnly so that programs do not need them.
# Programs link it through the module (-framework CryptoKit).
# swift-crypto's license and notice go with it, in Resources.
#
# On swift-crypto's sources, as for Combine's (no patches):
# canImport(CryptoKit) becomes false (where the vendor's CryptoKit can be
# imported, Crypto only re-exports it: here Crypto is CryptoKit), Crypto.X
# becomes CryptoKit.X, and CryptoBoringWrapper is imported
# @_implementationOnly (it is linked in, not installed). The sources each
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
OBJS =		${.OBJDIR}/objs
WRAPPER =	${.OBJDIR}/wrapper
FMWK =		${.OBJDIR}/CryptoKit.framework
VERS =		${FMWK}/Versions/A
MODULE =	${VERS}/Modules/CryptoKit.swiftmodule

TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET
CFLAGS_C =	-O2 -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} -Wno-incompatible-sysroot \
		-fvisibility=hidden -Wno-shorten-64-to-32
# The experimental features swift-crypto's Package.swift turns on.
SWIFTFLAGS =	-O -parse-as-library -language-mode 5 -target ${TRIPLE} \
		-sdk ${MINKAR_SDKROOT} -runtime-compatibility-version none \
		-enable-experimental-feature Lifetimes \
		-enable-experimental-feature SourceWarningControl \
		-D CRYPTO_IN_SWIFTPM \
		-I ${SOURCES}/CCryptoBoringSSL/include -I ${SOURCES}/CXKCPShims/include \
		-I ${SOURCES}/CXKCP/include -module-cache-path ${.OBJDIR}/module-cache

all: install-cryptokit

${SRC}/.minkar-prepared: ${.CURDIR}/MANIFEST ${.CURDIR}/Makefile
	pristine=$$(${FETCH} ${.CURDIR}/MANIFEST ${CACHE}) && \
	rm -rf ${SRC} ${SRC}.part && mkdir -p ${SRC}.part/Sources && \
	cp -a $$pristine/Sources/CCryptoBoringSSL $$pristine/Sources/CXKCP \
	    $$pristine/Sources/CXKCPShims $$pristine/Sources/CryptoBoringWrapper \
	    $$pristine/Sources/Crypto ${SRC}.part/Sources/ && \
	rsync -cL $$pristine/LICENSE.txt $$pristine/NOTICE.txt ${SRC}.part/ && \
	find ${SRC}.part/Sources/Crypto ${SRC}.part/Sources/CryptoBoringWrapper \
	    -name '*.swift' -exec sed -i -E \
	    -e 's/canImport\(CryptoKit\)/false/g' \
	    -e 's/\bCrypto\.([A-Z])/CryptoKit.\1/g' \
	    -e 's/^import CryptoBoringWrapper$$/@_implementationOnly import CryptoBoringWrapper/' {} + && \
	mv ${SRC}.part ${SRC}
	touch ${.TARGET}

# BoringSSL and the Keccak code: C, C++ and assembly, one object each,
# with -j${JOBS}. BoringSSL's sources are its CMake file's
# add_library(CCryptoBoringSSL ...) list (with the assembly it adds for
# every platform but Windows) and its block for Darwin on x86_64; the
# Keccak code's, CXKCP's add_library list and CXKCPShims's shims.c.
${OBJS}/.built: ${SRC}/.minkar-prepared
	rm -rf ${OBJS} && mkdir -p ${OBJS}
	cd ${SOURCES}/CCryptoBoringSSL && \
	{ awk '/^add_library\(CCryptoBoringSSL STATIC/ { f = 1; next } \
	      f { l = $$0; e = (l ~ /\)[ \t]*$$/); gsub(/[")]/, "", l); sub(/^[ \t]*/, "", l); \
	          sub(/^\$$<\$$<NOT:\$$<PLATFORM_ID:Windows>>:/, "", l); sub(/>$$/, "", l); \
	          if (l != "") print l; if (e) f = 0 }' CMakeLists.txt; \
	  awk '/^if\(CMAKE_SYSTEM_NAME STREQUAL Darwin AND CMAKE_SYSTEM_PROCESSOR MATCHES "amd64[|]x86_64"\)/ \
	      { f = 1; next } f && /^(elseif|endif)/ { f = 0 } \
	      f && /\.S/ { gsub(/[")]/, ""); print $$1 }' CMakeLists.txt; } > ${OBJS}/ssl.list
	test -s ${OBJS}/ssl.list
	cd ${SOURCES}/CCryptoBoringSSL && tr '\n' '\0' < ${OBJS}/ssl.list | \
	    xargs -0 -P ${JOBS} -I % sh -c 'o=${OBJS}/ssl-$$(echo % | tr / _).o; \
	    case % in \
	    *.cc) exec ${TOOLENV} ${TC}/clang++ -c -std=c++17 ${CFLAGS_C} -I include % -o $$o ;; \
	    *.c) exec ${TOOLENV} ${TC}/clang -c -std=c11 ${CFLAGS_C} -I include % -o $$o ;; \
	    *.S) exec ${TOOLENV} ${TC}/clang -c ${CFLAGS_C} -I include % -o $$o ;; \
	    esac'
	cd ${SOURCES}/CXKCP && \
	for f in $$(awk '/^add_library\(CXKCP STATIC/ { f = 1; next } \
	        f && /^\)/ { f = 0 } f { gsub(/"/, ""); print $$1 }' CMakeLists.txt); do \
		${TOOLENV} ${TC}/clang -c -std=c11 ${CFLAGS_C} -I include $$f \
		    -o ${OBJS}/xkcp-$$(echo $$f | tr / _).o || exit 1; \
	done
	${TOOLENV} ${TC}/clang -c -std=c11 ${CFLAGS_C} -I ${SOURCES}/CXKCPShims/include \
	    -I ${SOURCES}/CXKCP/include ${SOURCES}/CXKCPShims/shims.c -o ${OBJS}/xkcp-shims.o
	touch ${.TARGET}

# The Swift wrapper over BoringSSL: a module of its own, for CryptoKit's
# build only (not installed).
${WRAPPER}/CryptoBoringWrapper.o: ${SRC}/.minkar-prepared
	rm -rf ${WRAPPER} && mkdir -p ${WRAPPER}
	cd ${SOURCES}/CryptoBoringWrapper && \
	${TOOLENV} ${TC}/swiftc -frontend -c ${SWIFTFLAGS} -module-name CryptoBoringWrapper \
	    -emit-module-path ${WRAPPER}/CryptoBoringWrapper.swiftmodule \
	    $$(awk '/^add_library\(CryptoBoringWrapper STATIC/ { f = 1; next } \
	        f && /^\)/ { f = 0 } f { gsub(/"/, ""); print $$1 }' CMakeLists.txt) \
	    -o ${.TARGET}
	touch ${.TARGET}

${.OBJDIR}/CryptoKit.o: ${WRAPPER}/CryptoBoringWrapper.o
	rm -rf ${MODULE} && mkdir -p ${MODULE}
	cd ${SOURCES}/Crypto && \
	awk '/^add_library\(Crypto$$/ { f = 1; next } f && /^\)/ { f = 0 } \
	    f { sub(/^[ \t]*"/, ""); sub(/"[ \t]*$$/, ""); print }' CMakeLists.txt > ${.OBJDIR}/crypto.list && \
	test -s ${.OBJDIR}/crypto.list && \
	tr '\n' '\0' < ${.OBJDIR}/crypto.list | xargs -0 \
	${TOOLENV} ${TC}/swiftc -frontend -c ${SWIFTFLAGS} -enable-library-evolution \
	    -module-name CryptoKit -I ${WRAPPER} \
	    -emit-module-path ${MODULE}/${MODTRIPLE}.swiftmodule \
	    -emit-module-interface-path ${MODULE}/${MODTRIPLE}.swiftinterface \
	    -emit-module-doc-path ${MODULE}/${MODTRIPLE}.swiftdoc \
	    -o ${.TARGET}
	# swiftc leaves an unchanged object as it was, with its old date.
	touch ${.TARGET}

# The install name and the compatibility version are what the designated
# apps' binaries load (the symbol inventory, 17 Dec 2026). The current
# version, 1.0.0, has no source: it is Minkar's own value.
${VERS}/CryptoKit: ${.OBJDIR}/CryptoKit.o ${OBJS}/.built ${.CURDIR}/Info.plist
	mkdir -p ${VERS}/Resources
	${TOOLENV} ${TC}/clang -dynamiclib -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -install_name /System/Library/Frameworks/CryptoKit.framework/Versions/A/CryptoKit \
	    -compatibility_version 1.0.0 -current_version 1.0.0 \
	    ${.OBJDIR}/CryptoKit.o ${WRAPPER}/CryptoBoringWrapper.o ${OBJS}/*.o \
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
	rm -rf ${SRC} ${OBJS} ${WRAPPER} ${FMWK} ${.OBJDIR}/*.o ${.OBJDIR}/*.list ${.OBJDIR}/cryptokit-test \
	    ${.OBJDIR}/module-cache

.include <bsd.prog.mk>
