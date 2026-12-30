# Applications built outside the tree, against the published SDK
# (tools/sdk/package.py). minkar.app.mk includes this when the tree's top
# Makefile has not set the variables:
#
#   bmake -m <minkar-sdk>/mk TOOLCHAIN=<Default.xctoolchain>
#
# Variables:
#   TOOLCHAIN           the pinned release of minkar-toolchain (required)
#   SYSROOT_DIR         where the bundle is installed (default: the object
#                       directory's root)
#   MACOS_VERSION_MIN   the deployment target (default: the SDK's)
#   SWIFT_SRCS          Swift sources, if any (see below)

MINKAR_SDK :=		${.PARSEDIR:tA:H}
MINKAR_SDKROOT =	${MINKAR_SDK}/Minkar.sdk
SYSROOT_DIR ?=		${.OBJDIR}/root
.if !defined(MACOS_VERSION_MIN)
MACOS_VERSION_MIN !=	awk '$$1 == "target" { print $$2 }' ${MINKAR_SDK}/BUILDINFO
.endif
CODESIGN ?=		python3 -B ${MINKAR_SDK}/bin/codesign.py
CFLAGS +=		-Wno-incompatible-sysroot

# Swift: SWIFT_SRCS, compiled as one module (named MODULE, the application's
# name by default) by the version of Swift BUILDINFO declares, whose compiler
# reads the SDK's interfaces. The compiler looks for clang's own headers in
# its resource directory, and the toolchain has none for this system: one is
# made here with only that, and the rest (the modules, the shims) comes from
# the SDK.
.if defined(SWIFT_SRCS) && !empty(SWIFT_SRCS)
SWIFTC ?=		${TOOLCHAIN}/usr/bin/swiftc
MODULE ?=		${APP:S/-/_/g}
SWIFT_RESOURCES =	${.OBJDIR}/swift-resources
SWIFT_MODULE_CACHE ?=	${.OBJDIR}/swift-module-cache
SWIFTFLAGS +=		-O -wmo -module-name ${MODULE} -sdk ${MINKAR_SDKROOT} \
			-target x86_64-apple-macosx${MACOS_VERSION_MIN} \
			-resource-dir ${SWIFT_RESOURCES} \
			-module-cache-path ${SWIFT_MODULE_CACHE}
# The one object takes the first source's name, as bsd.prog.mk expects.
SRCS +=			${SWIFT_SRCS:[1]}
SWIFT_OBJECT =		${SWIFT_SRCS:[1]:T:R}.o
LDFLAGS +=		-L${MINKAR_SDKROOT}/usr/lib/swift
${SWIFT_OBJECT}: ${SWIFT_SRCS}
	@want=$$(sed -n 's/^swift \([^ ]*\) .*/\1/p' ${MINKAR_SDK}/BUILDINFO); \
	    ${SWIFTC} -target x86_64-apple-macosx${MACOS_VERSION_MIN} -version 2>&1 | grep -q "Swift version $$want " || \
	    { echo "minkar.sdk.mk: this SDK needs Swift $$want: ${SWIFTC} is another"; exit 1; }
	mkdir -p ${SWIFT_RESOURCES}
	ln -sfn $$(${CC} -print-resource-dir) ${SWIFT_RESOURCES}/clang
	${SWIFTC} ${SWIFTFLAGS} -c ${.ALLSRC:M*.swift} -o ${.TARGET}
.endif
