.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = vDarwinExtsn
SRCS = gen/FreeBSD/popen.c \
	stdio/FreeBSD/fdopen.c \
	stdio/FreeBSD/fopen.c \
	stdlib/FreeBSD/realpath.c \
	sys/getgroups.c

CFLAGS += -DBUILDING_VARIANT -DVARIANT_DARWINEXTSN \
	-I${XNU_SOURCE_DIR}/bsd \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${.CURDIR:H}/fbsdcompat \
	-I${XNU_SOURCE_DIR}/libsyscall/mach \
	-I${XNU_SOURCE_DIR}/libsyscall/wrappers/spawn \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${.CURDIR:H}/regex/TRE -I${.CURDIR:H}/regex/FreeBSD \
	-I${.CURDIR:H}/locale/FreeBSD -I${.CURDIR:H}/stdtime/FreeBSD \
	-I${.CURDIR:H}/../private -I${SDK_SOURCE_DIR}/usr/include \
	-I${XNU_SOURCE_DIR}/libkern \
	-include${.CURDIR:H}/fbsdcompat/_fbsd_compat_.h \
	${CFLAGS.${.TARGET:T}}

CFLAGS.popen.o = -DLIBC_ALIAS_POPEN
CFLAGS.fdopen.o = -DLIBC_ALIAS_FDOPEN
CFLAGS.fopen.o = -DLIBC_ALIAS_FOPEN

.include <bsd.lib.mk>
