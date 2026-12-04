SUBDIR =
MK_WERROR = no
LIB = xpc
SRCS = mpack.c \
	xpc_array.c \
	xpc_connection.c \
	xpc_dictionary.c \
	xpc_misc.c \
	xpc_pipe.c \
	xpc_type.c \
	xpc_runtime.c \
	xpc_init.c \
	xpc_extras.c \
	xpc_bundle.c \
	xpc_plist.c \
	transports/mach.c

SLF = /System/Library/Frameworks
CFLAGS = -DMACH -D__APPLE__ -g -O2 -fblocks \
	--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-isystem${MINKAR_SDKROOT}/usr/include/c++/v1 \
	-I${.CURDIR} -I${.CURDIR:H}/liblaunch -I${.CURDIR}/../../MiscLibs \
	-I${.CURDIR}/../../openbsm -I${MINKAR_SDKROOT}/usr/local/include \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders \
	-idirafter${MINKAR_SDKROOT}${SLF}/Kernel.framework/Versions/A/PrivateHeaders \
	-include${MINKAR_SDKROOT}/usr/include/stdatomic.h

LDFLAGS = -Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib \
	-mmacos-version-min=${MACOS_VERSION_MIN}  -umbrella System \
	-L${CMAKE_CURRENT_BINARY_DIR}/../../MiscLibs -lsbuf -lnv \
	-L${MINKAR_SDKROOT}/usr/lib -Wl,-upward-lobjc \
	-L${MINKAR_SDKROOT}/usr/lib/system -ldispatch -lsystem_c \
	-lsystem_platform -lsystem_kernel -lsystem_blocks -lsystem_malloc \
	-llaunch -ldyld -lsystem_pthread -lsystem_trace \
	-Wl,-install_name,/usr/lib/system/libxpc.dylib \
	-Wl,-current_version,1738.0.17 \
	-Wl,-compatibility_version,1.0.0

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

.include <bsd.lib.mk>
