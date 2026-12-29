SUBDIR =
MK_WERROR = no
FRAMEWORK=CoreGraphics
FMWK_COMPAT_VERSION = 64.0.0

SRCS= \
	CGAffineTransform.m \
	CGTypeIDs.m \
	CGBitmapContext.m \
	CGColor.m \
	CGColorSpace.m \
	CGColorSpaceICC.c \
	CGContext.m \
	CGDataConsumer.m \
	CGPSConverter.m \
	CGDataProvider.m \
	CGDirectDisplay.m \
	CGDisplayStream.m \
	CGEvent.m \
	CGFont.m \
	CGFunction.m \
	CGGeometry.m \
	CGGeometryDictionary.c \
	CGGradient.m \
	CGImage.m \
	CGImageDestination.m \
	CGImageProperties.m \
	CGImageSource.m \
	CGLPixelSurface.m \
	CGLayer.m \
	CGPDFContext.m \
	CGPDFDocument.m \
	CGPDFObjects.m \
	CGPDFPage.m \
	CGPath.m \
	CGPattern.m \
	CGShading.m \
	CGWindowList.m \

HEADERS= \
	CGAffineTransform.h \
	CGBitmapContext.h \
	CGColor.h \
	CGColorSpace.h \
	CGContext.h \
	CGDataConsumer.h \
	CGPSConverter.h \
	CGDataProvider.h \
	CGDirectDisplay.h \
	CGError.h \
	CGEvent.h \
	CGFont.h \
	CGFunction.h \
	CGGeometry.h \
	CGGradient.h \
	CGImage.h \
	CGImageDestination.h \
	CGImageProperties.h \
	CGImageSource.h \
	CGLayer.h \
	CGPDFContext.h \
	CGPDFDocument.h \
	CGPDFObject.h \
	CGPDFArray.h \
	CGPDFDictionary.h \
	CGPDFString.h \
	CGPDFStream.h \
	CGPDFPage.h \
	CGPath.h \
	CGPattern.h \
	CGShading.h \
	CGWindow.h \
	CGWindowLevel.h \
	CoreGraphics.h \
	CoreGraphicsExport.h \
	CoreText.h

RESOURCES=Info.plist
# Optimised: it was built without any -O.
CFLAGS+= -O2
CFLAGS+= -I${.CURDIR:H}/OpenGL -I${.CURDIR:H} -I${.OBJDIR:H} -fblocks \
	-I${.CURDIR}/Foundation/Headers -I${.OBJDIR} \
	-I${ROOT_SOURCE_DIR}/CoreServices -Wno-implicit-function-declaration \
	-F${MINKAR_SDKROOT}/System/Library/PrivateFrameworks
LDFLAGS+= -framework Onyx2D -framework CoreFoundation -framework OpenGL \
	-F${MINKAR_SDKROOT}/System/Library/PrivateFrameworks -framework SkyLight \
	-framework IOSurface

all: copy-headers libCoreGraphics.a

copy-headers:
	# -n: replace the link; plain -sf follows it and drops a self-link in
	# OpenGL/include.
	ln -sfn ${.CURDIR:H}/OpenGL/include ${.OBJDIR}/OpenGL

fmwk-install-hook:
.for dir in ${MINKAR_SDKROOT}/System/Library/Frameworks/ ${SYSROOT_DIR}/System/Library/Frameworks/
	mkdir -p ${dir}
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${dir}
.endfor

# Not part of the public API: under PrivateHeaders, where <CoreGraphics/...> finds
# them inside the tree and the published SDK does not have them.
PRIVATE_HEADERS = CGConversions.h CGLPixelSurface.h

.include <minkar.framework.mk>
