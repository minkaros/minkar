SUBDIR =
MK_WERROR = no
LIB = system_notify
SRCS = libnotify.c notify_client.c table.c

.PATH: ${.OBJDIR}
SRCS += notify_ipcUser.c notify_old_ipcUser.c
SLF = /System/Library/Frameworks

# notify_probes.h stands in for the header dtrace -h would generate from
# notify_probes.d: the probes are no-ops.

CFLAGS = -Os --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
	-DPRIVATE -D__APPLE__ -fblocks -DDISPATCH_USE_DTRACE=0 \
	-DTARGET_OS_BRIDGE=0 \
	-w -Wno-int-conversion -Wno-implicit-int \
	-I${.CURDIR}/../liblaunch \
	-I${.CURDIR}/../private \
	-I${.CURDIR}/../libsystem_c \
	-I${.CURDIR}/../libdispatch-1173/private  \
	-I${.OBJDIR} \
	-I${ROOT_BINARY_DIR}/${CpuArch} \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-I${MINKAR_SDKROOT}${SLF}/System.framework/Versions/B/PrivateHeaders

MIG_FLAGS = ${CFLAGS} -D__MigTypeCheck

LDFLAGS = -Wl,-syslibroot,${MINKAR_SDKROOT}/usr/lib -umbrella System \
	-L${MINKAR_SDKROOT}/usr/lib -L${MINKAR_SDKROOT}/usr/lib/system \
	-Wl,-current_version,348.120.4 -Wl,-compatibility_version,1 \
	-Wl,-install_name,/usr/lib/system/libsystem_notify.dylib \
	-mmacos-version-min=${MACOS_VERSION_MIN} -lxpc -lsystem_blocks \
	-lsystem_c -lsystem_kernel -lsystem_platform -lsystem_asl \
	-lsystem_malloc -lsystem_collections -ldispatch -llaunch -ldyld \
	${MINKAR_SDKROOT}/usr/local/lib/libCrashReporterClient.a

all: ${.OBJDIR}/lib${LIB}.dylib

notify_ipc.h notify_ipcUser.c notify_ipcServer.c: ${.CURDIR}/notify_ipc.defs
	${MIG} ${MIG_FLAGS} -novouchers -header notify_ipc.h \
		${.CURDIR}/notify_ipc.defs

# The client of an older notifyd's base (notify_old_ipc.h): the same
# routines under subsystem 78945000. Libnotify's notify_old_ipc.defs only
# defines NOTIFY_OLD_IPC_BASE and includes notify_ipc.defs; it has no
# notice of its own, so the define is given here instead.
notify_old_ipc.h notify_old_ipcUser.c: ${.CURDIR}/notify_ipc.defs
	${MIG} ${MIG_FLAGS} -DNOTIFY_OLD_IPC_BASE -novouchers -header notify_old_ipc.h \
		-user notify_old_ipcUser.c -server /dev/null -sheader /dev/null \
		${.CURDIR}/notify_ipc.defs

lib${LIB}.a: notify_ipcUser.c notify_old_ipcUser.c

${.OBJDIR}/lib${LIB}.dylib: lib${LIB}.a
	${CC} -fuse-ld=${LD} -shared -dylib -o ${.TARGET} \
		-Wl,-force_load,${.OBJDIR}/lib${LIB}.a ${LDFLAGS}
	mkdir -p ${MINKAR_SDKROOT}/usr/lib/system ${SYSROOT_DIR}/usr/lib/system
	rsync -cL ${.TARGET} ${MINKAR_SDKROOT}/usr/lib/system/
	rsync -cL ${.TARGET} ${SYSROOT_DIR}/usr/lib/system/

# The sources include the MIG headers: generate them first, also with -j
# (OBJS is only set by bsd.lib.mk).
${SRCS:T:R:S/$/.o/}: notify_ipc.h notify_old_ipc.h

.include <bsd.lib.mk>
