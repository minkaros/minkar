##----------------------------------------------------------------------------
#                         MINKAR LIBSYSTEM_C BUILD
#
# The C library (libsystem_c or libc - part of libSystem) has a very
# complex build process. This make script has been puzzled out from the Xcode
# project files and link errors as the OS was built up.
#
# How this should work:
#  - Base, Platform, FreeBSD, NetBSD, TRE, FortifySource are built as
#    `ar` archives for a standard config. These are the big archives with
#    most of the libc code.
#  - vCancelable, vDarwinExtsn, vDarwinExtsnCancelable, vPre1050, vLegacy,
#    vInode32 are built as `ar` archives with differing compiler flags
#    (most notably the -DVARIANT_xxx flag). These are small archives with
#    only a few .c files each. They provide variants of certain functions,
#    identified by a suffix like `$NOCANCEL` or `$DARWIN_EXTSN`.
#  - libc_static.a is created from the static variant archives and a few
#    additional source files. This goes in /usr/local/lib/system/libc.a
#    and a symlink is created from /usr/local/lib/loaderd/libc.a.
# - libc_dyld.a is created and installed to /usr/local/lib/dyld/libc.a
# - Finally, certain static and variant archives are combined into
#   libsystem_c.dylib. This ends up in /usr/lib/libsystem and is part of
#   libSystem.dylib.
#
# !! Note that the two libc.a's above are completely different archives !!
#-----------------------------------------------------------------------------

# FIXME: This badly needs to be refactored now that we understand the layers

#-----------------------------------------------------------------------------
#                             LIBSYSTEM_C
#-----------------------------------------------------------------------------

MK_WERROR = no

LIB = system_c

SLF = /System/Library/Frameworks

COMMON_DEFS = -D__LIBC__ -D_FORTIFY_SOURCE=0 -DPR_13085474_CHECK=0 \
	-D__DARWIN_UNIX03 -D__DARWIN_64_BIT_INO_T -D__DARWIN_NON_CANCELABLE \
	-D__DARWIN_VERS_1050

# Libc-1752 (Darwin 25), built against its own headers, then Darwin 25's
# (darwin25.mk), before the SDK's, still Darwin 19's (stage 3, block 1,
# step 5).
.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"

CFLAGS = -Os --target=${CpuArch}-apple-darwin --sysroot=${MINKAR_SDKROOT} \
	 ${COMMON_DEFS} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-std=gnu11 -fdollars-in-identifiers -fno-common -fverbose-asm -w \
	-Wno-error=shorten-64-to-32 -Wno-int-conversion -Wno-implicit-int \
	-Wno-error=incompatible-pointer-types-discards-qualifiers \
	-Wno-nullability-completeness -Wno-implicit-function-declaration \
	-isystem${MINKAR_SDKROOT}/usr/include/c++/v1 \
	-isystem${ROOT_BINARY_DIR}/${CpuArch} \
	-isystem${MINKAR_SDKROOT}/usr/local/include \
	-isystem${MINKAR_SDKROOT}/usr/include \
	-I${.CURDIR}/fbsdcompat -I${.CURDIR} -I${.CURDIR}/include -I${.CURDIR}/gen \
	-I${.CURDIR}/locale -I${.CURDIR}/locale/FreeBSD \
	-I${.CURDIR}/stdtime/FreeBSD -I${.CURDIR}/darwin \
	-I${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_trace/xnu-6153 \
	${D25_CFLAGS} \
	-I${XNU_SOURCE_DIR}/libsyscall/wrappers/spawn
.export CFLAGS

ACFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}

SRCS = darwin/forceLibcToBuild.c darwin/compatibility_hacks.c

lib${LIB}.a: ${ROOT_BINARY_DIR}/${CpuArch}/libc-features.h

# Generate features.h and patch headers for variants
${ROOT_BINARY_DIR}/${CpuArch}/libc-features.h:
	ARCHS="${CpuArch} " VARIANT_PLATFORM_NAME=macosx \
	DERIVED_FILES_DIR=${ROOT_BINARY_DIR} SRCROOT=${.CURDIR} \
		perl ${.CURDIR}/xcodescripts/generate_features.pl
	perl ${.CURDIR}/xcodescripts/patch_headers_variants.pl \
		${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders \
		${ROOT_BINARY_DIR}/${CpuArch}/System.framework/Versions/B

#-----------------------------------------------------------------------------
#                           ARCHIVE TARGETS
#-----------------------------------------------------------------------------

SUBDIR = libBase libPlatform libFreeBSD libNetBSD libTRE libFortifySource

#-------------------------------------------------------------------------
#                             VARIANT TARGETS
#-------------------------------------------------------------------------

SUBDIR += vCancelable vDarwinExtsn vDarwinExtsnCancelable vPre1050 vLegacy
SUBDIR += vInode32

#-------------------------------------------------------------------------
#                          STATIC LIB TARGETS
#-------------------------------------------------------------------------

SUBDIR += libc_dyld libc_static


libBase libPlatform libFreeBSD libNetBSD libFortifySource libTRE \
libc_dyld libc_static vCancelable vDarwinExtsn vDarwinExtsnCancelable \
vPre1050 vLegacy vInode32: ${ROOT_BINARY_DIR}/${CpuArch}/libc-features.h

#-----------------------------------------------------------------------------
#                            LIBSYSTEM_C DYLIB
#-----------------------------------------------------------------------------

all: lib${LIB}.dylib

lib${LIB}.a: generateLinkLists libBase libPlatform libFreeBSD libNetBSD \
	libFortifySource libTRE vCancelable vDarwinExtsn vPre1050 vInode32 \
	libc_static libc_dyld

ARCHIVES = Base NetBSD FortifySource FreeBSD TRE vCancelable 
ARCHIVES += vDarwinExtsn vInode32 vPre1050
generateLinkLists:
	NM=${NM} BUILT_PRODUCTS_DIR=${.OBJDIR} \
	DERIVED_FILES_DIR=${.OBJDIR} \
	BUILD_ARCHIVES="${ARCHIVES}" \
	bash ${.CURDIR}/xcodescripts/build_linklists.sh

LDFLAGS = -mmacos-version-min=${MACOS_VERSION_MIN} \
	-Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib \
	-Wl,-current_version,1353.0.10 -Wl,-compatibility_version,1.0.0 \
	-Wl,-install_name,/usr/lib/system/libsystem_c.dylib -umbrella System \
	-L${MINKAR_SDKROOT}/usr/lib/system -L${MINKAR_SDKROOT}/usr/lib \
	-Wl,-search_paths_first -Wl,-all_load \
	${.OBJDIR}/libPlatform/libPlatform.a \
	${.OBJDIR}/libBase/libBase.a ${.OBJDIR}/libNetBSD/libNetBSD.a \
	${.OBJDIR}/libFortifySource/libFortifySource.a \
	${.OBJDIR}/libFreeBSD/libFreeBSD.a ${.OBJDIR}/libTRE/libTRE.a \
	${.OBJDIR}/vCancelable/libvCancelable.a \
	${.OBJDIR}/vDarwinExtsn/libvDarwinExtsn.a \
	${.OBJDIR}/vInode32/libvInode32.a ${.OBJDIR}/vPre1050/libvPre1050.a \
	-Wl,-upward-lsystem_blocks -Wl,-upward-lxpc -Wl,-upward-ldispatch \
	-Wl,-upward-lsystem_asl -Wl,-upward-lsystem_info \
	-Wl,-upward-lsystem_notify -Wl,-upward-lsystem_trace \
	-Wl,-upward-lmacho \
	-Wl,-interposable_list,${.OBJDIR}/interposable.list \
	-Wl,-unexported_symbols_list,${.OBJDIR}/unexport.list \
	-Wl,-alias_list,${.CURDIR}/xcodescripts/alias.list \
	-lsystem_malloc -lsystem_platform -lsystem_pthread -lsystem_kernel \
	-lmacho -ldyld -llaunch -lsystem_m -lCrashReporterClient

# FIXME: should also build `debug` variant

# crypt(3): DES (gen/crypt.c, renamed __crypt_des in libBase) plus the
# SHA-crypt hashes "$5$" and "$6$" from BSD/lib/libcrypt over our own SHA-2
# (minkar_crypt/). Everything but crypt() itself is hidden. Host test:
# make -C minkar_crypt/tests
LIBCRYPT =	${ROOT_SOURCE_DIR}/BSD/lib/libcrypt
CRYPT_CFLAGS =	-include ${.CURDIR}/minkar_crypt/crypt_internal.h \
		-I${.CURDIR}/minkar_crypt -I${LIBCRYPT} -D'__FBSDID(x)=' ${CFLAGS}
CRYPT_HIDDEN =	sha2 crypt-sha256 crypt-sha512 misc
CRYPT_OBJS =	${CRYPT_HIDDEN:S/^/${.OBJDIR}\/crypt_/:S/$/.o/} \
		${.OBJDIR}/crypt_minkar_crypt.o
CRYPT_HDRS =	${.CURDIR}/minkar_crypt/crypt_internal.h \
		${.CURDIR}/minkar_crypt/sha256.h ${.CURDIR}/minkar_crypt/sha512.h

${.OBJDIR}/crypt_sha2.o: ${.CURDIR}/minkar_crypt/sha2.c ${CRYPT_HDRS}
	${CC} ${CRYPT_CFLAGS} -fvisibility=hidden -c ${.CURDIR}/minkar_crypt/sha2.c -o ${.TARGET}
.for s in crypt-sha256 crypt-sha512 misc
${.OBJDIR}/crypt_${s}.o: ${LIBCRYPT}/${s}.c ${CRYPT_HDRS}
	${CC} ${CRYPT_CFLAGS} -fvisibility=hidden -c ${LIBCRYPT}/${s}.c -o ${.TARGET}
.endfor
${.OBJDIR}/crypt_minkar_crypt.o: ${.CURDIR}/minkar_crypt/minkar_crypt.c ${CRYPT_HDRS}
	${CC} ${CRYPT_CFLAGS} -c ${.CURDIR}/minkar_crypt/minkar_crypt.c -o ${.TARGET}

lib${LIB}.dylib: lib${LIB}.a ${CRYPT_OBJS}
	${CC} -shared -dylib -fuse-ld=${LD} -o ${.TARGET} ${.OBJDIR}/minkar_ccrng.o ${.OBJDIR}/minkar_pipe2.o \
	  ${CRYPT_OBJS} ${LDFLAGS} -Wl,-unexported_symbol,___crypt_des
	mkdir -p ${SYSROOT_DIR}/usr/lib/system ${MINKAR_SDKROOT}/usr/lib/system
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/

SRCS+=	minkar_ccrng.c minkar_pipe2.c

# Everything here includes <sys/cdefs.h>, which includes the generated
# libc-features.h: make it first, also with -j. (The libBase... lines
# above name targets that the subdir walk does not use; the subdirs go
# one after the other, so the first one waiting is enough.)
_LIBC_FEATURES =	${ROOT_BINARY_DIR}/${CpuArch}/libc-features.h
${SRCS:T:R:S/$/.o/} ${CRYPT_OBJS}: ${_LIBC_FEATURES}
all_subdir_${DIRPRFX}${SUBDIR:[1]}: ${_LIBC_FEATURES}

.include <bsd.lib.mk>
.include <bsd.subdir.mk>

