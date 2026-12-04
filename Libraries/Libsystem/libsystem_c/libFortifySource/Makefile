.PATH: ${.CURDIR:H}
SUBDIR =
MK_WERROR = no
LIB = FortifySource
SRCS = secure/strlcat_chk.c \
	stdio/stdio_init.c \
	secure/chk_fail.c \
	secure/memset_chk.c \
	secure/strlcpy_chk.c \
	secure/strncat_chk.c \
	secure/strncpy_chk.c \
	secure/memmove_chk.c \
	secure/strcpy_chk.c \
	secure/memccpy_chk.c \
	secure/snprintf_chk.c \
	secure/strcat_chk.c \
	secure/vsprintf_chk.c \
	secure/stpcpy_chk.c \
	secure/sprintf_chk.c \
	secure/memcpy_chk.c \
	secure/stpncpy_chk.c \
	secure/vsnprintf_chk.c

CFLAGS += -DHAVE_STDINT_H -DHAVE_CONFIG_H -fno-builtin \
	-I${XNU_SOURCE_DIR}/bsd -I${.CURDIR:H}/../private

# A dyld version constant dyld-750's header lacks (until dyld moves).
CFLAGS.stdio_init.o = -include ${ROOT_SOURCE_DIR}/Libraries/Libsystem/minkar_dyld_versions.h

.include <bsd.lib.mk>
