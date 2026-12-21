# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Swift's overlays for the system's C and Objective-C modules (Phase 3):
# ObjectiveC, Dispatch, CoreFoundation, CoreGraphics and Foundation, from
# Swift 5.4, the last
# release that has them in the open (MANIFEST; our patches in patches/),
# built with the toolchain's Swift 6.0. Each is a library evolution
# module (its .swiftinterface beside the .swiftmodule) next to Darwin's
# in the compiler's resource directory, and a /usr/lib/swift dylib that
# programs link through the module's link name. Built from
# Frameworks/Makefile, after the frameworks whose modules they extend.
#
# The overlays Swift 5.4 does not have, which the designated apps' binaries
# load (17 Dec 2026), are Minkar's own: those whose API the apps call
# (OWN_OVERLAYS, the sources in a directory each, and MinkarStub.swift for
# their noisy stubs), and those the apps load only by their force-load
# symbol (FORCELOAD_OVERLAYS, built from ForceLoad.swift alone). Every
# overlay is built with -autolink-force-load, which makes the compiler
# emit __swift_FORCE_LOAD_$_swift<Name> (as Swift's own build does for
# the overlays of an SDK, stdlib/cmake/modules/AddSwiftStdlib.cmake of
# swift-6.4.2-RELEASE): the apps' binaries import it.
# CoreGraphics's CGFloat and Foundation's NSValue come from gyb templates
# (Swift's gyb, from the same release). Dispatch's and Foundation's
# schedulers and publishers are Combine's (Frameworks/Combine).

SUBDIR =
FETCH =		sh ${ROOT_SOURCE_DIR}/BSD/lib/libdrm/fetch.sh
CACHE ?=	${ROOT_BINARY_DIR:U${.OBJDIR}}/src-cache
TC =		${TOOLCHAIN}/usr/bin
RESOURCE =	${TOOLCHAIN}/usr/lib/swift/macosx
TRIPLE =	x86_64-apple-macosx26.0
MODTRIPLE =	x86_64-apple-macos

PATCHES =	0001-dispatch-without-runtime-headers.patch \
		0002-foundation-without-security.patch \
		0003-foundation-thunks-without-runtime-headers.patch \
		0004-dispatch-work-item-init-flags-block.patch \
		0005-foundation-empty-dictionary-bridge.patch
SRC =		${.OBJDIR}/swift54
DARWIN =	${SRC}/stdlib/public/Darwin
OUT =		${.OBJDIR}/out
SHIMS =		${.OBJDIR}/overlay-shims

# In dependency order.
SWIFT54_OVERLAYS = ObjectiveC Dispatch CoreFoundation CoreGraphics Foundation
# Minkar's own (after Foundation, which some of them import). WebKit and
# Virtualization do not import their framework (WebKit is built after this
# stage; there is no Virtualization), so no module of theirs is installed.
OWN_OVERLAYS =	os UniformTypeIdentifiers Symbols AppKit CoreMedia AVFoundation Network WebKit Virtualization
FORCELOAD_OVERLAYS = CoreAudio CoreImage CoreLocation CoreMIDI Compression IOKit \
		Metal MetalKit ModelIO QuartzCore simd VideoToolbox XPC SafariServices \
		QuickLookUI OSLog Spatial
OVERLAYS =	${SWIFT54_OVERLAYS} ${OWN_OVERLAYS} ${FORCELOAD_OVERLAYS}
# The overlays whose module (.swiftmodule, .swiftinterface) is installed
# for the compiler: those built on their framework's own module. A
# force-load overlay installs none: an empty Swift module would hide its
# framework's.
MODULES =	${SWIFT54_OVERLAYS} os UniformTypeIdentifiers Symbols AppKit CoreMedia AVFoundation Network
SOURCES_ObjectiveC =	ObjectiveC.swift
SOURCES_Dispatch =	Dispatch.swift Block.swift Data.swift IO.swift Private.swift \
			Queue.swift Source.swift Time.swift Schedulers+DispatchQueue.swift
OBJC_Dispatch =		Dispatch.mm
SOURCES_CoreFoundation = CoreFoundation.swift
SOURCES_CoreGraphics =	CoreGraphics.swift Private.swift
GENERATED_CoreGraphics = ${OUT}/CGFloat.swift
SOURCES_Foundation =	AffineTransform.swift Boxing.swift Calendar.swift \
			CharacterSet.swift CheckClass.swift Codable.swift \
			Collections+DataProtocol.swift CombineTypealiases.swift \
			ContiguousBytes.swift \
			Data.swift DataProtocol.swift Date.swift DateComponents.swift \
			DateInterval.swift Decimal.swift DispatchData+DataProtocol.swift \
			FileManager.swift Foundation.swift IndexPath.swift IndexSet.swift \
			JSONEncoder.swift Locale.swift Measurement.swift Notification.swift \
			NSArray.swift NSCoder.swift NSData+DataProtocol.swift NSDate.swift \
			NSDictionary.swift NSError.swift NSExpression.swift \
			NSFastEnumeration.swift NSGeometry.swift NSIndexSet.swift \
			NSItemProvider.swift NSNumber.swift NSObject.swift \
			NSOrderedCollectionDifference.swift NSPredicate.swift NSRange.swift \
			NSSet.swift NSSortDescriptor.swift NSString.swift NSStringAPI.swift \
			NSStringEncodings.swift NSTextCheckingResult.swift NSURL.swift \
			NSUndoManager.swift PersonNameComponents.swift PlistEncoder.swift \
			Pointers+DataProtocol.swift Progress.swift \
			Publishers+KeyValueObserving.swift Publishers+Locking.swift \
			Publishers+NotificationCenter.swift Publishers+Timer.swift \
			Publishers+URLSession.swift ReferenceConvertible.swift \
			Scanner.swift Schedulers+Date.swift Schedulers+OperationQueue.swift \
			Schedulers+RunLoop.swift \
			String.swift TimeZone.swift URL.swift URLCache.swift \
			URLComponents.swift URLRequest.swift URLSession.swift UUID.swift
GENERATED_Foundation =	${OUT}/NSValue.swift
# Minkar's own Swift in an overlay (in ${.CURDIR}/<overlay>): API the
# header cannot name, and API 21's asynchronous API.
MINKAR_Foundation =	FileHandle.swift AsyncBytes.swift URLSession+Async.swift \
			CodableWithConfiguration.swift FormatStyle.swift SortComparator.swift \
			AttributedString.swift LocalizationValue.swift \
			Predicate.swift LocalizedStringResource.swift URLPaths.swift
EXTRA_Foundation =	${.CURDIR}/MinkarStub.swift
FLAGS_Foundation =	-I ${.CURDIR}/shims
# What the apps' binaries import that Swift 5.4's overlays do not export
# under that name (~/importados-swift.tsv, 17 Dec 2026).
MINKAR_CoreGraphics =	CGAffineTransformABI.swift
OBJC_Foundation =	DataThunks.m
# Dispatch.mm is written for ARC, DataThunks.m for manual retain and release.
OBJCFLAGS_Dispatch =	-fobjc-arc
OBJCFLAGS_Foundation =	-fno-objc-arc
FLAGS_ObjectiveC =	-disable-objc-attr-requires-foundation-module
LIBS_ObjectiveC =	-lobjc
# Dispatch retains the blocks it is given: CoreFoundation makes them
# Objective-C objects (CFObjCClasses.c).
LIBS_Dispatch =		-lobjc -framework CoreFoundation -framework Combine
# CGFloat: binaries built against a later SDK look it up here
# (CoreFoundation/libswiftCoreGraphics.tbd).
LIBS_CoreFoundation =	-framework CoreFoundation \
			-Wl,-reexport_library,${.CURDIR}/CoreFoundation/libswiftCoreGraphics.tbd
LIBS_CoreGraphics =	-framework CoreGraphics -framework CoreFoundation
LIBS_Foundation =	-framework Foundation -framework CoreFoundation -framework Combine -lobjc \
			-lswiftObjectiveC -lswiftDispatch -lswiftCoreFoundation \
			-lswiftCoreGraphics

# Minkar's own overlays: their sources (in ${.CURDIR}/<overlay>), and what
# they link. _MinkarOverlaySupport and _MinkarUTTypeObjC (shims/) are
# imported @_implementationOnly, for building them only.
MINKAR_os =		os.swift
MINKAR_UniformTypeIdentifiers = UTType.swift
# Symbols (group cr/cyberduck-skim-swift, 19 Dec 2026): a module of its
# own, which Symbols.framework re-exports (Frameworks/Symbols).
MINKAR_Symbols =	Symbols.swift
MINKAR_AppKit =		AppKit.swift AppKitBadges.swift
MINKAR_CoreMedia =	CMTime.swift
MINKAR_AVFoundation =	AVAsyncProperty.swift
MINKAR_Network =	Endpoint.swift Protocols.swift Connection.swift Listener.swift Browser.swift \
			Framer.swift Proxy.swift
MINKAR_WebKit =		WebKit.swift
MINKAR_Virtualization =	Virtualization.swift
.for o in ${OWN_OVERLAYS}
EXTRA_${o} =	${.CURDIR}/MinkarStub.swift
FLAGS_${o} +=	-I ${.CURDIR}/shims
.endfor
.for o in ${FORCELOAD_OVERLAYS}
EXTRA_${o} =	${.CURDIR}/ForceLoad.swift
.endfor
LIBS_os =		-lobjc
LIBS_UniformTypeIdentifiers = -framework UniformTypeIdentifiers -framework CoreServices \
			-framework Foundation -framework CoreFoundation -lobjc -lswiftFoundation
LIBS_AppKit =		-framework AppKit -framework Foundation -framework CoreGraphics -lobjc \
			-lswiftFoundation -lswiftCoreGraphics -lswiftSymbols
LIBS_CoreMedia =	-framework CoreMedia
LIBS_AVFoundation =	-framework AVFoundation -framework CoreMedia -framework Foundation -lobjc \
			-lswiftFoundation -lswift_Concurrency
# Network: on Network.framework's private C API (shims/MinkarNetwork.h);
# WebKit's proxy configurations are its ProxyConfiguration.
LIBS_Network =		-framework Network -framework Foundation -lobjc -lswiftFoundation -lswiftDispatch
LIBS_WebKit =		-framework Foundation -lobjc -lswiftFoundation -lswift_Concurrency -lswiftNetwork
LIBS_Virtualization =	-framework Foundation -lobjc -lswiftFoundation

TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET

all: install-overlays

${SRC}/.minkar-patches: ${PATCHES:S,^,${.CURDIR}/patches/,} ${.CURDIR}/MANIFEST ${.CURDIR}/Makefile
	pristine=$$(${FETCH} ${.CURDIR}/MANIFEST ${CACHE}) && \
	rm -rf ${SRC} ${SRC}.part && mkdir -p ${SRC}.part/stdlib/public && \
	cp -a $$pristine/stdlib/public/Darwin $$pristine/stdlib/public/SwiftShims \
	    ${SRC}.part/stdlib/public/ && \
	mkdir -p ${SRC}.part/utils && \
	cp -a $$pristine/utils/gyb.py $$pristine/utils/SwiftIntTypes.py \
	    $$pristine/utils/gyb_foundation_support.py ${SRC}.part/utils/ && \
	for p in ${PATCHES}; do \
		patch -s -p1 -d ${SRC}.part < ${.CURDIR}/patches/$$p || exit 1; \
	done && \
	mv ${SRC}.part ${SRC}
	cat ${.ALLSRC} | cksum > ${.TARGET}

# The overlays' sources come from the fetched and patched tree above.
.for o in ${OVERLAYS}
${SOURCES_${o}:S,^,${DARWIN}/${o}/,}: ${SRC}/.minkar-patches
.endfor

# Each overlay imports the ones before it in OVERLAYS (Foundation uses
# CoreGraphics's CGFloat), also with -j.
_prev =
.for o in ${OVERLAYS}
.if !empty(_prev)
${OUT}/${o}.o: ${OUT}/${_prev}.o
# And links against them: each references their force-load symbols, which
# only the libraries in ${OUT} (searched first) are sure to have.
${OUT}/libswift${o}.dylib: ${OUT}/libswift${_prev}.dylib
.endif
_prev := ${o}
.endfor

# The overlays' own C headers (imported @_implementationOnly: only for
# building them). System modules, as in Swift's resource directory: their
# NSUInteger is Swift's Int.
${SHIMS}/module.modulemap: ${SRC}/.minkar-patches
	rm -rf ${SHIMS} && mkdir -p ${SHIMS}
	rsync -cL ${SRC}/stdlib/public/SwiftShims/*OverlayShims.h ${SRC}/stdlib/public/SwiftShims/CF*Shims.h \
	    ${SRC}/stdlib/public/SwiftShims/NS*Shims.h \
	    ${SRC}/stdlib/public/SwiftShims/FoundationShimSupport.h ${SHIMS}/
	awk '/^module _Swift[A-Za-z]*OverlayShims/,/^}/' \
	    ${SRC}/stdlib/public/SwiftShims/module.modulemap | \
	    sed 's/^\(module _Swift[A-Za-z]*OverlayShims\) {/\1 [system] {/' > ${.TARGET}

${OUT}/CGFloat.swift: ${SRC}/.minkar-patches
	mkdir -p ${OUT}
	PYTHONPATH=${SRC}/utils python3 ${SRC}/utils/gyb.py -DCMAKE_SIZEOF_VOID_P=8 \
	    --line-directive '' -o ${.TARGET} ${DARWIN}/CoreGraphics/CGFloat.swift.gyb

${OUT}/NSValue.swift: ${SRC}/.minkar-patches
	mkdir -p ${OUT}
	PYTHONPATH=${SRC}/utils python3 ${SRC}/utils/gyb.py -DCMAKE_SIZEOF_VOID_P=8 \
	    --line-directive '' -o ${.TARGET} ${DARWIN}/Foundation/NSValue.swift.gyb

# What each overlay's compile writes besides its object: its module, but
# for the force-load overlays, whose empty module in ${OUT} (on the others'
# search path) would hide its framework's module from them.
.for o in ${OVERLAYS}
.if empty(FORCELOAD_OVERLAYS:M${o})
EMIT_${o} =	-emit-module-path ${OUT}/${o}.swiftmodule/${MODTRIPLE}.swiftmodule \
		-emit-module-interface-path ${OUT}/${o}.swiftmodule/${MODTRIPLE}.swiftinterface \
		-emit-module-doc-path ${OUT}/${o}.swiftmodule/${MODTRIPLE}.swiftdoc
.endif
.endfor

# Each overlay's compatibility version is 1, as Swift's own build gives
# every library of its standard library and overlays on Darwin
# (stdlib/cmake/modules/AddSwiftStdlib.cmake of swift-6.4.2-RELEASE,
# "LINKER:-compatibility_version,1"); designated apps ask for 1.0.0
# (iTerm2, IINA). The current version stays unset: it has no source yet.
.for o in ${OVERLAYS}
${OUT}/${o}.o: ${SHIMS}/module.modulemap ${SOURCES_${o}:S,^,${DARWIN}/${o}/,} ${GENERATED_${o}} ${.CURDIR}/Makefile \
	    ${MINKAR_${o}:S,^,${.CURDIR}/${o}/,} ${EXTRA_${o}}
	${EMIT_${o}:Dmkdir -p ${OUT}/${o}.swiftmodule}
	${TOOLENV} ${TC}/swiftc -frontend -c -O -parse-as-library -enable-library-evolution -language-mode 5 \
	    -module-name ${o} -module-link-name swift${o} -autolink-force-load -target ${TRIPLE} \
	    -sdk ${MINKAR_SDKROOT} -runtime-compatibility-version none \
	    -I ${SHIMS} -I ${OUT} -module-cache-path ${.OBJDIR}/module-cache ${FLAGS_${o}} \
	    ${EMIT_${o}} ${SOURCES_${o}:S,^,${DARWIN}/${o}/,} ${GENERATED_${o}} \
	    ${MINKAR_${o}:S,^,${.CURDIR}/${o}/,} ${EXTRA_${o}} -o ${.TARGET}

${OUT}/libswift${o}.dylib: ${OUT}/${o}.o ${.CURDIR}/Makefile
	cd ${OUT} && for m in ${OBJC_${o}}; do \
		${TOOLENV} ${TC}/clang -c -O2 ${OBJCFLAGS_${o}} -target ${TRIPLE} \
		    -isysroot ${MINKAR_SDKROOT} -Wno-incompatible-sysroot \
		    ${DARWIN}/${o}/$$m -o ${o}-$${m%.*}.o || exit 1; \
	done
	${TOOLENV} ${TC}/clang -dynamiclib -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -install_name /usr/lib/swift/libswift${o}.dylib -compatibility_version 1 \
	    ${OUT}/${o}.o ${OBJC_${o}:R:S,^,${OUT}/${o}-,:S,$,.o,} \
	    -L${OUT} -L${MINKAR_SDKROOT}/usr/lib/swift ${LIBS_${o}} -o ${.TARGET}
.endfor

${OUT}/libswiftCoreFoundation.dylib: ${.CURDIR}/CoreFoundation/libswiftCoreGraphics.tbd

install-overlays: .PHONY ${OVERLAYS:S,^,${OUT}/libswift,:S,$,.dylib,}
	mkdir -p ${SYSROOT_DIR}/usr/lib/swift ${MINKAR_SDKROOT}/usr/lib/swift ${RESOURCE} \
	    ${SYSROOT_DIR}/usr/share/swift
.for o in ${OVERLAYS}
	install -C -m 0755 ${OUT}/libswift${o}.dylib ${SYSROOT_DIR}/usr/lib/swift/
	install -C -m 0755 ${OUT}/libswift${o}.dylib ${MINKAR_SDKROOT}/usr/lib/swift/
	rm -rf ${RESOURCE}/${o}.swiftmodule
.endfor
# The stub Foundation's install leaves until this overlay is built
# (Frameworks/Foundation/libswiftFoundation.tbd) would hide it.
	rm -f ${MINKAR_SDKROOT}/usr/lib/swift/libswiftFoundation.tbd
# And AppKit's (Frameworks/AppKit/libswiftAppKit.tbd).
	rm -f ${MINKAR_SDKROOT}/usr/lib/swift/libswiftAppKit.tbd
.for o in ${MODULES}
	rsync -rlc ${OUT}/${o}.swiftmodule ${RESOURCE}/
.endfor

# network-test (Network/test/): the Network overlay as an app uses it,
# installed in the image's /usr/local/bin.
all: install-network-test
${.OBJDIR}/network-test: ${.CURDIR}/Network/test/network-test.swift ${OUT}/libswiftNetwork.dylib
	${TOOLENV} ${TC}/swiftc -frontend -c -O -runtime-compatibility-version none \
	    -target ${TRIPLE} -sdk ${MINKAR_SDKROOT} -module-name main -I ${OUT} \
	    -module-cache-path ${.OBJDIR}/module-cache \
	    ${.CURDIR}/Network/test/network-test.swift -o ${.TARGET}.o
	${TOOLENV} ${TC}/clang -target ${TRIPLE} -isysroot ${MINKAR_SDKROOT} \
	    -fuse-ld=${TC}/ld64 -Wno-incompatible-sysroot \
	    -L${OUT} -L${MINKAR_SDKROOT}/usr/lib/swift \
	    ${.TARGET}.o -Wl,-rpath,/usr/lib/swift -o ${.TARGET}

install-network-test: .PHONY ${.OBJDIR}/network-test
	mkdir -p ${SYSROOT_DIR}/usr/local/bin
	install -C -m 0755 ${.OBJDIR}/network-test ${SYSROOT_DIR}/usr/local/bin/network-test

clean: .PHONY
	rm -rf ${SRC} ${SHIMS} ${OUT} ${.OBJDIR}/module-cache ${.OBJDIR}/network-test*

.include <bsd.prog.mk>
