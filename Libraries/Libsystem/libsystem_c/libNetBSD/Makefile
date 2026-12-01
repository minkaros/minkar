.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = NetBSD
SRCS = gen/NetBSD/utmpx.c \
	stdlib/NetBSD/strfmon.c \
	string/NetBSD/memset_s.c \
	gen/NetBSD/rb.c

CFLAGS += -DHAVE_STDINT_H \
	-I${.CURDIR:H}/include -I${XNU_USERLAND}/bsd \
	-I${XNU_USERLAND_OBJ}/EXPORT_HDRS/bsd \
	-I${XNU_USERLAND}/libsyscall/mach \
	-I${XNU_USERLAND_OBJ}/EXPORT_HDRS/osfmk \
	-I${.CURDIR:H}/nbsdcompat -I${.CURDIR:H}/../private \
	-I${SDK_SOURCE_DIR}/usr/include \
	-I${XNU_USERLAND}/libkern \
	-include${.CURDIR:H}/nbsdcompat/_nbsd_compat_.h

.include <bsd.lib.mk>

