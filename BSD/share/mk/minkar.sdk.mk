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

MINKAR_SDK :=		${.PARSEDIR:tA:H}
MINKAR_SDKROOT =	${MINKAR_SDK}/Minkar.sdk
SYSROOT_DIR ?=		${.OBJDIR}/root
.if !defined(MACOS_VERSION_MIN)
MACOS_VERSION_MIN !=	awk '$$1 == "target" { print $$2 }' ${MINKAR_SDK}/BUILDINFO
.endif
CODESIGN ?=		python3 -B ${MINKAR_SDK}/bin/codesign.py
CFLAGS +=		-Wno-incompatible-sysroot
