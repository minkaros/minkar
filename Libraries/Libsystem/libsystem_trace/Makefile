SUBDIR =
MK_WERROR = no
LIB = system_trace
SRCS = log.c signpost.c init.c activity.c format.c stub.c logd_client.c

SLF = /System/Library/Frameworks
CFLAGS = -Os -fno-builtin -mmacos-version-min=${MACOS_VERSION_MIN} --sysroot=${MINKAR_SDKROOT} \
	-ObjC -x objective-c -fblocks \
	-DNUL=\'\0\' -Wno-nullability-completeness \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-I${.CURDIR}/xnu-6153 \
	-idirafter${XNU_USERLAND}/libkern \
	-I${ROOT_SOURCE_DIR}/Frameworks \
	-I${MINKAR_SDKROOT}/usr/include \
	-I${MINKAR_SDKROOT}${SLF}/System.framework/PrivateHeaders


LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-install_name,/usr/lib/system/libsystem_trace.dylib \
	-Wl,-current_version,1147.0.3 -Wl,-compatibility_version,1 \
	-L${MINKAR_SDKROOT}/usr/lib/system -L${MINKAR_SDKROOT}/usr/lib \
	-umbrella System -Wl,-upward-lobjc -lsystem_c -lsystem_platform \
        -ldispatch -ldyld

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system
	mkdir -p ${MINKAR_SDKROOT}/usr/include/os
	# The public os/log.h is xnu's (os_log, os_log_error...); this
	# library's own log.h only adds to it, for its own build.
	rsync -cL ${XNU_USERLAND}/libkern/os/log.h ${MINKAR_SDKROOT}/usr/include/os
	rsync -cL ${.CURDIR}/activity.h ${MINKAR_SDKROOT}/usr/include/os
	rsync -cL ${.CURDIR}/signpost.h ${MINKAR_SDKROOT}/usr/include/os/signpost.h
	mkdir -p ${MINKAR_SDKROOT}/usr/local/include/minkar
	rsync -cL ${.CURDIR}/stub.h ${MINKAR_SDKROOT}/usr/local/include/minkar
	rsync -cL ${.CURDIR}/logd_message.h ${MINKAR_SDKROOT}/usr/local/include/minkar

.include <bsd.lib.mk>
