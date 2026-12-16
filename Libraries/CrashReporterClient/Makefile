MK_WERROR = no
LIB = CrashReporterClient
SRCS = CRClient.c CRClientCPP.cpp
OBJS = ${SRCS:S/.c$/.o/:S/.cpp$/.o/}
CFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -Wno-nullability-completeness
LDFLAGS =
SUBDIR =

all: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.a: ${OBJS}
	rm -f ${.TARGET}
	mkdir -p ${.TARGET:H} ${MINKAR_SDKROOT}/usr/local/lib
	${AR} rcs ${.TARGET} CRClientCPP.o CRClient.o
	# In usr/local/lib, as Darwin 25's SDK has it: ld64 takes a .tbd beside
	# a .a for the .a, and usr/lib/system has the bootstrap stub's.
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/local/lib/

${.OBJDIR}/lib${LIB}.dylib: ${.OBJDIR}/lib${LIB}.a ${.CURDIR}/Makefile
	${CC} -o ${.TARGET} -shared -dylib -umbrella System -nostdlib \
	  -Wl,-install_name,/usr/lib/system/libCrashReporterClient.dylib \
	  -Wl,-compatibility_version,1.0.0 \
	  -Wl,-current_version,1.0.0 -L${MINKAR_SDKROOT}/usr/lib/system \
          -lsystem_c -lsystem_platform -ldyld \
	  -mmacos-version-min=${MACOS_VERSION_MIN} \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	mkdir -p ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

.include <bsd.lib.mk>
