# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# External libraries: a project fetched at a pinned version, checked against
# its SHA-256, patched, built as dynamic libraries with its own build system
# (Meson, CMake or autotools) for Minkar, and installed in the SDK (headers,
# libraries, pkg-config files) and in the sysroot (the libraries).
#
# Variables:
#   EXTLIB              the project's name (required)
#   EXTLIB_MANIFEST     url, sha256 and version (default ${.CURDIR}/MANIFEST;
#                       see BSD/lib/libdrm/fetch.sh)
#   EXTLIB_SOURCE       a source tree already in the repository, instead of
#                       a fetched one (no manifest)
#   EXTLIB_PATCHES      patches in ${EXTLIB_DIR}/patches, applied in order
#   EXTLIB_SYSTEM       meson, cmake, autotools or configure (required;
#                       configure: a project's own configure script, which
#                       takes no --host or --build, as FFmpeg's: given
#                       --prefix, --libdir and EXTLIB_OPTIONS only)
#   EXTLIB_OPTIONS      options for its configure step
#   EXTLIB_TARGETS      what to build (default: everything)
#   EXTLIB_STAGE_CMD    how to install into ${STAGE} (default: the whole
#                       project's install)
#   EXTLIB_LIBS         the dylibs to install, as found in the staging
#                       prefix's lib directory (e.g. libpcre2-8.0.dylib);
#                       their links (libpcre2-8.dylib) come along
#   EXTLIB_PUBLIC       yes: a library the reference platform has in
#                       /usr/lib too (libxml2, libxslt, Expat), installed
#                       there with its headers and pkg-config file in the
#                       SDK's usr. Otherwise it is private: WebKit's, in
#                       /usr/lib/webkit, its headers and pkg-config file in
#                       the SDK's usr/local/webkit, out of the public API
#   EXTLIB_PRIVATE      whose a private library is: webkit (the default) or
#                       media (the decoders Minkar's media frameworks use,
#                       in /usr/lib/media and the SDK's usr/local/media)
#   EXTLIB_MODULES      loadable modules to install, relative to the staging
#                       prefix (lib/gio/modules/libgioopenssl.so), at the
#                       same place in the sysroot
#   EXTLIB_SDK_FILES    files for the SDK only, relative to the staging root
#                       (libgpg-error's usr/bin/gpgrt-config, which other
#                       libraries' configure scripts run)
#   EXTLIB_DATA         data the project installs, relative to the staging
#                       root (usr/share/X11/xkb), copied to the sysroot
#   EXTLIB_LICENSES     license files in the source tree, installed in
#                       /usr/share/licenses/${EXTLIB}
#   EXTLIB_SUBDIR       the source tree's subdirectory to build, if not the top
#   EXTLIB_ENV         more environment for every step
#   EXTLIB_SUBPROJECTS  Meson subprojects to put in the tree, each fetched by
#                       ${EXTLIB_DIR}/MANIFEST.<name> (Meson itself downloads
#                       nothing: --wrap-mode=nodownload)
#   EXTLIB_SUBPROJECTS_DIR where in the tree they go (default subprojects;
#                       e.g. srclib, for the libraries httpd builds with it)
#   EXTLIB_HOST         yes: built for the build host instead, into
#                       ${HOST_PREFIX} (the tools other libraries' builds
#                       run, as GLib's), with nothing in the SDK or sysroot
#   EXTLIB_TEST         yes: built again with its own tests (gate W0, in
#                       Tests/W0), which go to EXTLIB_TEST_PATH (default
#                       /usr/local/tests/w0/${EXTLIB}) with ${.CURDIR}/run.sh
#                       if there is one; the libraries they use are
#                       the system's (their @rpath references become
#                       /usr/lib), nothing else is installed
#   EXTLIB_TEST_BUILD   a command that builds the tests after the library
#                       (autotools: gmake -C ${BUILD}/tests check TESTS=,
#                       which builds them without running them)
#   EXTLIB_TEST_FILES   what to install for the tests: paths in the staging
#                       root or, with build/ or src/ before them, in the
#                       build or source directory (a directory is copied
#                       whole)
#   EXTLIB_STAGE_REMOVE files the project installs that are not published,
#                       relative to the staging prefix (e.g. include/libintl.h)
#
# The libraries are found by pkg-config in the SDK only, with the SDK as
# sysroot, so one external library can use another installed before it
# (SUBDIR_DEPEND in the parent Makefile).

.if !defined(EXTLIB) || !defined(EXTLIB_SYSTEM)
.error minkar.extlib.mk: EXTLIB and EXTLIB_SYSTEM are required
.endif

EXTLIB_MANIFEST ?=	${.CURDIR}/MANIFEST
EXTLIB_PATCHES ?=
EXTLIB_OPTIONS ?=
EXTLIB_TARGETS ?=
EXTLIB_LIBS ?=
EXTLIB_MODULES ?=
EXTLIB_DATA ?=
EXTLIB_SDK_FILES ?=
EXTLIB_LICENSES ?=
EXTLIB_ENV ?=
EXTLIB_STAGE_REMOVE ?=
EXTLIB_SUBPROJECTS ?=
EXTLIB_SUBPROJECTS_DIR ?= subprojects
# Where patches/ and the subprojects' manifests are: the library's own
# directory (a test build in Tests/W0 names it).
EXTLIB_DIR ?=		${.CURDIR}

# Where a library goes: /usr/lib and the SDK's usr (public), or a private
# place: WebKit's /usr/lib/webkit and usr/local/webkit, or the media
# frameworks' /usr/lib/media and usr/local/media.
EXTLIB_PRIVATE ?=	webkit
.if ${EXTLIB_PRIVATE} != "webkit" && ${EXTLIB_PRIVATE} != "media"
.error minkar.extlib.mk: EXTLIB_PRIVATE ${EXTLIB_PRIVATE}: webkit or media
.endif
PRIVATE_LIB =		/usr/lib/${EXTLIB_PRIVATE}
PRIVATE_DEV =		/usr/local/${EXTLIB_PRIVATE}
MEDIA_DEV =		/usr/local/media
.if defined(EXTLIB_PUBLIC) && ${EXTLIB_PUBLIC} == "yes"
LIB_DEST =		/usr/lib
DEV_DEST =		/usr
.else
LIB_DEST =		${PRIVATE_LIB}
DEV_DEST =		${PRIVATE_DEV}
.endif

MK_DIR :=		${.PARSEDIR}
FETCH =			sh ${ROOT_SOURCE_DIR}/BSD/lib/libdrm/fetch.sh
EXTLIB_CACHE ?=		${ROOT_BINARY_DIR:U${.OBJDIR}}/src-cache
TC =			${TOOLCHAIN}/usr/bin
# The compilers: the toolchain's clang and clang++, or with MINKAR_CCACHE=yes
# the scripts the top Makefile makes to run them through ccache.
EXTLIB_CC =		${MINKAR_CC:U${TC}/clang}
EXTLIB_CXX =		${MINKAR_CXX:U${TC}/clang++}
SDK =			${MINKAR_SDKROOT}
PYTHON3 ?=		python3

SRC =			${.OBJDIR}/${EXTLIB}-src
BUILD =			${.OBJDIR}/build
STAGE =			${.OBJDIR}/stage
CROSS =			${.OBJDIR}/minkar-cross.ini
CMAKE_TC =		${.OBJDIR}/minkar-toolchain.cmake
LDWRAP =		${.OBJDIR}/ld64-meson
# What external libraries built for the build host install: their tools
# are on every external library's PATH, and named to Meson.
HOST_PREFIX =		${ROOT_BINARY_DIR:U${.OBJDIR}}/extlib-host
HOST_TOOLS =		glib-mkenums glib-genmarshal glib-compile-resources \
			glib-compile-schemas gdbus-codegen gio-querymodules
HOST_INI =		${.OBJDIR}/host-tools.ini
# Meson, shared by every external library (the pinned one Mesa uses).
VENV =			${ROOT_BINARY_DIR:U${.OBJDIR}}/extlib-venv
REQUIREMENTS =		${ROOT_SOURCE_DIR}/BSD/lib/mesa/requirements.txt \
			${ROOT_SOURCE_DIR}/BSD/lib/extlib-requirements.txt
PIP_WHEEL =		pip-25.0.1-py3-none-any.whl
PIP_URL =		https://files.pythonhosted.org/packages/c9/bc/b7db44f5f39f9d0494071bddae6880eb645970366d0a200022a1a93d57f5/${PIP_WHEEL}
PIP_SHA256 =		c46efd13b6aa8279f33f2864459c8ce587ea6a1a59ee20de055868d8f7688f7f

TARGET_FLAGS =		-target x86_64-apple-macosx10.15 --sysroot=${SDK} -mmacos-version-min=10.15
WARN_FLAGS =		-Wno-nullability-completeness -Wno-incompatible-sysroot

# The toolchain's clang refuses more than one *_DEPLOYMENT_TARGET in the
# environment; the flags set the target already. pkg-config sees the SDK
# only, and puts the SDK before -I and -L only, not before variables such
# as giomoduledir (pkgconf, Ubuntu 24.04's, does so unless told to follow
# freedesktop.org pkg-config's rules).
TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET -u IPHONEOS_DEPLOYMENT_TARGET \
		-u TVOS_DEPLOYMENT_TARGET -u WATCHOS_DEPLOYMENT_TARGET \
		-u XROS_DEPLOYMENT_TARGET -u DRIVERKIT_DEPLOYMENT_TARGET \
		PATH=${VENV}/bin:${HOST_PREFIX}/bin:$${PATH} \
		PKG_CONFIG_LIBDIR=${SDK}/usr/lib/pkgconfig:${SDK}/usr/local/lib/pkgconfig:${SDK}${PRIVATE_DEV}/lib/pkgconfig:${SDK}${MEDIA_DEV}/lib/pkgconfig \
		PKG_CONFIG_PATH= \
		PKG_CONFIG_SYSROOT_DIR=${SDK} PKG_CONFIG_FDO_SYSROOT_RULES=1 ${EXTLIB_ENV}
.if defined(EXTLIB_HOST) && ${EXTLIB_HOST} == "yes"
# For the build host: its compilers, and the libraries built for it before.
TOOLENV =	env -u MACOSX_DEPLOYMENT_TARGET PATH=${VENV}/bin:${HOST_PREFIX}/bin:$${PATH} \
		PKG_CONFIG_PATH=${HOST_PREFIX}/lib/pkgconfig \
		LDFLAGS="-Wl,-rpath,${HOST_PREFIX}/lib" ${EXTLIB_ENV}
.endif

all: install-extlib

# The tree with our patches, made again when they or the manifest change,
# or the list of patches (a patch taken off the list changes no file the
# tree depends on otherwise). Their dates only say when to look: the
# stamp holds a checksum of the patches, the manifests and the list, and
# the tree is made again only when it differs, so a recipe edited for
# anything else (a comment, an option, ninja's jobs) keeps it. A source
# tree in the repository (EXTLIB_SOURCE) is copied again whenever its
# Makefile changes, as before: its files are not in the checksum. An
# autotools tree's
# generated files are made newer than their sources, in their order
# (aclocal.m4, then what is made from it, a second later: the same instant
# is not enough, as find touches them in its own order), both in the past:
# a newer configure checks that a file it creates is not older than its
# own files, to the hundredth of a second. A tree copied from the
# repository has its files' dates in checkout order, and make would run
# configure again, without the environment it was first given (libtool then
# takes the build host's GNU ld).
.if defined(EXTLIB_SOURCE)
_EXTLIB_ORIGIN =	${.CURDIR}/Makefile
_EXTLIB_PRISTINE =	echo ${EXTLIB_SOURCE}
.else
_EXTLIB_ORIGIN =	${EXTLIB_MANIFEST}
_EXTLIB_PRISTINE =	${FETCH} ${EXTLIB_MANIFEST} ${EXTLIB_CACHE}
.endif
_EXTLIB_TREE_FILES =	${EXTLIB_PATCHES:@p@${EXTLIB_DIR}/patches/${p}@} ${_EXTLIB_ORIGIN} \
			${EXTLIB_SUBPROJECTS:@p@${EXTLIB_DIR}/MANIFEST.${p}@}
_EXTLIB_TREE_KEY =	{ echo ${EXTLIB_SYSTEM:Q} ${EXTLIB_PATCHES:Q} ${EXTLIB_SUBPROJECTS:Q} \
			    ${EXTLIB_SUBPROJECTS_DIR:Q} ${_EXTLIB_PRISTINE:Q}; \
			  cat ${_EXTLIB_TREE_FILES}; } | cksum
${SRC}/.minkar-patches: ${_EXTLIB_TREE_FILES} ${.CURDIR}/Makefile
	@key=$$(${_EXTLIB_TREE_KEY}) && \
	if [ -d ${SRC} ] && [ "$$key" = "$$(cat ${.TARGET} 2>/dev/null)" ]; then \
		touch ${.TARGET}; exit 0; \
	fi && \
	echo "${EXTLIB}: source tree made with its patches" && \
	pristine=$$(${_EXTLIB_PRISTINE}) && \
	rm -rf ${SRC} ${SRC}.part && cp -a $$pristine ${SRC}.part && \
	for sp in ${EXTLIB_SUBPROJECTS}; do \
		dir=$$(${FETCH} ${EXTLIB_DIR}/MANIFEST.$$sp ${EXTLIB_CACHE}) || exit 1; \
		mkdir -p ${SRC}.part/${EXTLIB_SUBPROJECTS_DIR} && rm -rf ${SRC}.part/${EXTLIB_SUBPROJECTS_DIR}/$$sp && \
		    cp -a $$dir ${SRC}.part/${EXTLIB_SUBPROJECTS_DIR}/$$sp || exit 1; \
	done && \
	for p in ${EXTLIB_PATCHES}; do \
		patch -s -p1 -d ${SRC}.part < ${EXTLIB_DIR}/patches/$$p || exit 1; \
	done && \
	if [ "${EXTLIB_SYSTEM}" = autotools ]; then \
		t=$$(($$(date +%s) - 2)) && \
		find ${SRC}.part -name aclocal.m4 -exec touch -d @$$t {} + && \
		find ${SRC}.part \( -name configure -o -name config.h.in -o \
		    -name Makefile.in \) -exec touch -d @$$((t + 1)) {} +; \
	fi && \
	mv ${SRC}.part ${SRC} && \
	echo "$$key" > ${.TARGET}

# The build files for each system: Meson's cross file (with its linker
# wrapper), a CMake toolchain file, or the environment autotools takes.
# Each is written to a new file that replaces the old one only when its
# text changed: Meson and the CMake build files read them and redo the
# whole configuration when one of them is newer, as after an edit to
# this file that does not change them.
_EXTLIB_REPLACE =	if cmp -s ${.TARGET}.new ${.TARGET}; then rm -f ${.TARGET}.new; \
			else mv ${.TARGET}.new ${.TARGET}; fi

${CROSS}: ${ROOT_SOURCE_DIR}/BSD/lib/mesa/minkar-cross.ini.in ${ROOT_SOURCE_DIR}/BSD/lib/mesa/ld64-meson.in \
    ${MK_DIR}/minkar.extlib.mk
	sed -e 's|@TC@|${TC}|g' ${ROOT_SOURCE_DIR}/BSD/lib/mesa/ld64-meson.in > ${LDWRAP}.new
	chmod 0755 ${LDWRAP}.new
	if cmp -s ${LDWRAP}.new ${LDWRAP}; then rm -f ${LDWRAP}.new; else mv ${LDWRAP}.new ${LDWRAP}; fi
	sed -e 's|@TC@/clang++|${EXTLIB_CXX}|g' -e 's|@TC@/clang|${EXTLIB_CC}|g' \
	    -e 's|@TC@|${TC}|g' -e 's|@SDK@|${SDK}|g' -e 's|@LD@|${LDWRAP}|g' \
	    ${ROOT_SOURCE_DIR}/BSD/lib/mesa/minkar-cross.ini.in > ${.TARGET}.new
	echo "sys_root = '${SDK}'" >> ${.TARGET}.new
	sed -i "s|^pkg_config_libdir = .*|pkg_config_libdir = ['${SDK}/usr/lib/pkgconfig', '${SDK}/usr/local/lib/pkgconfig', '${SDK}${PRIVATE_DEV}/lib/pkgconfig']|" ${.TARGET}.new
	${_EXTLIB_REPLACE}

# The build host's tools, as a second cross file: every one of them,
# built yet or not, so the file is the same whatever the order of the
# build. (It used to name only the tools glib/host had installed when the
# Makefile was read: the libraries read before it got an empty file, and
# the next pass, finding the tools, set them up and built them again.) A
# library whose build runs one of them waits for glib/host (SUBDIR_DEPEND);
# Meson looks a tool up only when a build asks for it.
${HOST_INI}: ${MK_DIR}/minkar.extlib.mk
	{ echo '[binaries]'; \
	  for t in ${HOST_TOOLS}; do echo "$$t = '${HOST_PREFIX}/bin/$$t'"; done; } > ${.TARGET}.new
	${_EXTLIB_REPLACE}

# No CMAKE_OSX_ARCHITECTURES: the target's -target flag names the
# architecture. Set here as a plain variable, a project whose policies
# predate CMP0126 saw it empty on its first run and x86_64 on every later
# one, run by ninja: that run renamed the precompiled headers, rebuilt
# every file that uses one (all of WebKit), and passed them as
# "-Xarch_x86_64 -include", a form in which ccache does not see the
# precompiled header and serves objects built with an older one.
${CMAKE_TC}: ${MK_DIR}/minkar.extlib.mk
	{ echo 'set(CMAKE_SYSTEM_NAME Darwin)'; \
	  echo 'set(CMAKE_SYSTEM_PROCESSOR x86_64)'; \
	  echo 'set(CMAKE_C_COMPILER ${EXTLIB_CC})'; \
	  echo 'set(CMAKE_CXX_COMPILER ${EXTLIB_CXX})'; \
	  echo 'set(CMAKE_AR ${TC}/llvm-ar)'; \
	  echo 'set(CMAKE_RANLIB ${TC}/llvm-ranlib)'; \
	  echo 'set(CMAKE_INSTALL_NAME_TOOL ${TC}/install_name_tool)'; \
	  echo 'set(CMAKE_LINKER ${TC}/ld64)'; \
	  echo 'set(CMAKE_OSX_SYSROOT ${SDK})'; \
	  echo 'set(CMAKE_OSX_DEPLOYMENT_TARGET 10.15)'; \
	  echo 'set(CMAKE_C_FLAGS_INIT "${TARGET_FLAGS} ${WARN_FLAGS}")'; \
	  echo 'set(CMAKE_CXX_FLAGS_INIT "${TARGET_FLAGS} ${WARN_FLAGS}")'; \
	  echo 'set(CMAKE_SHARED_LINKER_FLAGS_INIT "${TARGET_FLAGS} -fuse-ld=${TC}/ld64")'; \
	  echo 'set(CMAKE_EXE_LINKER_FLAGS_INIT "${TARGET_FLAGS} -fuse-ld=${TC}/ld64")'; \
	  echo 'set(CMAKE_MODULE_LINKER_FLAGS_INIT "${TARGET_FLAGS} -fuse-ld=${TC}/ld64")'; \
	  echo 'set(CMAKE_FIND_ROOT_PATH ${SDK})'; \
	  echo 'set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)'; \
	  echo 'set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)'; \
	  echo 'set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)'; \
	  echo 'set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)'; \
	} > ${.TARGET}.new
	${_EXTLIB_REPLACE}

# The linker in CC itself (libtool drops LDFLAGS when it links a library),
# unused when CC only compiles. Libtool links a library with undefined
# symbols allowed unless the deployment target says a recent system.
AUTOTOOLS_ENV =	CC="${EXTLIB_CC} ${TARGET_FLAGS} -fuse-ld=${TC}/ld64 -Qunused-arguments" \
		CXX="${EXTLIB_CXX} ${TARGET_FLAGS} -fuse-ld=${TC}/ld64 -Qunused-arguments" \
		CFLAGS="-O2 ${WARN_FLAGS}" CXXFLAGS="-O2 ${WARN_FLAGS}" \
		LDFLAGS="-fuse-ld=${TC}/ld64" AR=${TC}/llvm-ar RANLIB=${TC}/llvm-ranlib \
		NM=${TC}/llvm-nm STRIP=${TC}/llvm-strip LD=${TC}/ld64 \
		OTOOL=${TC}/otool OTOOL64=${TC}/otool lt_cv_prog_gnu_ld=no \
		MACOSX_DEPLOYMENT_TARGET=10.15

# Meson, pinned, in a venv shared by the external libraries. They build in
# parallel: under a lock, the first one makes it and the others wait and
# find it made (a second one would remove it while the first runs Meson).
${VENV}/.minkar-requirements: ${REQUIREMENTS}
	mkdir -p ${EXTLIB_CACHE} ${VENV:H}
	exec 9> ${VENV}.lock && flock 9 && \
	if [ -f ${.TARGET} ] && [ -z "$$(find ${REQUIREMENTS} -newer ${.TARGET})" ]; then \
		exit 0; \
	fi && \
	{ test -f ${EXTLIB_CACHE}/${PIP_WHEEL} || \
	    curl -sfL --retry 5 --retry-delay 3 --retry-all-errors -o ${EXTLIB_CACHE}/${PIP_WHEEL} ${PIP_URL}; } && \
	echo "${PIP_SHA256}  ${EXTLIB_CACHE}/${PIP_WHEEL}" | sha256sum -c --quiet && \
	rm -rf ${VENV} && ${PYTHON3} -m venv --without-pip ${VENV} && \
	${VENV}/bin/python ${EXTLIB_CACHE}/${PIP_WHEEL}/pip install -q --disable-pip-version-check \
	    --require-hashes ${REQUIREMENTS:@r@-r ${r}@} && \
	cat ${REQUIREMENTS} | cksum > ${.TARGET}

EXTLIB_TOP =	${SRC}${EXTLIB_SUBDIR:D/${EXTLIB_SUBDIR}}

# ninja's jobs: bmake's (ninja's default, the CPUs plus two, when bmake
# runs alone), held back while the machine is loaded (NESTED_LOAD, from
# the top Makefile). A library on the stage's critical path can set its
# own (WPE WebKit's).
NINJA_JOBS ?=	${.MAKE.JOBS:D-j${.MAKE.JOBS}} ${NESTED_LOAD}

# How each build system configures, builds and installs.
.if defined(EXTLIB_HOST) && ${EXTLIB_HOST} == "yes"
.if ${EXTLIB_SYSTEM} == "meson"
SETUP_DEPS =	${VENV}/.minkar-requirements
SETUP_CMD =	meson setup ${BUILD} ${EXTLIB_TOP} --wrap-mode=nodownload -Dbuildtype=release \
		-Dprefix=${HOST_PREFIX} -Dlibdir=lib ${EXTLIB_OPTIONS}
.elif ${EXTLIB_SYSTEM} == "cmake"
SETUP_DEPS =
SETUP_CMD =	cmake -G Ninja -S ${EXTLIB_TOP} -B ${BUILD} -DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_INSTALL_PREFIX=${HOST_PREFIX} -DCMAKE_INSTALL_LIBDIR=lib \
		-DCMAKE_INSTALL_RPATH=${HOST_PREFIX}/lib ${EXTLIB_OPTIONS}
.else
.error minkar.extlib.mk: EXTLIB_HOST builds with meson or cmake
.endif
BUILD_CMD =	ninja -C ${BUILD} ${NINJA_JOBS} ${EXTLIB_TARGETS}
.elif ${EXTLIB_SYSTEM} == "meson"
SETUP_DEPS =	${CROSS} ${HOST_INI} ${VENV}/.minkar-requirements
SETUP_CMD =	meson setup ${BUILD} ${EXTLIB_TOP} --cross-file=${CROSS} --cross-file=${HOST_INI} \
		--wrap-mode=nodownload \
		-Dbuildtype=release -Dprefix=/usr -Dlibdir=lib -Ddefault_library=shared ${EXTLIB_OPTIONS}
BUILD_CMD =	ninja -C ${BUILD} ${NINJA_JOBS} ${EXTLIB_TARGETS}
STAGE_CMD =	DESTDIR=${STAGE} ninja -C ${BUILD} install
.elif ${EXTLIB_SYSTEM} == "cmake"
SETUP_DEPS =	${CMAKE_TC}
SETUP_CMD =	cmake -G Ninja -S ${EXTLIB_TOP} -B ${BUILD} -DCMAKE_TOOLCHAIN_FILE=${CMAKE_TC} \
		-DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
		-DCMAKE_INSTALL_NAME_DIR=${LIB_DEST} -DBUILD_SHARED_LIBS=ON ${EXTLIB_OPTIONS}
BUILD_CMD =	ninja -C ${BUILD} ${NINJA_JOBS} ${EXTLIB_TARGETS}
STAGE_CMD =	DESTDIR=${STAGE} ninja -C ${BUILD} install
.elif ${EXTLIB_SYSTEM} == "autotools"
SETUP_DEPS =
SETUP_CMD =	mkdir -p ${BUILD} && cd ${BUILD} && ${AUTOTOOLS_ENV} ${EXTLIB_TOP}/configure \
		--host=x86_64-apple-darwin19 \
		--build=$$(sh $$(ls ${EXTLIB_TOP}/config.guess ${EXTLIB_TOP}/build-aux/config.guess 2>/dev/null | head -1)) \
		--prefix=/usr --libdir=/usr/lib --enable-shared --disable-static ${EXTLIB_OPTIONS}
BUILD_CMD =	gmake -C ${BUILD} ${EXTLIB_TARGETS}
STAGE_CMD =	gmake -C ${BUILD} DESTDIR=${STAGE} install
.elif ${EXTLIB_SYSTEM} == "configure"
# The project's own script: the compilers and the target in EXTLIB_OPTIONS.
SETUP_DEPS =
SETUP_CMD =	mkdir -p ${BUILD} && cd ${BUILD} && ${EXTLIB_TOP}/configure \
		--prefix=/usr --libdir=/usr/lib ${EXTLIB_OPTIONS}
BUILD_CMD =	gmake -C ${BUILD} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} ${EXTLIB_TARGETS}
STAGE_CMD =	gmake -C ${BUILD} DESTDIR=${STAGE} install
.else
.error minkar.extlib.mk: EXTLIB_SYSTEM ${EXTLIB_SYSTEM}: meson, cmake, autotools or configure
.endif
.if ${EXTLIB_SYSTEM} == "autotools" && !(defined(EXTLIB_HOST) && ${EXTLIB_HOST} == "yes")
BUILD_CMD =	gmake -C ${BUILD} -j${.MAKE.JOBS:U1} ${NESTED_LOAD} ${EXTLIB_TARGETS}
.endif

.if defined(EXTLIB_STAGE_CMD)
STAGE_CMD =	${EXTLIB_STAGE_CMD}
.endif

# Like the tree, the configuration is keyed by what it is made from, not by
# the dates of the recipe and this file: the configure command and its
# environment as given (EXTLIB_OPTIONS, EXTLIB_ENV), the build files
# (SETUP_DEPS: the CMake toolchain file, Meson's cross files, the pinned
# Meson) and the tree's own key. When the key is the same, nothing is
# configured or built again. When only the configuration changed, a CMake
# build is configured again in place, from an empty cache (an option taken
# off the command line does not stay in it), and ninja builds again only
# what the new configuration changes; a new tree, or another build system,
# starts from an empty build directory.
_EXTLIB_SETUP_KEY =	{ echo ${SETUP_CMD:Q}; echo ${TOOLENV:Q}; \
			  cat ${SETUP_DEPS} ${SRC}/.minkar-patches; } | cksum
${BUILD}/.minkar-setup: ${SRC}/.minkar-patches ${SETUP_DEPS} ${.CURDIR}/Makefile ${MK_DIR}/minkar.extlib.mk
	@key=$$(${_EXTLIB_SETUP_KEY}) && \
	if [ "$$key" = "$$(cat ${.TARGET} 2>/dev/null)" ]; then \
		touch ${.TARGET}; exit 0; \
	fi && \
	tree=$$(cat ${SRC}/.minkar-patches) && \
	if [ ${EXTLIB_SYSTEM} = cmake ] && [ -f ${BUILD}/CMakeCache.txt ] && \
	    [ "$$tree" = "$$(cat ${BUILD}/.minkar-tree 2>/dev/null)" ]; then \
		echo "${EXTLIB}: configured again, its build kept"; \
		rm -rf ${BUILD}/CMakeCache.txt ${BUILD}/CMakeFiles/[0-9]*; \
	else \
		echo "${EXTLIB}: configured from an empty build directory"; \
		rm -rf ${BUILD}; \
	fi && \
	{ ${TOOLENV} sh -c '${SETUP_CMD}' > ${.OBJDIR}/setup.log 2>&1 || \
	    { tail -40 ${.OBJDIR}/setup.log; exit 1; }; } && \
	echo "$$tree" > ${BUILD}/.minkar-tree && echo "$$key" > ${.TARGET}

build-extlib: .PHONY ${BUILD}/.minkar-setup
	${TOOLENV} sh -c '${BUILD_CMD}'
.if defined(EXTLIB_TEST_BUILD)
	${TOOLENV} ${AUTOTOOLS_ENV} sh -c '${EXTLIB_TEST_BUILD}'
.endif

.if defined(EXTLIB_TEST) && ${EXTLIB_TEST} == "yes"
EXTLIB_TEST_PATH ?= /usr/local/tests/w0/${EXTLIB}
TEST_DIR =	${SYSROOT_DIR}${EXTLIB_TEST_PATH}
_install-extlib: .PHONY
	rm -rf ${STAGE} ${TEST_DIR}
	${TOOLENV} sh -c '${STAGE_CMD}' > ${.OBJDIR}/stage.log 2>&1 || \
	    { tail -40 ${.OBJDIR}/stage.log; exit 1; }
	mkdir -p ${TEST_DIR}
	for f in ${EXTLIB_TEST_FILES}; do \
		case $$f in build/*) src=${BUILD}/$${f#build/};; src/*) src=${SRC}/$${f#src/};; \
		    *) src=${STAGE}/$$f;; esac; \
		test -e $$src || { echo "minkar.extlib.mk: $$f not built" >&2; exit 1; }; \
		rsync -rLc $$src ${TEST_DIR}/ || exit 1; \
	done
	# The system's libraries, not the test build's own: a library of the
	# build (@rpath, or a path in the build) is /usr/lib's when the system
	# has it, else a copy beside the tests.
	find ${TEST_DIR} -type f | while read -r f; do \
		${TC}/otool -L "$$f" 2>/dev/null | \
		    awk 'NR > 1 && ($$1 ~ /^@rpath\// || $$1 ~ /^\/usr\/lib\/[^\/]*$$/ || \
		        index($$1, "${.OBJDIR}/") == 1) { print $$1 }' | \
		while read -r dep; do \
			name=$${dep##*/}; \
			case $$dep in /usr/lib/*) [ -e ${SYSROOT_DIR}$$dep ] && continue;; esac; \
			here=$$(find ${TEST_DIR} \( -name $$name -o -name $${name%.dylib}.so \) | head -1); \
			if [ -e ${SYSROOT_DIR}${PRIVATE_LIB}/$$name ]; then new=${PRIVATE_LIB}/$$name; \
			elif [ -e ${SYSROOT_DIR}/usr/lib/$$name ]; then new=/usr/lib/$$name; \
			elif [ -n "$$here" ]; then new=${EXTLIB_TEST_PATH}/$${here#${TEST_DIR}/}; \
			else \
				built=$$(find ${BUILD} -name $$name | head -1); \
				[ -n "$$built" ] || { echo "minkar.extlib.mk: $$name not found" >&2; exit 1; }; \
				rsync -cL $$built ${TEST_DIR}/ || exit 1; \
				new=${EXTLIB_TEST_PATH}/$$name; \
			fi; \
			${TC}/install_name_tool -change $$dep $$new "$$f" 2>/dev/null; \
		done; \
	done; true
	# Libraries among the tests answer to where they are now.
	find ${TEST_DIR} \( -name '*.dylib' -o -name '*.so' \) -type f | while read -r f; do \
		${TC}/install_name_tool -id ${EXTLIB_TEST_PATH}/$${f#${TEST_DIR}/} "$$f"; \
		${TC}/otool -L "$$f" | awk '$$1 ~ /^@rpath\// || index($$1, "${.OBJDIR}/") == 1 { print $$1 }' | \
		while read -r dep; do \
			n=$${dep##*/}; \
			if [ -e ${TEST_DIR}/$$n ]; then n=${EXTLIB_TEST_PATH}/$$n; \
			elif [ -e ${SYSROOT_DIR}${PRIVATE_LIB}/$$n ]; then n=${PRIVATE_LIB}/$$n; else n=/usr/lib/$$n; fi; \
			${TC}/install_name_tool -change $$dep $$n "$$f"; \
		done; \
	done; true
	if [ -f ${.CURDIR}/run.sh ]; then install -C -m 0755 ${.CURDIR}/run.sh ${TEST_DIR}/run.sh; fi
	# What is left out, and why (if anything is).
	if [ -f ${.CURDIR}/skip.txt ]; then install -C -m 0644 ${.CURDIR}/skip.txt ${TEST_DIR}/; fi
.elif defined(EXTLIB_HOST) && ${EXTLIB_HOST} == "yes"
_install-extlib: .PHONY
	mkdir -p ${HOST_PREFIX}
	${TOOLENV} ninja -C ${BUILD} install > ${.OBJDIR}/stage.log 2>&1 || \
	    { tail -40 ${.OBJDIR}/stage.log; exit 1; }
.else
# Staged, then copied: headers, libraries and pkg-config files to the SDK
# (pkg-config's sysroot makes their paths the SDK's), the libraries to the
# sysroot, at LIB_DEST and DEV_DEST. Each library's install name is
# LIB_DEST/<its name>; a private library's pkg-config file says where it
# is. A reference to another library of the build (@rpath) is to it at
# LIB_DEST.
PC_FIX =	-e 's|^prefix=.*|prefix=${DEV_DEST}|' -e 's|^libdir=.*|libdir=${LIB_DEST}|' \
		-e 's|^includedir=/usr/include|includedir=${DEV_DEST}/include|'
.if ${DEV_DEST} != "/usr"
# Out of the default paths: the -I and -L a file written for /usr leaves out.
PC_FIX +=	-e '/^Cflags:/{/-I/!s|^Cflags:|Cflags: -I$${includedir}|;}' \
		-e '/^Libs:/{/-L/!s|^Libs:|Libs: -L$${libdir}|;}'
.endif
_install-extlib: .PHONY
	rm -rf ${STAGE}
	${TOOLENV} sh -c '${STAGE_CMD}' > ${.OBJDIR}/stage.log 2>&1 || \
	    { tail -40 ${.OBJDIR}/stage.log; exit 1; }
.for f in ${EXTLIB_STAGE_REMOVE}
	rm -f ${STAGE}/usr/${f}
.endfor
	mkdir -p ${SDK}${DEV_DEST}/include ${SDK}${DEV_DEST}/lib/pkgconfig ${SDK}${LIB_DEST} \
	    ${SYSROOT_DIR}${LIB_DEST}
	# Copied with rsync -c: a file whose contents are the same keeps its
	# date, so what depends on it is not rebuilt (harfbuzz on freetype,
	# libsoup on glib...) when this library is installed again unchanged.
	if [ -d ${STAGE}/usr/include ]; then rsync -rlc ${STAGE}/usr/include/ ${SDK}${DEV_DEST}/include/ || exit 1; fi
	if [ -d ${STAGE}/usr/lib/pkgconfig ]; then \
		for pc in ${STAGE}/usr/lib/pkgconfig/*.pc; do \
			out=${SDK}${DEV_DEST}/lib/pkgconfig/$${pc##*/}; \
			sed ${PC_FIX} $$pc > $$out.new || exit 1; \
			if cmp -s $$out.new $$out; then rm -f $$out.new; else mv -f $$out.new $$out; fi; \
		done; \
	fi
	# Other directories of lib (configuration headers: glib-2.0/include).
	for d in ${STAGE}/usr/lib/*/; do \
		case $$d in */pkgconfig/|*/webkit/) ;; \
		*) if [ -d "$$d" ]; then rsync -rlc "$${d%/}" ${SDK}${LIB_DEST}/ || exit 1; fi ;; esac; \
	done
	# A library with no dylibs (only data, as xkeyboard-config) has no lib.
	[ -z "${EXTLIB_LIBS}" ] || cd ${STAGE}/usr/lib && for lib in ${EXTLIB_LIBS}; do \
		test -f $$lib || { echo "minkar.extlib.mk: $$lib not built" >&2; exit 1; }; \
		${TC}/install_name_tool -id ${LIB_DEST}/$$lib $$lib 2>/dev/null; \
		for dep in $$(${TC}/otool -L $$lib | awk 'NR > 1 { print $$1 }'); do \
			n=$${dep##*/}; \
			case $$dep in @rpath/*|/usr/lib/*) ;; *) continue;; esac; \
			[ -e ${STAGE}/usr/lib/$$n ] && [ $$dep != ${LIB_DEST}/$$n ] || continue; \
			${TC}/install_name_tool -change $$dep ${LIB_DEST}/$$n $$lib || exit 1; \
		done; \
		base=$${lib%%.*}; \
		for f in $$base.*dylib; do \
			rsync -lc $$f ${SDK}${LIB_DEST}/ && rsync -lc $$f ${SYSROOT_DIR}${LIB_DEST}/ || exit 1; \
		done; \
	done
	for m in ${EXTLIB_MODULES}; do \
		f=${STAGE}/usr/$$m; test -f $$f || { echo "minkar.extlib.mk: $$m not built" >&2; exit 1; }; \
		for dep in $$(${TC}/otool -L $$f | awk '$$1 ~ /^@rpath\// { print $$1 }'); do \
			${TC}/install_name_tool -change $$dep ${LIB_DEST}/$${dep#@rpath/} $$f || exit 1; \
		done; \
		mkdir -p ${SYSROOT_DIR}/usr/$${m%/*} && rsync -c $$f ${SYSROOT_DIR}/usr/$$m || exit 1; \
	done
	for f in ${EXTLIB_SDK_FILES}; do \
		d=${SDK}${DEV_DEST}/$${f#usr/}; \
		mkdir -p $${d%/*} && rsync -c ${STAGE}/$$f $$d || exit 1; \
	done
	for d in ${EXTLIB_DATA}; do \
		test -e ${STAGE}/$$d || { echo "minkar.extlib.mk: $$d not installed" >&2; exit 1; }; \
		mkdir -p ${SYSROOT_DIR}/$${d%/*} && \
		rsync -rlc --delete ${STAGE}/$$d ${SYSROOT_DIR}/$${d%/*}/ || exit 1; \
	done
.if !empty(EXTLIB_LICENSES)
	mkdir -p ${SYSROOT_DIR}/usr/share/licenses/${EXTLIB}
	cd ${SRC} && install -C -m 0444 ${EXTLIB_LICENSES} ${SYSROOT_DIR}/usr/share/licenses/${EXTLIB}/
.endif
.endif

# Installed again only when it can have changed: the build made a file
# newer than the last installation (ninja's own logs aside), the recipe or
# this file changed, or what it installs is not there (a new sysroot). An
# unchanged library otherwise goes through its whole staging install, its
# install names and a checksum of every file, in every pass of the stage.
_INSTALLED =	${.OBJDIR}/.minkar-installed
.if defined(EXTLIB_TEST) && ${EXTLIB_TEST} == "yes"
_INSTALLS =	${TEST_DIR}
# A test's runner and its list of left-out tests are installed with it.
_INSTALL_INPUTS =
.for f in run.sh skip.txt
.if exists(${.CURDIR}/${f})
_INSTALL_INPUTS += ${.CURDIR}/${f}
.endif
.endfor
.elif defined(EXTLIB_HOST) && ${EXTLIB_HOST} == "yes"
_INSTALLS =	${HOST_PREFIX}
.else
_INSTALLS =	${EXTLIB_LIBS:@l@${SYSROOT_DIR}${LIB_DEST}/${l}@} \
		${EXTLIB_DATA:@d@${SYSROOT_DIR}/${d}@} \
		${EXTLIB_MODULES:@m@${SYSROOT_DIR}/usr/${m}@}
.endif
install-extlib: .PHONY build-extlib
	@uptodate=yes; \
	for f in ${.CURDIR}/Makefile ${MK_DIR}/minkar.extlib.mk ${_INSTALL_INPUTS}; do \
		[ ${_INSTALLED} -nt $$f ] || uptodate=no; \
	done; \
	for f in ${_INSTALLS}; do [ -e $$f ] || uptodate=no; done; \
	if [ $$uptodate = yes ] && [ -z "$$(find ${BUILD} -newer ${_INSTALLED} \
	    ! -name .ninja_log ! -name .ninja_deps -print -quit)" ]; then \
		echo "${EXTLIB}: installed, unchanged"; \
	else \
		rm -f ${_INSTALLED} && cd ${.CURDIR} && ${MAKE} _install-extlib && \
		touch ${_INSTALLED}; \
	fi

clean: .PHONY
	rm -rf ${_INSTALLED} ${SRC} ${BUILD} ${STAGE} ${CROSS} ${LDWRAP} ${CMAKE_TC} ${.OBJDIR}/setup.log ${.OBJDIR}/stage.log

.include <bsd.prog.mk>
