# libmalloc-812.100.31 (Darwin 25), built against Darwin 25's headers: its
# own include/, private/ and resolver/, then Darwin 25's header root
# (darwin25.mk), before the SDK's, still Darwin 19's (stage 3, block 1,
# step 3). The sources are libsystem_malloc's target's, but for its dtrace
# provider (magmallocProvider.h here is Minkar's, every probe off) and
# instrumentation.c, whose notices are missing (instrumentation.h is
# Minkar's).
SUBDIR =
LIB = system_malloc
SRCS = \
	bitarray.c early_malloc.c frozen_malloc.c has_section.c \
	legacy_malloc.c magazine_large.c magazine_malloc.c \
	magazine_medium.c magazine_rack.c magazine_small.c magazine_tiny.c \
	malloc.c malloc_common.c malloc_config.c malloc_printf.c \
	malloc_type.c msl_lite_support.c nano_malloc_common.c \
	nanov2_malloc.c pgm_malloc.c purgeable_malloc.c sanitizer_malloc.c \
	stack_trace.c vm.c wrapper_zones.c resolver/resolver.c \
	xzone_malloc/xzone_introspect.c xzone_malloc/xzone_malloc.c \
	xzone_malloc/xzone_metapool.c xzone_malloc/xzone_segment.c

SLF = /System/Library/Frameworks
SYSPRIVHDR = System.framework/Versions/B/PrivateHeaders
LIBSYS_SRC = ${ROOT_SOURCE_DIR}/Libraries/Libsystem
MALLOC_SRC = ${LIBSYS_SRC}/libsystem_malloc
CFLAGS = --sysroot=${MINKAR_SDKROOT} -Os -w -momit-leaf-frame-pointer \
	-mmacos-version-min=${MACOS_VERSION_MIN} -DPRIVATE \
	-D_FORTIFY_SOURCE=0 -DNDEBUG -DOS_ATOMIC_CONFIG_MEMORY_ORDER_DEPENDENCY=1 \
	-DOSATOMIC_USE_INLINED=1 -DOS_UNFAIR_LOCK_INLINE=1 \
	-Wno-int-conversion -Wno-implicit-int \
	-Wno-implicit-function-declaration \
	-I${MALLOC_SRC} -I${MALLOC_SRC}/include -I${MALLOC_SRC}/private \
	-I${MALLOC_SRC}/resolver ${D25_CFLAGS} \
	-I${LIBSYS_SRC}/private \
	-I${MINKAR_SDKROOT}/usr/local/include \
	-I${MINKAR_SDKROOT}${SLF}/${SYSPRIVHDR} \
	-I${ROOT_BINARY_DIR}/${CpuArch} \
	-idirafter ${XNU_SOURCE_DIR}/EXTERNAL_HEADERS ${CFLAGS.${.TARGET:T}}

# A dyld version constant dyld-750's header lacks (minkar_dyld_versions.h).
CFLAGS.malloc.o = -include ${MALLOC_SRC}/minkar_dyld_versions.h

ACFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}

LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-shared -dylib -umbrella System \
	-Wl,-install_name,/usr/lib/system/libsystem_malloc.dylib \
	-Wl,-current_version,812.100.31 -Wl,-compatibility_version,1.0.0 \
	-Wl,-search_paths_first -L${MINKAR_SDKROOT}/usr/lib/system  \
	-Wl,-force_load,${.OBJDIR}/lib${LIB}.a \
	${MINKAR_SDKROOT}/usr/lib/system/libCrashReporterClient.a \
	-lsystem_platform -lsystem_pthread -Wl,-upward-lsystem_c \
	-ldyld -lsystem_kernel \
	-Wl,-interposable_list,${.CURDIR}/xcodeconfig/interposable.list

all: lib${LIB}.dylib
lib${LIB}.dylib: ${.OBJDIR}/lib${LIB}.dylib

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -fuse-ld=${LD} -o ${.TARGET} ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system \
		${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

.include <bsd.lib.mk>

.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"
${SRCS:R:S/$/.o/}: ${SDK25}/.stamp-${.CURDIR:T}
