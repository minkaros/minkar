FRAMEWORK = OpenGL
FMWK_COMPAT_VERSION = 1.0.0

SUBDIR =
MK_INSTALLLIB = no
MK_WERROR = no

# Core OpenGL (CGL): hardware independent; rendering lives in drivers
# registered through CGLDriver.h.
SRCS = \
	CGLContext.c \
	CGLDriverRegistry.c \
	CGLGlobal.c \
	CGLMesaDriver.c \
	CGLNullDriver.c \
	CGLPBuffer.c \
	CGLPixelFormat.c \
	CGLSurface.c \
	GLDispatch.gen.c

HEADERS = \
	include/CGLCurrent.h \
	include/CGLDevice.h \
	include/CGLIOSurface.h \
	include/CGLRenderers.h \
	include/CGLTypes.h \
	include/OpenGL.h \
	include/gltypes.h \
	include/gl.h \
	include/gl3.h \
	include/gl3ext.h \
	include/glcorearb.h \
	include/glext.h \
	include/glmesa.h \
	include/egl.h \
	include/eglext.h \
	include/eglextchromium.h \
	include/eglexternalplatform.h \
	include/eglexternalplatformversion.h \
	include/eglmesaext.h \
	include/eglplatform.h \
	include/khrplatform.h

# Minkar-private: driver interface and AppKit/QuartzCore extensions.
PRIVATE_HEADERS = \
	include/CGLDriver.h \
	include/CGLPrivate.h

RESOURCES = Info.plist

# <OpenGL/...> must resolve to these sources, not to the SDK copy from a
# previous build; the symlink is made at parse time, before any compile.
INCLUDE_ROOT != mkdir -p ${.OBJDIR}/include-root && \
	ln -sfn ${.CURDIR}/include ${.OBJDIR}/include-root/OpenGL && \
	echo ${.OBJDIR}/include-root
CFLAGS = -I${INCLUDE_ROOT} -I${.CURDIR} -std=gnu17 -fvisibility=hidden
# The Mesa renderer's IOSurface textures (CGLTexImageIOSurface2D).
LDFLAGS = -framework IOSurface -framework CoreFoundation

# GL entry points (GLDispatch.gen.[ch]) are generated from the vendored
# headers and committed; regenerate after updating include/glmesa.h or
# include/glext.h.
regen-dispatch:
	python3 -B ${.CURDIR}/tools/gen_gl_dispatch.py ${.CURDIR}/include ${.CURDIR}

# Libraries/libGL.dylib: the GL entry points by the path of the library,
# for programs that dlopen it (see libGL.c). Built after the framework.
_GL_LIBDIR =	${.OBJDIR}/${FRAMEWORK}.framework/Versions/A/Libraries
_GL_LIB =	${_GL_LIBDIR}/libGL.dylib

fmwk-install-hook:
	mkdir -p ${_GL_LIBDIR}
	${CC} ${CFLAGS} -shared -dylib -o ${_GL_LIB} ${.CURDIR}/libGL.c \
	  -install_name /System/Library/Frameworks/OpenGL.framework/Versions/A/Libraries/libGL.dylib \
	  -compatibility_version 1.0.0 -current_version 1.0.0 \
	  -F${.OBJDIR} -Wl,-reexport_framework,${FRAMEWORK}
	ln -sfn Versions/A/Libraries ${.OBJDIR}/${FRAMEWORK}.framework/Libraries
.for dir in ${MINKAR_SDKROOT}/System/Library/Frameworks/ ${SYSROOT_DIR}/System/Library/Frameworks/
	mkdir -p ${dir}
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${dir}
.endfor

# Optimised: it was built without any -O.
CFLAGS += -O2
.include <minkar.framework.mk>
