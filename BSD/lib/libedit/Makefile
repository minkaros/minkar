# From ravynOS.
# Modifications Copyright (c) 2026 The Minkar contributors
#
# getline, strlcpy/strlcat and wcsdup (with its reallocarr) come from libc,
# as upstream's configure would decide. vis/unvis do not: libc's are the
# older ones (other flag values, no VIS_DQ, VIS_SHELL or VIS_NOLOCALE), so
# libedit keeps its own, built hidden so that it does not export them.
SUBDIR =
MK_WERROR = no
LIB = edit

.PATH: ${.CURDIR}/src
SRCS =  chared.c \
        chartype.c \
        common.c \
        el.c \
        eln.c \
        emacs.c \
        filecomplete.c \
        hist.c \
        history.c \
        historyn.c \
        keymacro.c \
        literal.c \
        map.c \
        parse.c \
        prompt.c \
        read.c \
        readline.c \
        refresh.c \
        search.c \
        sig.c \
        terminal.c \
        tokenizer.c \
        tokenizern.c \
        tty.c \
        unvis.c \
        vi.c \
        vis.c \
        vi.h \
        emacs.h \
        common.h \
        func.h \
        fcns.h \
        help.h

CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-I${.CURDIR}/src -I${.CURDIR} -I${.OBJDIR}
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -fuse-ld=${LD}

CFLAGS.vis.c =	-fvisibility=hidden
CFLAGS.unvis.c =	-fvisibility=hidden

AHDR = vi.h emacs.h common.h 
ASRC = $(.CURDIR)/src/vi.c $(.CURDIR)/src/emacs.c $(.CURDIR)/src/common.c

all: lib${LIB}.dylib

.for f in emacs vi common
${f}.h: ${.CURDIR}/src/${f}.c
	AWK=awk sh ${.CURDIR}/src/makelist -h ${.ALLSRC} > ${.TARGET} 
.endfor

fcns.h: ${AHDR}
	AWK=awk sh ${.CURDIR}/src/makelist -fh ${.ALLSRC} > ${.TARGET}

func.h: ${AHDR}
	AWK=awk sh ${.CURDIR}/src/makelist -fc ${.ALLSRC} > ${.TARGET}

help.h: ${ASRC}
	AWK=awk sh ${.CURDIR}/src/makelist -bh ${.ALLSRC} > ${.TARGET}

# The reference platform's names and versions: the library is
# /usr/lib/libedit.3.dylib, compatibility version 2.0.0, current version
# 3.0.0 (what programs record, as LibreOffice's Python readline module
# does); libedit.dylib and libreadline.dylib are links to it. Programs
# linked before 16 Dec 2026 recorded libedit.dylib, version 1.0: the link
# and the higher compatibility version keep them loading. The Makefile is
# a dependency: it holds the name and the versions.
lib${LIB}.dylib: lib${LIB}.a ${.CURDIR}/Makefile
	${CC} ${LDFLAGS} -shared -o ${.TARGET} \
	  -Wl,-install_name,/usr/lib/libedit.3.dylib \
	  -Wl,-current_version,3.0.0 -Wl,-compatibility_version,2.0.0 \
	  -Wl,-force_load,${.OBJDIR}/lib${LIB}.a -lncurses
.for d in ${MINKAR_SDKROOT} ${SYSROOT_DIR}
	rm -f ${d}/usr/lib/libedit.dylib
	rsync -cL ${.OBJDIR}/lib${LIB}.dylib ${d}/usr/lib/libedit.3.dylib
	ln -sf libedit.3.dylib ${d}/usr/lib/libedit.dylib
	# As on the reference platform: libedit is also the readline library.
	ln -sf libedit.dylib ${d}/usr/lib/libreadline.dylib
.endfor
	mkdir -p ${MINKAR_SDKROOT}/usr/include/editline ${MINKAR_SDKROOT}/usr/include/readline
	# By content: unchanged headers keep their dates.
	rsync -c ${.CURDIR}/src/histedit.h ${MINKAR_SDKROOT}/usr/include/
	rsync -c ${.CURDIR}/src/editline/readline.h ${MINKAR_SDKROOT}/usr/include/editline/
	ln -sf ../editline/readline.h ${MINKAR_SDKROOT}/usr/include/readline/readline.h
	ln -sf ../editline/readline.h ${MINKAR_SDKROOT}/usr/include/readline/history.h

.include <bsd.lib.mk>

