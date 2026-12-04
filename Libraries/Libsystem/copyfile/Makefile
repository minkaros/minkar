LIB = copyfile
SUBDIR =
SRCS = copyfile.c xattr_flags.c
MK_WERROR = no

# NO_QUARANTINE: quarantine.h is not implemented; copyfile.c's own stubs.
CFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -D"VERSION_INFO_PREFIX=__attribute__((visibility(\"hidden\")))" \
        -DNO_QUARANTINE
CFLAGS += -I${.CURDIR}/../liblaunch -I${MINKAR_SDKROOT}/usr/include \
        -I${MINKAR_SDKROOT}/usr/local/include/kernel \
        -I${.CURDIR}/../libsystem_info/membership.subproj

LDFLAGS = -Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib -L${MINKAR_SDKROOT}/usr/lib \
        -L${MINKAR_SDKROOT}/usr/lib/system -Wl,-current_version,240 \
        -Wl,-install_name,/usr/lib/system/libcopyfile.dylib -umbrella System \
        -Wl,-compatibility_version,1 -mmacos-version-min=${MACOS_VERSION_MIN} \
        -lsystem_info -lsystem_asl -lsystem_kernel -lsystem_c -lsystem_malloc \
        -ldispatch -lsystem_blocks -lxpc -ldyld -fuse-ld=${LD}

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -shared -Wl,-dylib -o ${.TARGET} ${OBJS} ${LDFLAGS}
	mkdir -p ${SYSROOT_DIR}/usr/lib/system ${MINKAR_SDKROOT}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/
	cd ${.CURDIR} && rsync -c copyfile.h copyfile_private.h xattr_flags.h \
	  xattr_properties.h ${MINKAR_SDKROOT}/usr/include/
	cd ${.CURDIR} && env PLATFORM=MacOSX DSTROOT=${MINKAR_SDKROOT} \
          bash ${.CURDIR}/xcodescripts/install_files.sh

# Optimised: it was built without any -O.
CFLAGS += -Os
.include <bsd.lib.mk>
