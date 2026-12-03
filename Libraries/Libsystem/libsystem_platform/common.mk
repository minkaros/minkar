# libplatform-375.120.2 (Darwin 25), built against Darwin 25's own headers:
# its include/, private/ and internal/, then the ones the kernel's build
# installs (KERNEL_SDKROOT), before the SDK's, which are still Darwin 19's
# (stage 3, block 1, step 2).
SRCS = \
        simple/asl.c \
        simple/getenv.c \
        simple/string_io.c \
        simple/log_simple.c \
        string/generic/memmove.c \
        string/generic/strcpy.c \
        string/generic/strlen.c \
        string/generic/memccpy.c \
        string/generic/ffsll.c \
        string/generic/strcmp.c \
        string/generic/memchr.c \
        string/generic/strchr.c \
        string/generic/bzero.c \
        string/generic/flsll.c \
        string/generic/memcmp.c \
        string/generic/memset_pattern.c \
        string/generic/strncpy.c \
        string/generic/strnlen.c \
        string/generic/strlcat.c \
        string/generic/strlcpy.c \
        string/generic/strstr.c \
        string/generic/strncmp.c \
        string/generic/memcmp_zero.c \
        force_libplatform_to_build.c \
        os/alloc_once.c \
        os/lock.c \
        os/semaphore.c \
        os/apt_private.c \
        os/script_config.c \
        os/security_config.c \
        timingsafe/x86_64/timingsafe.c \
        ucontext/x86_64/_ctx_start.s \
        ucontext/x86_64/_setcontext.s \
        ucontext/x86_64/getcontext.s \
        ucontext/generic/setcontext.c \
        ucontext/generic/makecontext.c \
        ucontext/generic/swapcontext.c \
        ucontext/generic/getmcontext.c \
        setjmp/x86_64/_setjmp.s \
        setjmp/x86_64/setjmp.s \
        setjmp/x86_64/_sigtramp.s \
        setjmp/generic/setjmperr.c \
        setjmp/generic/sigaction.c \
        setjmp/generic/sigtramp.c \
        init.c \
        cachecontrol/x86_64/cache.s \
        cachecontrol/generic/cache.c \
        atomics/common/MKGetTimeBaseInfo.c \
        atomics/x86_64/OSAtomic.s \
        atomics/x86_64/pfz.s \
        atomics/x86_64/OSAtomicFifo.c \
        atomics/init.c

# Optimised (it was built at -O0: every memmove word by word through the
# stack). No builtins: the compiler must not turn memmove's or memset's
# own loops into calls to themselves.
CFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} -O2 -fno-builtin \
        -w -Wno-implicit-function-declaration -Wno-int-conversion \
        -Wno-implicit-int -fno-stack-protector -fdollars-in-identifiers \
        -fno-common -fverbose-asm -momit-leaf-frame-pointer -DPRIVATE \
        -DDISPATCH_USE_DTRACE=0 -D_FORTIFY_SOURCE=0 -DOS_UNFAIR_LOCK_INLINE=0 \
        -DOSATOMIC_USE_INLINED=0 -DOSATOMIC_DEPRECATED=0 ${SEED_DEFS} \
        -DOSSPINLOCK_USE_INLINED=0 \
        -I${.CURDIR}/private -I${.CURDIR}/include -I${.CURDIR}/internal \
        -I${.CURDIR}/os/resolver ${D25_CFLAGS} \
        -I${XNU_SOURCE_DIR}/libsyscall/wrappers \
        -I${.CURDIR}/../private \
        -I${MINKAR_SDKROOT}/usr/local/include \
        -I${MINKAR_SDKROOT}/System/Library/Frameworks/System.framework/Versions/B/PrivateHeaders \
        ${CFLAGS.${.TARGET:T}}

# Darwin 25's header root (darwin25.mk), filled before its objects build.
.include "${ROOT_SOURCE_DIR}/Libraries/Libsystem/darwin25.mk"
${SRCS:R:S/$/.o/}: ${SDK25}/.stamp-${.CURDIR:T}
