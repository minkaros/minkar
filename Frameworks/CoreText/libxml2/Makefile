# Modifications Copyright (c) 2026 The Minkar contributors
MK_WERROR = no
SUBDIR =

# We have to trick shitty cmake into not producing broken ELF shared
# objects named *.dylib.

all: libintl
	CC=${CC} CXX=${CXX} LD=${CC} AR=${AR} RANLIB=${RANLIB} LIBTOOL=${LIBTOOL} \
	LDFLAGS="-fuse-ld=${LD} --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}" \
	cmake -G "Unix Makefiles" \
		-DCMAKE_C_COMPILER="${CC}" \
		-DCMAKE_CXX_COMPILER="${CXX}" \
		-DCMAKE_AR="${AR}" \
		-DCMAKE_RANLIB="${RANLIB}" \
		-DCMAKE_C_FLAGS="--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}" \
		-DCMAKE_SYSTEM_NAME="Darwin" \
		-DCMAKE_SHARED_LIBRARY_VERSION_SCRIPT_FLAG="" \
		-DCMAKE_SHARED_LIBRARY_SONAME_FLAG="" \
		-DCMAKE_SHARED_LINKER_FLAGS="${LDFLAGS}" \
		-DBUILD_SHARED_LIBS=OFF \
		-DPKG_CONFIG_EXECUTABLE=/usr/bin/true \
		-DCMAKE_INSTALL_PREFIX=/usr \
		-DLIBXML2_WITH_SAX1=ON \
		-DLIBXML2_WITH_PYTHON=OFF \
		-DIconv_LIBRARY=${MINKAR_SDKROOT}/usr/lib/libiconv.2.dylib \
		-DIconv_INCLUDE_DIR=${MINKAR_SDKROOT}/usr/include \
		-DLIBLZMA_LIBRARY=${.OBJDIR:H}/xz/src/liblzma/.libs/liblzma.5.dylib \
		-DLIBLZMA_INCLUDE_DIR=${.CURDIR:H}/xz/src/liblzma/api \
		-DLIBLZMA_HAS_AUTO_DECODER=ON -DLIBLZMA_HAS_EASY_ENCODER=ON \
		-DLIBLZMA_HAS_LZMA_PRESET=ON \
		-DZLIB_LIBRARY=${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Libraries/zlib/libz.a \
		-DZLIB_INCLUDE_DIR=${ROOT_SOURCE_DIR}/Libraries/zlib \
		-S ${.CURDIR} -B ${.OBJDIR}
	${MAKE} -C ${.OBJDIR}
	${MAKE} install DESTDIR=${SYSROOT_DIR}
	${MAKE} install DESTDIR=${MINKAR_SDKROOT}



# gettext-tiny builds where its Makefile is (and leaves an a.out from a
# compiler check): build a copy of its sources in the object directory,
# so the source tree stays clean.
GT_OBJDIR =	${.OBJDIR}/gettext-tiny

libintl: ${.CURDIR:H}/gettext-tiny/Makefile
	mkdir -p ${GT_OBJDIR}
	# Copied by content and built by its own Makefile's dependencies: a
	# fresh copy and its objects removed in every build made libintl.a,
	# and what links it (CoreText), new each time.
	cd ${.CURDIR:H}/gettext-tiny && rsync -rlc Makefile install.sh data include \
	    libintl m4 src ${GT_OBJDIR}/
	cd ${GT_OBJDIR} && \
	CC=${CC} CXX=${CXX} LD=${CC} AR=${AR} RANLIB=${RANLIB} \
	NM=${NM} LIBTOOL=${LIBTOOL} \
	LDFLAGS="-fuse-ld=${LD} --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}" \
	CFLAGS="--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}" \
	MAKEFLAGS="" ${GMAKE} LIBINTL=1 -C ${GT_OBJDIR}
	rsync -cL ${GT_OBJDIR}/libintl.a ${MINKAR_SDKROOT}/usr/lib
	rsync -cL ${GT_OBJDIR}/include/libintl.h ${MINKAR_SDKROOT}/usr/include
	rsync -cL ${GT_OBJDIR}/msgfmt ${GT_OBJDIR}/msgmerge \
		${SYSROOT_DIR}/usr/bin/


.include <minkar.framework.mk>
.include <bsd.subdir.mk>
