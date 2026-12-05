.PATH: ${.CURDIR:H}
SUBDIR = 
MK_WERROR = no
LIB = c_dyld
SRCS = gen/FreeBSD/arc4random.c \
	libc_dyld/minkar_reallocf.c \
	gen/FreeBSD/closedir.c \
	gen/dirfd.c \
	gen/FreeBSD/getcwd.c \
	gen/FreeBSD/getpagesize.c \
	gen/nanosleep.c \
	gen/FreeBSD/opendir.c \
	gen/FreeBSD/readdir.c \
	gen/FreeBSD/scandir.c \
	gen/FreeBSD/sysctl.c \
	gen/FreeBSD/sysctlbyname.c \
	gen/FreeBSD/telldir.c \
	gen/FreeBSD/usleep.c \
	stdlib/FreeBSD/exit.c \
	stdlib/FreeBSD/heapsort.c \
	stdlib/FreeBSD/merge.c \
	stdlib/FreeBSD/qsort.c \
	stdlib/FreeBSD/realpath.c \
	string/bcopy.c \
	string/strcat.c \
	string/FreeBSD/strdup.c \
	string/FreeBSD/strrchr.c \
	sys/gettimeofday.c \
	sys/_libc_init.c \
	darwin/subsystem.c

	#stdlib/FreeBSD/atexit.c 

CFLAGS += -DPRIVATE -U__DARWIN_NON_CANCELABLE -D__DARWIN_NON_CANCELABLE=0 \
	-DVARIANT_STATIC -DVARIANT_CANCELABLE -DVARIANT_DARWINEXTSN \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${XNU_SOURCE_DIR}/libsyscall/mach \
	-I${.CURDIR:H}/fbsdcompat -I${.CURDIR:H}/gdtoa \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
	-I${.CURDIR:H}/../private \
	-I${.CURDIR:H}/../libsystem_info/membership.subproj \
	-I${.CURDIR:H}/../libsystem_info/lookup.subproj \
	-I${.CURDIR:H}/../libsystem_blocks \
	-I${XNU_SOURCE_DIR}/bsd \
	-I${XNU_SOURCE_DIR}/libkern \
	-include${.CURDIR:H}/fbsdcompat/_fbsd_compat_.h \
	${CFLAGS.${.TARGET:T}}

SLF = /System/Library/Frameworks
CFLAGS.arc4random.o = -include ${.CURDIR:H}/include/string.h -include${MINKAR_SDKROOT}/usr/include/os/availability.h \
	-I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders

CFLAGS.closedir.o = -DLIBC_ALIAS_CLOSEDIR \
		-include${.CURDIR:H}/gen/__dirent.h
CFLAGS.bcopy.o = -momit-leaf-frame-pointer
CFLAGS.opendir.o = -DLIBC_ALIAS___OPENDIR2 -DLIBC_ALIAS_OPENDIR \
		-include${.CURDIR:H}/gen/__dirent.h
CFLAGS.readdir.o = -include${.CURDIR:H}/gen/__dirent.h
CFLAGS.scandir.o = -include${.CURDIR:H}/gen/__dirent.h
CFLAGS.telldir.o = -DLIBC_ALIAS__SEEKDIR -DLIBC_ALIAS_TELLDIR \
		-include${.CURDIR:H}/gen/__dirent.h
CFLAGS.usleep.o = -DLIBC_ALIAS_USLEEP
CFLAGS.nanosleep.o = -DLIBC_ALIAS_NANOSLEEP
CFLAGS.realpath.o = -DLIBC_ALIAS_REALPATH
CFLAGS.gettimeofday.o = -I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders
CFLAGS._libc_init.o = -I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders
# dyld-1378 opens and stats files through the subsystem root (_subsystem_init,
# open_with_subsystem, stat_with_subsystem); dyld has no __strlcat_chk.
CFLAGS.subsystem.o = -I${.CURDIR:H}/darwin -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0

all: lib${LIB}.a copylib

copylib: lib${LIB}.a
	mkdir -p ${MINKAR_SDKROOT}/usr/local/lib/dyld
	rsync -cL ${.OBJDIR}/libc_dyld.a ${MINKAR_SDKROOT}/usr/local/lib/dyld/libc.a

.include <bsd.lib.mk>

