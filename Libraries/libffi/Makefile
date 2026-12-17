# libffi-40 (MIT, LICENSE), Darwin's libffi, as the reference platform has
# it: /usr/lib/libffi.dylib, compatibility version 1.0.0, current version
# 40.0.0 (the version programs record, as LibreOffice's Python _ctypes
# does), and <ffi/ffi.h> in the SDK. Its own pregenerated headers
# (darwin/include) fix the binary interface: a 24-byte closure trampoline
# on x86-64, where upstream libffi 3.5 has 32 (WebKit's libffi 3.5.2 in
# /usr/lib/webkit is a different library). Only the x86-64 sources are
# here; see Libraries/_PROVENANCE.

SUBDIR =
MK_WERROR = no
LIB = ffi
.PATH: ${.CURDIR}/src ${.CURDIR}/src/x86
SRCS = prep_cif.c types.c raw_api.c java_raw_api.c closures.c tramp.c \
	ffi64.c ffiw64.c unix64.S win64.S

CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-I${.CURDIR}/darwin/include -I${.CURDIR}/include -I${.CURDIR}/src/x86
# unix64.S and win64.S include fficonfig.h too.
ACFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-I${.CURDIR}/darwin/include -I${.CURDIR}/include -I${.CURDIR}/src/x86
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-install_name,/usr/lib/libffi.dylib \
	-Wl,-compatibility_version,1.0.0 -Wl,-current_version,40.0.0

MK_MANCOMPRESS = no
MAN =
FFI_HEADERS = ffi.h ffitarget.h ffitarget_x86.h ffitarget_arm64.h \
	ffitarget_armv7.h

all: ${.OBJDIR}/libffi.dylib

${.OBJDIR}/libffi.dylib: lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
		-Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/include/ffi ${SYSROOT_DIR}/usr/lib \
		${SYSROOT_DIR}/usr/share/licenses/libffi-40
	rsync -c ${FFI_HEADERS:S,^,${.CURDIR}/darwin/include/,} ${MINKAR_SDKROOT}/usr/include/ffi/
	rsync -cL ${.OBJDIR}/libffi.dylib ${MINKAR_SDKROOT}/usr/lib/
	rsync -cL ${.OBJDIR}/libffi.dylib ${SYSROOT_DIR}/usr/lib/
	rsync -c ${.CURDIR}/LICENSE ${SYSROOT_DIR}/usr/share/licenses/libffi-40/

.include <bsd.lib.mk>
