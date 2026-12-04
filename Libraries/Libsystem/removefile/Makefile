LIB = removefile
SUBDIR =
SRCS = 	./removefile_random.c \
	./removefile_rename_unlink.c \
	./removefile_sunlink.c \
	./removefile_tree_walker.c \
	./removefile.c
MK_WERROR = no

# NO_QUARANTINE until quarantine.h is implemented; no APFS (out of scope).
CFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -D"VERSION_INFO_PREFIX=__attribute__((visibility(\"hidden\")))" \
        -DNO_QUARANTINE -DMINKAR_NO_APFS=1
CFLAGS += -I${.CURDIR}/../liblaunch -I${MINKAR_SDKROOT}/usr/include \
        -I${MINKAR_SDKROOT}/usr/local/include/kernel

# same version as copyfile
LDFLAGS = -Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib -L${MINKAR_SDKROOT}/usr/lib \
        -L${MINKAR_SDKROOT}/usr/lib/system -Wl,-current_version,85 \
        -Wl,-install_name,/usr/lib/system/libremovefile.dylib -umbrella System \
        -Wl,-compatibility_version,1 -mmacos-version-min=${MACOS_VERSION_MIN} \
        -lsystem_kernel -lsystem_c -lsystem_malloc -ldyld -fuse-ld=${LD}

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -shared -Wl,-dylib -o ${.TARGET} ${OBJS} ${LDFLAGS}
	mkdir -p ${SYSROOT_DIR}/usr/lib/system ${MINKAR_SDKROOT}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/
	rsync -cL ${.CURDIR}/removefile.h ${MINKAR_SDKROOT}/usr/include/
	cd ${.CURDIR} && env PLATFORM=MacOSX DSTROOT=${MINKAR_SDKROOT} \
          bash ${.CURDIR}/xcodescripts/install_files.sh

# Optimised: it was built without any -O.
CFLAGS += -Os
.include <bsd.lib.mk>
