MK_WERROR = no
FRAMEWORK = QuartzCore
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.2.0
SUBDIR =

SRCS= \
	CAAnimation.m \
	CAAnimationGroup.m \
	CABase.m \
	CABasicAnimation.m \
	CAConstraintLayoutManager.m \
	CAEmitterCell.m \
	CAEmitterLayer.m \
	CAGradientLayer.m \
	CAKeyframeAnimation.m \
	CASpringAnimation.m \
	CALayer.m \
	CAAnimationEvaluation.m \
	CAYUVImage.c \
	CAShapeLayer.m \
	CALayerContext.m \
	CAMetalLayer.m \
	CAOpenGLLayer.m \
	CAMediaTimingFunction.m \
	CAPropertyAnimation.m \
	CARenderer.m \
	CATransaction.m \
	CATransactionGroup.m \
	CATransform3D.m \
	CATransition.m \
	CAValueFunction.m \
	CAWindowOpenGLContext.m \
	CATransformLayer.m \
	CAEDRMetadata.m \
	CAMetalDisplayLink.m \
	CADisplayLink.m \
	CAContext.m

HEADERS= \
	CAAction.h \
	CAAnimation.h \
	CAAnimationGroup.h \
	CABase.h \
	CABasicAnimation.h \
	CAConstraintLayoutManager.h \
	CAEmitterCell.h \
	CAEmitterLayer.h \
	CAGradientLayer.h \
	CAKeyframeAnimation.h \
	CASpringAnimation.h \
	CALayer.h \
	CAShapeLayer.h \
	CAMetalLayer.h \
	CAOpenGLLayer.h \
	CAMediaTiming.h \
	CAMediaTimingFunction.h \
	CAPropertyAnimation.h \
	CARenderer.h \
	CATransaction.h \
	CATransform3D.h \
	CATransition.h \
	CAValueFunction.h \
	CATransformLayer.h \
	CAEDRMetadata.h \
	CAMetalDisplayLink.h \
	CADisplayLink.h \
	CoreAnimation.h \
	CoreImage.h \
	CoreVideo.h \
	QuartzCore.h

RESOURCES_FILES = Info.plist
RESOURCES_DIRS = English.lproj

# Optimised: it was built without any -O (the compositor's hot paths).
CFLAGS = -O2 -I${.CURDIR:H} -fblocks -F${MINKAR_SDKROOT}/System/Library/PrivateFrameworks
# The YCbCr conversion runs for every pixel of every video frame shown.
CFLAGS.CAYUVImage.c = -O2
LDFLAGS = -framework IOSurface \
	-F${MINKAR_SDKROOT}/System/Library/PrivateFrameworks -framework SkyLight \
	-framework OpenGL -framework Onyx2D -framework CoreGraphics \
	-F${MINKAR_SDKROOT}/System/Library/Frameworks -Wl,-reexport_framework,CoreImage \
	-framework Foundation -framework CoreFoundation -lobjc

fmwk-install-hook:
.for dir in ${MINKAR_SDKROOT}/System/Library/Frameworks/ ${SYSROOT_DIR}/System/Library/Frameworks/
	mkdir -p ${dir}
	rsync -rlc --delete ${.OBJDIR}/${FRAMEWORK}.framework ${dir}
.endfor

# Not part of the public API: under PrivateHeaders, where <QuartzCore/...> finds
# them inside the tree and the published SDK does not have them.
PRIVATE_HEADERS = \
	CADisplayLinkPrivate.h \
	CALayerContext.h \
	CAMetalLayerPrivate.h \
	CATransactionGroup.h \
	CAWindowOpenGLContext.h

.include <minkar.framework.mk>
