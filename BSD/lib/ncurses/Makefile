# ncurses, from ravynOS.
# Modifications Copyright (c) 2026 The Minkar contributors

all: ${.OBJDIR}/.installed ${.OBJDIR}/.installed-5.4

# gmake gets as many jobs as this make (MAKEFLAGS is cleared: bmake's
# flags mean nothing to it).
NCURSES_JOBS =	-j${.MAKE.JOBS:U1} ${NESTED_LOAD}

# The terminfo database is compiled on the build host. Use a tic built from
# these sources without mixed-case names, so /usr/share/terminfo uses the
# hex directory names (61/, 41/, ...) that case-insensitive volumes need,
# as on macOS. The host's own tic would use letters (a/, A/, ...).
HOST_TIC = ${.OBJDIR}/host-tic/progs/tic

${HOST_TIC}: ${.CURDIR}/Makefile
	rm -rf ${.OBJDIR}/host-tic && mkdir -p ${.OBJDIR}/host-tic
	cd ${.OBJDIR}/host-tic && CC=${HOST_CC} CFLAGS= LDFLAGS= \
	    ${.CURDIR}/configure --without-ada --without-tests \
	    --without-cxx --without-cxx-binding --without-manpages \
	    --without-shared --with-normal --without-debug \
	    --enable-ext-colors --disable-mixed-case
	cd ${.OBJDIR}/host-tic && MAKEFLAGS="" ${TOOLS}/gmake ${NCURSES_JOBS} -C include && \
	    MAKEFLAGS="" ${TOOLS}/gmake ${NCURSES_JOBS} -C ncurses && \
	    MAKEFLAGS="" ${TOOLS}/gmake ${NCURSES_JOBS} -C progs tic

# The host tic is only needed to install: both builds run at the same time.
${.OBJDIR}/lib/libncurses.6.dylib: ${.CURDIR}/Makefile
	# edit_man.sh writes man_alias.sed (the programs' names in the pages)
	# only when it is missing: an earlier configure's would stay.
	rm -f ${.OBJDIR}/man_alias.sed
	CC=${CC} CXX=${CXX} \
	CFLAGS="--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}" \
	CXXFLAGS="--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN}" \
	LDFLAGS="--sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} -fuse-ld=${LD}" \
	${.CURDIR}/configure --prefix=/usr \
        --sysconfdir=/private/etc \
        --localstatedir=/private/var \
        --target=${CpuArch}-apple-darwin19 \
        --host=${CpuArch}-apple-darwin19 \
        --program-prefix= \
	--with-strip-program=${TOOLS}/strip \
        --without-ada --without-tests --enable-pc-files \
        --with-shared --with-normal --without-debug \
        --enable-rpath --without-dlsym --disable-lib-suffixes \
        --enable-termcap --enable-symlinks --enable-ext-colors \
        --enable-rgb-color --with-pthread --enable-pthreads-eintr \
        --enable-reentrant \
        --disable-mixed-case
	MAKEFLAGS="" ${TOOLS}/gmake ${NCURSES_JOBS}

${.OBJDIR}/.installed: ${.OBJDIR}/lib/libncurses.6.dylib ${HOST_TIC}
	# A comment of curses.h lists the files it was generated from: by their
	# names in this directory, not the build's. With its date, or gmake
	# would build everything that includes it again.
	sed 's#${.CURDIR}/##g' include/curses.h > include/curses.h.new && \
	    touch -r include/curses.h include/curses.h.new && \
	    mv -f include/curses.h.new include/curses.h
	# The SDK takes the libraries and headers; the full install (programs,
	# terminfo database, compiled with tic) goes to the root only.
	MAKEFLAGS="" ${TOOLS}/gmake install.libs install.includes DESTDIR=${MINKAR_SDKROOT}
	# The programs and their pages keep their own names (tput, clear,
	# reset...), not the cross-compiler's prefix configure would add;
	# earlier builds left prefixed ones behind.
	rm -f ${SYSROOT_DIR}/usr/bin/${CpuArch}-apple-darwin19-* \
	    ${SYSROOT_DIR}/usr/share/man/man1/${CpuArch}-apple-darwin19-*
	MAKEFLAGS="" tic_path=${HOST_TIC} ${TOOLS}/gmake install DESTDIR=${SYSROOT_DIR}
	touch ${.TARGET}

# libncurses.5.4: for binaries linked against /usr/lib/libncurses.5.4.dylib.
# It re-exports libncurses.6 and adds the terminfo variables (cur_term,
# boolnames, numnames, strnames) that the reentrant build has only as
# functions (minkar-compat/ncurses54.c).
COMPAT54 = ${.OBJDIR}/minkar-compat/libncurses.5.4.dylib
${COMPAT54}: ${.OBJDIR}/lib/libncurses.6.dylib ${.CURDIR}/minkar-compat/ncurses54.c
	mkdir -p ${.OBJDIR}/minkar-compat
	${CC} -O2 -dynamiclib --sysroot=${MINKAR_SDKROOT} \
	    -mmacos-version-min=${MACOS_VERSION_MIN} -fuse-ld=${LD} \
	    -I${.OBJDIR}/include -I${.CURDIR}/include \
	    -install_name /usr/lib/libncurses.5.4.dylib \
	    -compatibility_version 5.4.0 -current_version 5.4.0 \
	    -Wl,-reexport_library,${.OBJDIR}/lib/libncurses.6.dylib \
	    -o ${.TARGET} ${.CURDIR}/minkar-compat/ncurses54.c

${.OBJDIR}/.installed-5.4: ${COMPAT54} ${.OBJDIR}/.installed
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	mkdir -p ${d}/usr/lib
	rsync -cL ${COMPAT54} ${d}/usr/lib/libncurses.5.4.dylib
.endfor
	touch ${.TARGET}
