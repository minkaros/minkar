SUBDIR =
PROG=	bintrans
SRCS=	bintrans.c uuencode.c uudecode.c qp.c
MAN =
MK_WERROR = no
CFLAGS += -I${ROOT_SOURCE_DIR}/BSD/lib/libbsdcompat/include -include bsdcompat.h
LDADD += -L${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/BSD/lib/libbsdcompat -lbsdcompat -lresolv

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/usr/bin
	# Only the reference system's names (it acts by the name it is run
	# as): base64, uuencode, uudecode; not bintrans, b64encode, b64decode
	# (maintainer, 4 Dec 2026).
	install -C -m 0555 ${PROG} ${SYSROOT_DIR}/usr/bin/base64
	ln -f ${SYSROOT_DIR}/usr/bin/base64 ${SYSROOT_DIR}/usr/bin/uuencode
	ln -f ${SYSROOT_DIR}/usr/bin/base64 ${SYSROOT_DIR}/usr/bin/uudecode

.include <bsd.prog.mk>
