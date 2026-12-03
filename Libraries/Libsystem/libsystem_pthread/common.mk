# libpthread-539.100.4 (Darwin 25), built against Darwin 25's own headers:
# its include/, private/ and kern/ (no longer the Darwin 19 kext's), then
# Darwin 25's header root (darwin25.mk), before the SDK's, which are still
# Darwin 19's (stage 3, block 1, step 2).
MK_WERROR = no
SRCS = \
	pthread.c pthread_asm.s pthread_atfork.c pthread_cancelable.c \
	pthread_cond.c pthread_cwd.c pthread_dependency.c pthread_mutex.c \
	pthread_rwlock.c pthread_tsd.c qos.c resolver/resolver.c \
	variants/pthread_cancelable_cancel.c thread_self_restrict.c

SLF = /System/Library/Frameworks
SYSPRIVHDR = System.framework/Versions/B/PrivateHeaders
LIBSYSBIN = ${ROOT_BINARY_DIR}/Libraries/Libsystem
LIBSYS_SRC = ${ROOT_SOURCE_DIR}/Libraries/Libsystem
CFLAGS = --sysroot=${MINKAR_SDKROOT} -Os -momit-leaf-frame-pointer \
        -mmacos-version-min=${MACOS_VERSION_MIN} \
	-fno-stack-protector -fno-stack-check -fno-builtin \
	-Wno-implicit-function-declaration -Wno-nullability-completeness \
	-Wno-int-conversion -Wno-implicit-int -Wno-incompatible-sysroot \
	-Wno-expansion-to-defined -DPRIVATE -DDISPATCH_USE_DTRACE=0 \
	-D__LIBC__ -D__POSIX_LIB__ -D__DARWIN_UNIX03 -D__DARWIN_64_BIT_INO_T \
	-D__DARWIN_NON_CANCELABLE -D__DARWIN_VERS_1050 -D_FORTIFY_SOURCE=0 \
	-D__PTHREAD_BUILDING_PTHREAD__ -D__PTHREAD_EXPOSE_INTERNALS__ \
	-DOS_ATOMIC_CONFIG_MEMORY_ORDER_DEPENDENCY=1 \
	-I${LIBSYS_SRC}/libsystem_pthread -I${LIBSYS_SRC}/libsystem_pthread/include \
	-I${LIBSYS_SRC}/libsystem_pthread/private \
	-I${LIBSYS_SRC}/libsystem_pthread/resolver ${D25_CFLAGS} \
	-I${XNU_SOURCE_DIR}/libsyscall/wrappers/spawn \
	-I${LIBSYS_SRC}/private -I${LIBSYS_SRC}/libsystem_c/darwin \
	-I${ROOT_BINARY_DIR}/${CpuArch} -I${MINKAR_SDKROOT}${SLF}/${SYSPRIVHDR}

.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"
${SRCS:R:S/$/.o/}: ${SDK25}/.stamp-${.CURDIR:T}
