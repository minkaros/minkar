.include <src.opts.mk>

SUBDIR =
MK_WERROR = no
MAN =
CFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} -Wno-nullability-completeness -I${ROOT_SOURCE_DIR}/BSD/lib/libbsdcompat/include -include bsdcompat.h -I${ROOT_SOURCE_DIR}/BSD/lib/libutil
LDFLAGS += --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} -fuse-ld=${LD}
LDADD += -L${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/BSD/lib/libutil -lutil -L${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/BSD/lib/libbsdcompat -lbsdcompat
PROG=	reboot
MLINKS=	reboot.8 halt.8
MLINKS+= boot_${MACHINE}.8 boot.8
MLINKS+= boot_i386.8 boot.8
LINKS=	${BINDIR}/reboot ${BINDIR}/halt

all: to-sysroot

to-sysroot: ${PROG}
	mkdir -p ${SYSROOT_DIR}/sbin
	install -C -m 0555 ${PROG} ${SYSROOT_DIR}/sbin/
	ln -f ${SYSROOT_DIR}/sbin/reboot ${SYSROOT_DIR}/sbin/halt
	ln -f ${SYSROOT_DIR}/sbin/reboot ${SYSROOT_DIR}/sbin/poweroff
	# No fastboot, fasthalt or nextboot: the reference system has halt,
	# reboot and shutdown (maintainer, 4 Dec 2026).

.include <bsd.prog.mk>
