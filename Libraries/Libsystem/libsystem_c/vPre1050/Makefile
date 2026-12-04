.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = vPre1050
SRCS = gen/FreeBSD/daemon.c

CFLAGS += -U__DARWIN_VERS_1050 -D__DARWIN_VERS_1050=0 -DPRIVATE \
	-DBUILDING_VARIANT -DVARIANT_PRE1050 -I${.CURDIR:H}/fbsdcompat \
	-I${.CURDIR:H}/include -I${XNU_SOURCE_DIR}/bsd \
	-I${.CURDIR:H}/../private \
	-I${XNU_SOURCE_DIR}/libsyscall/mach \
	-I${XNU_SOURCE_DIR}/libsyscall/wrappers/spawn \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-include${.CURDIR:H}/fbsdcompat/_fbsd_compat_.h

.include <bsd.lib.mk>

