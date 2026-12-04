.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = TRE
SRCS = regex/TRE/lib/regcomp.c \
	regex/TRE/lib/regexec.c \
	regex/TRE/lib/tre-ast.c \
	regex/TRE/lib/tre-compile.c \
	regex/TRE/lib/tre-match-backtrack.c \
	regex/TRE/lib/tre-match-parallel.c \
	regex/TRE/lib/tre-mem.c \
	regex/TRE/lib/tre-parse.c \
	regex/TRE/lib/tre-stack.c

CFLAGS += -DHAVE_STDINT_H -DHAVE_CONFIG_H \
	-I${XNU_SOURCE_DIR}/bsd \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${XNU_SOURCE_DIR}/libsyscall/mach \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${.CURDIR:H}/regex/TRE -I${.CURDIR:H}/regex/FreeBSD \
	-I${.CURDIR:H}/locale/FreeBSD -I${.CURDIR:H}/stdtime/FreeBSD \
	-I${.CURDIR:H}/../private -I${SDK_SOURCE_DIR}/usr/include \
	-I${XNU_SOURCE_DIR}/libkern

.include <bsd.lib.mk>
