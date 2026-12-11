# Modifications Copyright (c) 2026 The Minkar contributors
.PATH: ${TOOLCHAIN_SRC}/cctools/libmacho

SUBDIR =
MK_WERROR = no
LIB = macho
SRCS = arch.c getsecbyname.c getsegbyname.c swap.c
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-I${TOOLCHAIN_SRC}/dtrace_ctf/include \
	-I${.OBJDIR} -Wno-nullability-completeness \
	-DCPU_TYPE_VEO=255 -DCPU_SUBTYPE_VEO_1=1 -DCPU_SUBTYPE_VEO_2=2 \
	-DCPU_SUBTYPE_VEO_3=3 -DCPU_SUBTYPE_VEO_4=4 -DCPU_SUBTYPE_VEO_ALL=2
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fuse-ld=${LD}


# The headers are copied by content, before anything else is built (.WAIT)
# but not as a prerequisite of the library: unchanged ones keep their
# dates, and nothing is compiled or linked again when nothing changed.
all: prep .WAIT lib${LIB}.dylib

prep: .PHONY
	rsync -rlc ${TOOLCHAIN_SRC}/include/stuff ${TOOLCHAIN_SRC}/include/mach-o ${.OBJDIR}/

lib${LIB}.dylib: lib${LIB}.a
	${CC} -o ${.TARGET} --sysroot=${MINKAR_SDKROOT} -umbrella System \
	  -mmacos-version-min=${MACOS_VERSION_MIN} -shared -dylib \
	  -Wl,-install_name,/usr/lib/system/libmacho.dylib ${LDFLAGS} \
	  -Wl,-current_version,949.0.1 -Wl,-compatibility_version,1.0.0 \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a -lSystem
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.OBJDIR}/${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.OBJDIR}/${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

# Optimised: it was built without any -O.
CFLAGS += -Os
.include <bsd.lib.mk>
