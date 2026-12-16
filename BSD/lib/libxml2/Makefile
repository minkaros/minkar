# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# libxml2 2.12 (MIT; Copyright) as /usr/lib/libxml2.2.dylib, as the
# reference platform has it, for libxslt and WebKit (W0): one libxml2
# shared by the libraries that pass its documents to each other.
#
# Not compiled here: the dylib is linked from the static library CoreText
# builds and installs in the SDK (Frameworks/CoreText/libxml2, a stage
# before this one), whole, so there is one libxml2 build, on zlib, iconv
# and lzma, without ICU or Python. Its exports are the same as those of
# the library's own shared build: the internal functions are hidden in
# the objects themselves (XML_HIDDEN). Its headers come with CoreText's
# installation; the pkg-config file is the shared library's.

TC =		${TOOLCHAIN}/usr/bin
SDK =		${MINKAR_SDKROOT}
XML2_SRC =	${ROOT_SOURCE_DIR}/Frameworks/CoreText/libxml2
XML2_A =	${SDK}/usr/lib/libxml2.a
XML2_VERSION != sed -n 's/^m4_define(\[\(MAJOR\|MINOR\|MICRO\)_VERSION\], *\([0-9]*\))$$/\2/p' \
		${XML2_SRC}/configure.ac | paste -sd. -
DYLIB =		libxml2.${XML2_VERSION}.dylib
# The compatibility version is the highest a designated app's binary asks
# for (LibreOffice 26.8.3: 10.0.0; read from their load commands with
# otool -L on 16 Dec 2026). The current version stays libxml2's own.
XML2_COMPAT_VERSION = 10.0.0
TARGET_FLAGS =	-target x86_64-apple-macosx26.0 --sysroot=${SDK} -mmacos-version-min=26.0

all: install-libxml2

${DYLIB}: ${XML2_A} ${.CURDIR}/Makefile
	${TC}/clang ${TARGET_FLAGS} -fuse-ld=${TC}/ld64 -dynamiclib \
	    -install_name /usr/lib/libxml2.2.dylib \
	    -compatibility_version ${XML2_COMPAT_VERSION} -current_version ${XML2_VERSION} \
	    -Wl,-force_load,${XML2_A} -lz -liconv -llzma -Wl,-dead_strip_dylibs \
	    -o ${.TARGET}.new
	mv -f ${.TARGET}.new ${.TARGET}

libxml-2.0.pc: ${.CURDIR}/Makefile
	{ echo 'prefix=/usr'; echo 'exec_prefix=$${prefix}'; echo 'libdir=/usr/lib'; \
	  echo 'includedir=$${prefix}/include'; echo 'modules=1'; echo; \
	  echo 'Name: libXML'; echo 'Version: ${XML2_VERSION}'; \
	  echo 'Description: libXML library version2.'; \
	  echo 'Requires.private: zlib'; \
	  echo 'Libs: -L$${libdir} -lxml2'; \
	  echo 'Libs.private: -llzma -liconv -lm'; \
	  echo 'Cflags: -I$${includedir}/libxml2'; } > ${.TARGET}

install-libxml2: .PHONY ${DYLIB} libxml-2.0.pc
.for d in ${SDK} ${SYSROOT_DIR}
	mkdir -p ${d}/usr/lib
	rsync -c ${DYLIB} ${d}/usr/lib/
	ln -sf ${DYLIB} ${d}/usr/lib/libxml2.2.dylib
	ln -sf libxml2.2.dylib ${d}/usr/lib/libxml2.dylib
.endfor
	mkdir -p ${SDK}/usr/lib/pkgconfig ${SYSROOT_DIR}/usr/share/licenses/libxml2
	rsync -c libxml-2.0.pc ${SDK}/usr/lib/pkgconfig/
	install -C -m 0444 ${XML2_SRC}/Copyright ${SYSROOT_DIR}/usr/share/licenses/libxml2/

clean: .PHONY
	rm -f ${.OBJDIR}/${DYLIB} ${.OBJDIR}/libxml-2.0.pc

.include <bsd.prog.mk>
