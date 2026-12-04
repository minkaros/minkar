SUBDIR =
MK_WERROR = no
LIB = system_darwin
# libdarwin from Libc-1752 (Darwin 25), in ../libsystem_c/libdarwin, and
# Minkar's own system_version.c.
LIBDARWIN = ${.CURDIR:H}/libsystem_c/libdarwin
.PATH: ${LIBDARWIN}
SRCS = bsd.c \
	system_version.c \
	minkar/trace_upcall.c \
	ctl.c \
	dirstat.c \
	dirstat_collection.c \
	err.c \
	exception.c \
	init.c \
	mach.c \
	stdio.c \
	stdlib.c \
	string.c \
	variant.c

SLF = /System/Library/Frameworks
.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"
CFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-DTARGET_OS_BRIDGE=0 -D__DARWIN_UNIX03 -Dguardid_t=uint64_t \
	-D_LIBC_NO_FEATURE_VERIFICATION -DDARWIN_BUILDING_LIBSYSTEM_DARWIN \
	-DOS_CRASH_ENABLE_EXPERIMENTAL_LIBTRACE -DMAC_OS_X_VERSION_MIN_REQUIRED=1150 \
	-Wno-implicit-function-declaration -Wno-nullability-completeness \
	-Wno-int-conversion -Wno-implicit-int \
	-I${.CURDIR:H}/libsystem_c/include \
	-I${.CURDIR:H}/libsystem_c/locale \
	-I${.CURDIR:H}/libsystem_c/locale/FreeBSD \
	-I${.CURDIR:H}/libsystem_c/stdtime/FreeBSD \
	-I${.CURDIR:H}/libsystem_c \
	-I${.CURDIR:H}/liblaunch \
	-I${LIBDARWIN} -I${LIBDARWIN}/h -I${.CURDIR}/minkar \
	-I${.CURDIR:H}/libsystem_trace/xnu-6153 ${D25_CFLAGS} \
	-I${.CURDIR:H}/private \
	-I${.CURDIR}/../../openbsm \
	-I${XNU_SOURCE_DIR}/libsyscall/wrappers/spawn \
	-I${XNU_SOURCE_DIR}/libsyscall/wrappers/libproc \
	-I${XNU_SOURCE_DIR}/libkern \
	-I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders \
	-idirafter ${XNU_SOURCE_DIR}/bsd \
	-include${MINKAR_SDKROOT}/usr/include/os/availability.h \
	-include${.CURDIR}/../../openbsm/sys/bsm/audit.h

LDFLAGS = --target=${CpuArch}-apple-darwin -Wl,-syslibroot,${MINKAR_SDKROOT} \
	-mmacos-version-min=${MACOS_VERSION_MIN} -nostdlib -nodefaultlibs \
	-Wl,-current_version,10.15.0 -Wl,-compatibility_version,1.0.0 \
	-Wl,-search_paths_first -umbrella System \
	-Wl,-install_name,/usr/lib/system/libsystem_darwin.dylib \
	-L${MINKAR_SDKROOT}/usr/lib/system -lsystem_kernel \
	-L${.OBJDIR}/../../dyld -ldyld -lsystem_malloc -lsystem_platform \
	-lsystem_pthread -lsystem_c -lunwind -ldyld -lm -ldispatch -lxpc

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: headers lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

headers:
	mkdir -p ${MINKAR_SDKROOT}/usr/local/include/os
	rsync -cL ${LIBDARWIN}/h/*.h ${MINKAR_SDKROOT}/usr/local/include/os/
.for path in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${path}/System/Library/CoreServices
	rsync -cL ${LIBDARWIN}/AppleFactoryVariant.plist \
	  ${LIBDARWIN}/AppleInternalVariant.plist \
	  ${path}/System/Library/CoreServices/
.endfor

# Optimised: it was built without any -O.
CFLAGS += -Os
${SRCS:R:S/$/.o/}: ${SDK25}/.stamp-${.CURDIR:T}
CFLAGS.variant.o = -include ${.CURDIR}/minkar/libkernel_private.h
.include <bsd.lib.mk>
