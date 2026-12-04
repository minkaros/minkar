.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = NetBSD
SRCS = gen/NetBSD/utmpx.c \
	stdlib/NetBSD/strfmon.c \
	string/NetBSD/memset_s.c \
	gen/NetBSD/rb.c

CFLAGS += -DHAVE_STDINT_H \
	-I${.CURDIR:H}/include -I${XNU_SOURCE_DIR}/bsd \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${XNU_SOURCE_DIR}/libsyscall/mach \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${.CURDIR:H}/nbsdcompat -I${.CURDIR:H}/../private \
	-I${SDK_SOURCE_DIR}/usr/include \
	-I${XNU_SOURCE_DIR}/libkern \
	-include${.CURDIR:H}/nbsdcompat/_nbsd_compat_.h

.include <bsd.lib.mk>

