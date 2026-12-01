.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = vPre1050
SRCS = gen/FreeBSD/daemon.c

CFLAGS += -U__DARWIN_VERS_1050 -D__DARWIN_VERS_1050=0 -DPRIVATE \
	-DBUILDING_VARIANT -DVARIANT_PRE1050 -I${.CURDIR:H}/fbsdcompat \
	-I${.CURDIR:H}/include -I${XNU_USERLAND}/bsd \
	-I${.CURDIR:H}/../private \
	-I${XNU_USERLAND}/libsyscall/mach \
	-I${XNU_USERLAND}/libsyscall/wrappers/spawn \
	-I${XNU_USERLAND_OBJ}/EXPORT_HDRS/osfmk \
	-include${.CURDIR:H}/fbsdcompat/_fbsd_compat_.h

.include <bsd.lib.mk>

