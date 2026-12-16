# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# dyld-1378 (Darwin 25), without a shared cache: dyld (/usr/lib/dyld) and
# libdyld (/usr/lib/system/libdyld.dylib, inside libSystem). The sources
# each target builds are those of dyld.xcodeproj's dyld and libdyld.dylib
# targets, and libmach_o (mach_o/) for both. What the published sources
# lack, and what Minkar does differently, is in minkar/ (see
# Libraries/_PROVENANCE).
#
# dyld is static: it links the dyld variants of libc, libpthread and
# libplatform, libsyscall's libkernel.a and CrashReporterClient, and no C++
# library (minkar/libcxx_support.cpp). It is relinked when one of them
# changes.

MK_WERROR =	no
SUBDIR =

.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"

DYLD_VERSION =	1378
GEN =		${.OBJDIR}/gen
CORECRYPTO =	${KEXT_SOURCE_DIR}/corecrypto

# libmach_o: all of mach_o/ but LinkerOptimizationHints.cpp, which the
# published sources do not have complete (neither target uses it).
MACH_O_SRCS !=	cd ${.CURDIR} && ls mach_o/*.cpp | grep -v LinkerOptimizationHints

DYLD_SRCS =	dyld/DyldAPIs.cpp dyld/DyldDelegates.cpp dyld/dyldMain.cpp \
	dyld/DyldProcessConfig.cpp dyld/DyldRuntimeState.cpp \
	dyld/dyldStartup.s dyld/ExternallyViewableState.cpp dyld/glue.c \
	dyld/JustInTimeLoader.cpp dyld/Loader.cpp dyld/PrebuiltLoader.cpp \
	dyld/PrebuiltObjC.cpp dyld/PrebuiltSwift.cpp dyld/PremappedLoader.cpp \
	dyld/RemoteNotificationResponder.cpp dyld/SharedCacheRuntime.cpp \
	dyld/Tracing.cpp \
	common/AAREncoder.cpp common/CachePatching.cpp common/CRC32c.cpp \
	common/Diagnostics.cpp common/DyldSharedCache.cpp \
	common/FileManager.cpp common/MachOAnalyzer.cpp common/MachOFile.cpp \
	common/MachOLayout.cpp common/MachOLoaded.cpp \
	common/MetadataVisitor.cpp common/MurmurHash.cpp \
	common/ObjCVisitor.cpp common/OptimizerSwift.cpp \
	common/PerfectHash.cpp common/ProcessAtlas.cpp \
	common/PropertyList.cpp common/SwiftVisitor.cpp \
	common/TargetPolicy.cpp common/Utilities.cpp \
	lsl/Allocator.cpp lsl/ProtectedStack.s lsl/PVLEInt64.cpp \
	libdyld_introspection/dyld_introspection.cpp \
	minkar/dyld_stubs.c minkar/libcxx_support.cpp

LIBDYLD_SRCS =	libdyld/dyld_process_info.cpp \
	libdyld/dyld_process_info_notify.cpp libdyld/libdyldGlue.cpp \
	libdyld/LibSystemHelpers.cpp libdyld/threadLocalHelpers.s \
	libdyld/ThreadLocalVariables.cpp libdyld/utils.cpp \
	libdyld_introspection/dyld_introspection.cpp \
	common/CachePatching.cpp common/CRC32c.cpp common/Diagnostics.cpp \
	common/DyldSharedCache.cpp common/FileManager.cpp \
	common/MachOFile.cpp common/MachOLayout.cpp common/MachOLoaded.cpp \
	common/ProcessAtlas.cpp common/SafeVMPrimitives.cpp \
	common/TargetPolicy.cpp common/Utilities.cpp \
	lsl/Allocator.cpp lsl/PVLEInt64.cpp \
	minkar/availability.c minkar/objc_constants.c

# Minkar's corecrypto (BSD-2): the SHA digests dyld checks code
# directories and UUIDs with, in both (libdyld does not export them).
CC_SRCS =	cc_clear.c algorithms/digest.c algorithms/sha1.c algorithms/sha2.c

# Each variant's objects in its own directory (objs-VARIANT).
_SRCS.mach_o =		${MACH_O_SRCS}
_SRCS.dyld =		${DYLD_SRCS}
_SRCS.libdyld =		${LIBDYLD_SRCS}
_SRCS.corecrypto =	${CC_SRCS}

# The generated version headers, and Darwin 25's <mach-o/loader.h> and
# <mach-o/stab.h> (the SDK's are older: no visionOS platforms, no N_OSO).
# <mach-o/fat.h> stays the SDK's.
GEN_HEADERS =	${GEN}/dyld/VersionMap.h ${GEN}/mach-o/dyld_version_defines.h \
	${GEN}/mach-o/loader.h ${GEN}/mach-o/stab.h
${GEN}/dyld/VersionMap.h ${GEN}/mach-o/dyld_version_defines.h: \
    ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/templates/${.TARGET:T} \
    ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/versions.txt
	mkdir -p ${.TARGET:H}
	python3 ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/expand.py \
	    ${ROOT_SOURCE_DIR}/Kernel/AvailabilityVersions/templates/${.TARGET:T} ${.TARGET}
${GEN}/mach-o/loader.h ${GEN}/mach-o/stab.h: ${XNU_SOURCE_DIR}/EXTERNAL_HEADERS/mach-o/${.TARGET:T}
	mkdir -p ${.TARGET:H}
	rsync -c ${.ALLSRC} ${.TARGET}
# <System/...> headers Libc installs (System/atexit.h): SDK25's
# System.framework, found first, is the kernel's only.
GEN_HEADERS +=	${GEN}/libc-system/System
${GEN}/libc-system/System:
	mkdir -p ${.TARGET:H}
	ln -sfn ${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders ${.TARGET}

DYLD_INCS =	-I${.CURDIR} -I${.CURDIR}/dyld -I${.CURDIR}/common \
	-I${.CURDIR}/mach_o -I${.CURDIR}/lsl -I${.CURDIR}/libdyld \
	-isystem ${.CURDIR}/include -I${.CURDIR}/include/mach-o -I${GEN} \
	-idirafter ${.CURDIR}/other-tools -idirafter ${.CURDIR}/cache_builder \
	-idirafter ${TOOLCHAIN_SRC}/llvm/libunwind/include \
	-idirafter ${CORECRYPTO}/include \
	-idirafter ${TOOLCHAIN_SRC}/llvm/compiler-rt/include \
	-I${.CURDIR}/minkar/include \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/liblaunch \
	${D25_CFLAGS} -I${MINKAR_SDKROOT}/usr/local/include \
	-idirafter ${GEN}/libc-system

BASE_FLAGS =	--target=${CpuArch}-apple-macosx${MACOS_VERSION_MIN} \
	--sysroot=${MINKAR_SDKROOT} -Os -MMD -DPRIVATE=1 \
	-Wno-incompatible-sysroot -Wno-nullability-completeness \
	-Wno-availability
# C and C++ (not assembly): the platform and tool numbers the SDK's
# <mach-o/loader.h> lacks.
LANG_FLAGS =	-fno-exceptions -fno-rtti -D_LIBCPP_NO_EXCEPTIONS=1 \
	-include ${.CURDIR}/minkar/include/minkar_dyld_prefix.h

DEFS.mach_o =
DEFS.dyld =	-DBUILDING_DYLD=1 -DDYLD_VERSION=${DYLD_VERSION}
DEFS.libdyld =	-DBUILDING_LIBDYLD=1
CXXFLAGS.libcxx_support.cpp =	-D_LIBCPP_DISABLE_EXTERN_TEMPLATE=1

.for v in mach_o dyld libdyld
OBJS.$v =
.for s in ${_SRCS.$v}
OBJS.$v +=	${.OBJDIR}/objs-$v/${s:S,/,_,g:C,\.(c|cpp|s)$,.o,}
${.OBJDIR}/objs-$v/${s:S,/,_,g:C,\.(c|cpp|s)$,.o,}: ${.CURDIR}/$s ${GEN_HEADERS} ${SDK25}/.stamp-${.CURDIR:T}
	@mkdir -p ${.TARGET:H}
.if ${s:E} == "s"
	${CC} ${BASE_FLAGS} ${DEFS.$v} ${DYLD_INCS} -x assembler-with-cpp -c ${.CURDIR}/$s -o ${.TARGET}
.elif ${s:E} == "c"
	${CC} -std=c2x ${BASE_FLAGS} ${LANG_FLAGS} ${DEFS.$v} ${DYLD_INCS} -c ${.CURDIR}/$s -o ${.TARGET}
.else
	${CXX} -std=c++20 ${BASE_FLAGS} ${LANG_FLAGS} ${DEFS.$v} ${CXXFLAGS.${s:T}} ${DYLD_INCS} \
	    -c ${.CURDIR}/$s -o ${.TARGET}
.endif
.endfor
.endfor

OBJS.corecrypto =
.for s in ${_SRCS.corecrypto}
OBJS.corecrypto +=	${.OBJDIR}/objs-corecrypto/${s:S,/,_,g:C,\.c$,.o,}
${.OBJDIR}/objs-corecrypto/${s:S,/,_,g:C,\.c$,.o,}: ${CORECRYPTO}/$s
	@mkdir -p ${.TARGET:H}
	${CC} -std=c2x ${BASE_FLAGS} -I${CORECRYPTO}/include -I${CORECRYPTO}/algorithms \
	    -c ${CORECRYPTO}/$s -o ${.TARGET}
.endfor

# Header dependencies, from -MMD.
.for o in ${OBJS.mach_o} ${OBJS.dyld} ${OBJS.libdyld} ${OBJS.corecrypto}
.dinclude "${o:R}.d"
.endfor

DYLD_STATIC_LIBS =	${MINKAR_SDKROOT}/usr/local/lib/dyld/libc.a \
	${MINKAR_SDKROOT}/usr/local/lib/dyld/libpthread.a \
	${MINKAR_SDKROOT}/usr/local/lib/dyld/libplatform.a \
	${MINKAR_SDKROOT}/usr/local/lib/kernel/libkernel.a \
	${MINKAR_SDKROOT}/usr/local/lib/libCrashReporterClient.a \
	${MINKAR_SDKROOT}/usr/lib/libclang_rt.osx.a

LINK_FLAGS =	--target=${CpuArch}-apple-macosx${MACOS_VERSION_MIN} \
	--sysroot=${MINKAR_SDKROOT} -fuse-ld=${LD} -nostdlib

${.OBJDIR}/dyld: ${OBJS.dyld} ${OBJS.mach_o} ${OBJS.corecrypto} \
    ${DYLD_STATIC_LIBS:@l@${exists($l):?$l:}@} ${.CURDIR}/Makefile
	${CXX} ${LINK_FLAGS} -o ${.TARGET} ${OBJS.dyld} ${OBJS.mach_o} ${OBJS.corecrypto} \
	    -Wl,-dylinker -Wl,-dylinker_install_name,/usr/lib/dyld \
	    -Wl,-fixup_chains -Wl,-data_const -Wl,-no_inits -Wl,-dead_strip \
	    -e __dyld_start -Wl,-exported_symbol,__dyld_start \
	    -Wl,-exported_symbol,_lldb_image_notifier \
	    -Wl,-exported_symbol,_dyld_all_image_infos \
	    -Wl,-section_order,__TPRO_CONST,__data:__auth_got:__allocator \
	    ${DYLD_STATIC_LIBS}

# No compatibility version (0.0.0), as in dyld's published sources:
# configs/base.xcconfig leaves DYLIB_COMPATIBILITY_VERSION empty.
${.OBJDIR}/libdyld.dylib: ${OBJS.libdyld} ${OBJS.mach_o} ${OBJS.corecrypto} ${.CURDIR}/Makefile
	${CXX} ${LINK_FLAGS} -dynamiclib -o ${.TARGET} \
	    ${OBJS.libdyld} ${OBJS.mach_o} ${OBJS.corecrypto} \
	    -install_name /usr/lib/system/libdyld.dylib \
	    -Wl,-current_version,${DYLD_VERSION} -umbrella System \
	    -Wl,-no_inits -Wl,-dead_strip -Wl,-data_const \
	    -Wl,-dirty_data_list,${.CURDIR}/configs/libdyld.dirty \
	    "-Wl,-unexported_symbol,__ZNSt3*" \
	    "-Wl,-unexported_symbol,_cc*" \
	    "-Wl,-unexported_symbol,__Z*PatchTable*" \
	    -L${MINKAR_SDKROOT}/usr/lib/system -L${MINKAR_SDKROOT}/usr/lib \
	    -lCrashReporterClient \
	    -Wl,-no_warn_unused_dylibs \
	    -Wl,-upward-lsystem_platform -Wl,-upward-lsystem_malloc \
	    -Wl,-upward-lsystem_c -Wl,-upward-lsystem_pthread \
	    -Wl,-upward-lsystem_blocks -Wl,-upward-lsystem_kernel \
	    -Wl,-upward-lmacho -Wl,-upward-lxpc -Wl,-upward-llaunch \
	    -Wl,-upward-ldispatch -Wl,-upward-lcompiler_rt -Wl,-upward-lc++

DYLD_MAN1 =	dyld.1
DYLD_MAN3 =	dladdr.3 dlclose.3 dlerror.3 dlopen.3 dlopen_preflight.3 dlsym.3 dyld.3

all: .PHONY ${.OBJDIR}/dyld ${.OBJDIR}/libdyld.dylib
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -c ${.OBJDIR}/dyld ${MINKAR_SDKROOT}/usr/lib/
	rsync -c ${.OBJDIR}/dyld ${SYSROOT_DIR}/usr/lib/
	rsync -c ${.OBJDIR}/libdyld.dylib ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -c ${.OBJDIR}/libdyld.dylib ${SYSROOT_DIR}/usr/lib/system/
	mkdir -p ${SYSROOT_DIR}/usr/share/man/man1 ${SYSROOT_DIR}/usr/share/man/man3
.for m in ${DYLD_MAN1}
	rsync -c ${.CURDIR}/doc/man/man1/$m ${SYSROOT_DIR}/usr/share/man/man1/
.endfor
.for m in ${DYLD_MAN3}
	rsync -c ${.CURDIR}/doc/man/man3/$m ${SYSROOT_DIR}/usr/share/man/man3/
.endfor

.include <bsd.prog.mk>
