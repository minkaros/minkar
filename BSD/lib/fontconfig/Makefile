# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Fontconfig 2.14 (MIT; COPYING) as /usr/lib/webkit/libfontconfig.1.dylib
# for WebKit (W0), on FreeType (../freetype) and libxml2 (../libxml2).
#
# Not compiled here: the dylib is linked from the static library CoreText
# builds (Frameworks/CoreText/fontconfig, a stage before this one), whole,
# so WebKit's fontconfig is CoreText's: the same configuration (/etc/fonts,
# its caches in /var, its templates in CoreText's resources, the system's
# font folders) and the same XML parser, libxml2. Its exports are those of
# fontconfig's own shared build. Its version numbers are libtool's, from
# configure.ac: libfontconfig.(CURRENT - AGE), compatibility and current
# version CURRENT + 1.

TC =		${TOOLCHAIN}/usr/bin
SDK =		${MINKAR_SDKROOT}
FC_SRC =	${ROOT_SOURCE_DIR}/Frameworks/CoreText/fontconfig
FC_A =		${MAKEOBJDIRPREFIX}${FC_SRC:tA}/src/.libs/libfontconfig.a
FC_VERSION != sed -n 's/^AC_INIT(\[fontconfig\], *\[\([0-9.]*\)\].*/\1/p' ${FC_SRC}/configure.ac
FC_LIBT !=	sed -n 's/^LIBT_\(CURRENT\|AGE\)=\([0-9]*\)$$/\2/p' ${FC_SRC}/configure.ac | paste -sd' ' -
FC_MAJOR !=	echo $$((${FC_LIBT:[1]} - ${FC_LIBT:[2]}))
FC_CURRENT !=	echo $$((${FC_LIBT:[1]} + 1)).0.0
DYLIB =		libfontconfig.${FC_MAJOR}.dylib
LIB_DEST =	/usr/lib/webkit
DEV_DEST =	/usr/local/webkit
TARGET_FLAGS =	-target x86_64-apple-macosx10.15 --sysroot=${SDK} -mmacos-version-min=10.15
HEADERS =	fcfreetype.h fcprivate.h fontconfig.h

all: install-fontconfig

${DYLIB}: ${FC_A} ${.CURDIR}/Makefile
	${TC}/clang ${TARGET_FLAGS} -fuse-ld=${TC}/ld64 -dynamiclib \
	    -install_name ${LIB_DEST}/${DYLIB} \
	    -compatibility_version ${FC_CURRENT} -current_version ${FC_CURRENT} \
	    -Wl,-force_load,${FC_A} -L${SDK}${LIB_DEST} -lfreetype -lxml2 \
	    -Wl,-dead_strip_dylibs -o ${.TARGET}.new
	mv -f ${.TARGET}.new ${.TARGET}

fontconfig.pc: ${.CURDIR}/Makefile
	{ echo 'prefix=${DEV_DEST}'; echo 'exec_prefix=$${prefix}'; \
	  echo 'libdir=${LIB_DEST}'; echo 'includedir=$${prefix}/include'; \
	  echo 'sysconfdir=/etc'; echo 'localstatedir=/var'; echo 'PACKAGE=fontconfig'; \
	  echo 'confdir=$${sysconfdir}/fonts'; echo 'cachedir=$${localstatedir}/cache/$${PACKAGE}'; \
	  echo; echo 'Name: Fontconfig'; \
	  echo 'Description: Font configuration and customization library'; \
	  echo 'Version: ${FC_VERSION}'; \
	  echo 'Requires: freetype2 >= 21.0.15'; \
	  echo 'Requires.private: libxml-2.0'; \
	  echo 'Libs: -L$${libdir} -lfontconfig'; \
	  echo 'Cflags: -I$${includedir}'; } > ${.TARGET}

install-fontconfig: .PHONY ${DYLIB} fontconfig.pc
.for d in ${SDK} ${SYSROOT_DIR}
	mkdir -p ${d}${LIB_DEST}
	rsync -c ${DYLIB} ${d}${LIB_DEST}/
	ln -sf ${DYLIB} ${d}${LIB_DEST}/libfontconfig.dylib
.endfor
	mkdir -p ${SDK}${DEV_DEST}/include/fontconfig ${SDK}${DEV_DEST}/lib/pkgconfig \
	    ${SYSROOT_DIR}/usr/share/licenses/fontconfig
	rsync -c ${HEADERS:S,^,${FC_SRC}/fontconfig/,} ${SDK}${DEV_DEST}/include/fontconfig/
	rsync -c fontconfig.pc ${SDK}${DEV_DEST}/lib/pkgconfig/
	install -C -m 0444 ${FC_SRC}/COPYING ${SYSROOT_DIR}/usr/share/licenses/fontconfig/

clean: .PHONY
	rm -f ${.OBJDIR}/${DYLIB} ${.OBJDIR}/fontconfig.pc

.include <bsd.prog.mk>
