# Modifications Copyright (c) 2026 The Minkar contributors
MK_WERROR = no

LIB = System.B
SRCS = init.c CompatibilityHacks.c stubs.c responsibility.c

# init.c includes <xpc/private.h>, whose <xpc/xpc.h> includes <launch.h>:
# liblaunch installs it in the SDK only after libSystem's own objects are
# built, so in a build from scratch it comes from liblaunch's source
# (-idirafter below).
CFLAGS = --sysroot=${MINKAR_SDKROOT} -w \
	-mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wno-implicit-function-declaration \
	-Wno-int-conversion -Wno-implicit-int -fno-common \
	-I${.CURDIR}/libsystem_c/darwin \
	-idirafter${XNU_USERLAND}/EXTERNAL_HEADERS \
	-I${MINKAR_SDKROOT}/usr/include/pthread \
	-idirafter${XNU_USERLAND}/bsd \
	-idirafter${XNU_USERLAND}/libsyscall/mach \
	-idirafter${XNU_USERLAND}/libsyscall/wrappers \
	-idirafter${XNU_USERLAND}/libsyscall/wrappers/spawn \
	-idirafter${.CURDIR}/liblaunch \
	-idirafter${.CURDIR}/libsystem_c/include \
	-I${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${ROOT_BINARY_DIR}/${CpuArch} \
	-I${MINKAR_SDKROOT}/usr/include \
	-I${MINKAR_SDKROOT}/usr/local/include \
	-D__DARWIN_UNIX03 \
	-DHAVE_SYSTEM_CORESERVICES \
	-include${.OBJDIR}/config.${CpuArch}.normal.h

LDFLAGS = -mmacos-version-min=${MACOS_VERSION_MIN} \
	--sysroot=${MINKAR_SDKROOT} \
	-Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib \
	-L${MINKAR_SDKROOT}/usr/lib/system \
	-L${MINKAR_SDKROOT}/usr/local/lib/system \
	-L${MINKAR_SDKROOT}/usr/lib -Wl,-no_warn_inits \
	-Wl,-install_name,/usr/lib/libSystem.B.dylib \
	-Wl,-current_version,1356 \
	-Wl,-compatibility_version,1.0.0 \
	-nodefaultlibs -dylib -Wl,-search_paths_first \
	-Wl,-reexport-lsystem_c -Wl,-reexport-lsystem_blocks \
	-Wl,-reexport-lsystem_asl -Wl,-reexport-lCrashReporterClient \
	-Wl,-reexport-lsystem_malloc -Wl,-reexport-lsystem_platform \
	-Wl,-reexport-lsystem_darwin -Wl,-reexport-lsystem_pthread \
	-Wl,-reexport-lsystem_kernel -Wl,-reexport-lcompiler_rt \
	-Wl,-reexport-lunwind -Wl,-reexport-lxpc -Wl,-reexport-ldyld \
	-Wl,-reexport-llaunch -Wl,-reexport-ldispatch \
	-Wl,-reexport-lsystem_m -Wl,-reexport-lsystem_coreservices \
	-Wl,-reexport-lsystem_notify -Wl,-reexport-lsystem_info \
	-Wl,-reexport-lcopyfile -Wl,-reexport-lmacho \
	-Wl,-reexport-lremovefile -Wl,-reexport-lsystem_trace \
	-Wl,-reexport-lsystem_dnssd -Wl,-reexport-lsystem_configuration \
	-Wl,-reexport-lcommonCrypto -Wl,-reexport-lsystem_sandbox \
	-Wl,-reexport-lsystem_collections \
	-lcompiler_rt -ldyld -lsystem_c -lc++ -lCrashReporterClient\
	-lsystem_platform -lsystem_kernel -lsystem_blocks -lsystem_malloc \
	-lsystem_info -lsystem_notify -lsystem_trace -lsystem_asl \
	-lsystem_blocks -lsystem_pthread -ldispatch -lxpc -llaunch -lsystem_m

all: lib${LIB}.dylib

# Made again when the lists change (the script adds to the file).
${.OBJDIR}/config.${CpuArch}.normal.h: ${.CURDIR}/requiredlibs ${.CURDIR}/optionallibs
	rm -f ${.TARGET}
	DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer \
	RUNTIME_SPEC_PATH=${TOOLCHAIN}/Library/Xcode/Specifications \
	PATH=${TOOLS}:${PATH} \
	${.CURDIR}/xcodescripts/linker_arguments.sh \
	${CpuArch} normal ${.OBJDIR} ${MINKAR_SDKROOT} ${.CURDIR}

# (OBJS is only set later, by bsd.lib.mk.)
${SRCS:R:S/$/.o/}: ${.OBJDIR}/config.${CpuArch}.normal.h

# Linked in the object directory and copied by content: linked straight
# into the SDK, it was linked in every build (the target was never there)
# and its new date made everything linked against libSystem link again.
libunwind.dylib: ${.OBJDIR}/../llvm_target/libunwind/lib/libunwind.a
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	${CC} -umbrella System -Wl,-all_load -fuse-ld=${LD} -shared \
	  -dylib -o ${.OBJDIR}/libunwind.dylib \
	  -Wl,-install_name,/usr/lib/system/libunwind.dylib \
	  -Wl,-compatibility_version,1.0.0 -Wl,-current_version,35.4 \
	  -L${MINKAR_SDKROOT}/usr/lib -L${MINKAR_SDKROOT}/usr/lib/system \
	  -mmacosx-version-min=${MACOS_VERSION_MIN} ${.ALLSRC} \
	  -lsystem_c -lsystem_pthread -lsystem_platform -lcompiler_rt \
	  -lsystem_malloc -ldyld
	rsync -c ${.OBJDIR}/libunwind.dylib ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -c ${.OBJDIR}/libunwind.dylib ${SYSROOT_DIR}/usr/lib/system/

${.OBJDIR}/lib${LIB}.dylib: ${.OBJDIR}/config.${CpuArch}.normal.h \
lib${LIB}.a libunwind.dylib copyfile
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} ${OBJS} ${LDFLAGS}
	${.CURDIR}/xcodescripts/create_dylib_symlinks.sh \
	  ${MINKAR_SDKROOT} install normal
	${.CURDIR}/xcodescripts/create_dylib_symlinks.sh \
	  ${SYSROOT_DIR} install normal
	${.CURDIR}/xcodescripts/create_system_framework.sh \
	  ${SYSROOT_DIR} - - - normal
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/
	mkdir -p \
	  ${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/Resources \
	  ${SYSROOT_DIR}/System/Library/Frameworks/System.framework/Versions/B/Resources
	rsync -cL ${.CURDIR}/Info.plist \
	  ${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/Resources/
	rsync -cL ${.CURDIR}/Info.plist \
	  ${SYSROOT_DIR}/System/Library/Frameworks/System.framework/Versions/B/Resources/

lib${LIB}.dylib: ${.OBJDIR}/lib${LIB}.dylib

# libdispatch after libsystem_kernel, libplatform, libmalloc and libpthread:
# Darwin 25's, it builds against their headers (darwin25.mk).
SUBDIR = libmacho copyfile removefile libsystem_blocks libsystem_kernel \
	libsystem_platform libsystem_malloc libsystem_pthread libdispatch \
	libsystem_collections libsystem_notify \
	libsystem_info libsystem_trace libsystem_c libsystem_asl \
	libsystem_dnssd libxpc liblaunch libsystem_m libsystem_darwin \
	libsystem_coreservices libsystem_configuration libcommonCrypto \
	libsystem_sandbox

# Library versions within libsystem were taken from Monterey System.tbd
# libcache.dylib 83
# libcommonCrypto.dylib 60165
# libcompiler_rt.dylib 101.2
# libcorecrypto.dylib 866.0.10
# libdispatch.dylib 1173.0.3
# libdyld.dylib 732.2
# libkeymgr.dylib 30
# liblaunch.dylib 1738.0.17
# libmacho.dylib 949.0.1
# libquarantine.dylib 110.0.3
# libremovefile.dylib 48
# libsystem_asl.dylib 377.0.1
# libsystem_blocks.dylib 74
# libsystem_c.dylib 1353.0.10
# libsystem_configuration.dylib 1061.0.2
# libsystem_coreservices.dylib 114
# libsystem_dnssd.dylib 1096.0.2
# libsystem_featureflags.dylib 17
# libsystem_kernel.dylib 6153.0.168
# libsystem_m.dylib 3178
# libsystem_malloc.dylib 283
# libsystem_notify.dylib 241
# libsystem_platform.dylib 220
# libsystem_pthread.dylib 416.0.6
# libsystem_sandbox.dylib 1217.0.27
# libsystem_secinit.dylib 62.0.2
# libsystem_trace.dylib 1147.0.3
# libunwind.dylib 35.4
# libxpc.dylib 1738.0.17
# libSystem.B.dylib 1281

# The sub-libraries are compiled with -include config.<arch>.normal.h
# (CFLAGS): make it before the first of them, also with -j (they are
# built one after the other).
all_subdir_${DIRPRFX}${SUBDIR:[1]}: ${.OBJDIR}/config.${CpuArch}.normal.h

# os/activity.h and minkar/stub.h are installed by libsystem_trace, which
# builds after libsystem_info; libsystem_info includes both: in the SDK
# before the first sub-library, so a build from scratch finds them.
all_subdir_${DIRPRFX}${SUBDIR:[1]}: os-activity-header
os-activity-header: .PHONY
	mkdir -p ${MINKAR_SDKROOT}/usr/include/os ${MINKAR_SDKROOT}/usr/local/include/minkar
	rsync -cL ${.CURDIR}/libsystem_trace/activity.h ${MINKAR_SDKROOT}/usr/include/os
	rsync -cL ${.CURDIR}/libsystem_trace/stub.h ${MINKAR_SDKROOT}/usr/local/include/minkar

# <sys/cdefs.h> includes libc-features.h, which libsystem_c generates:
# Libsystem's own objects and libmacho, the first sub-library, include it
# before libsystem_c's turn comes. Make it first, with libsystem_c's rule,
# so a build from scratch finds it.
_LIBC_FEATURES =	${ROOT_BINARY_DIR}/${CpuArch}/libc-features.h
${SRCS:R:S/$/.o/} all_subdir_${DIRPRFX}${SUBDIR:[1]}: ${_LIBC_FEATURES}
${_LIBC_FEATURES}:
	${MAKE} -C ${.CURDIR}/libsystem_c ${.TARGET}

# libSystem re-exports them all: linked after them, also with -j (a new
# one was not there yet when it was linked).
.for d in ${SUBDIR}
${.OBJDIR}/libSystem.B.dylib: all_subdir_${DIRPRFX}${d}
.endfor

.include <bsd.lib.mk>
.include <bsd.subdir.mk>

# The flags above change what init.c builds (HAVE_SYSTEM_CORESERVICES):
# rebuilt when this file changes.
${OBJS}: ${.CURDIR}/Makefile
