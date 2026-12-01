.include <bsd.suffixes.mk>

.iig.cpp .iig.h .iig.o:
	@echo '[WARNING] NOT processing IIG file ${.IMPSRC} -> ${.TARGET}'

_KEXT_FOLDER = ${.OBJDIR}/${KEXT}.kext
_KEXT_LIB = ${_KEXT_FOLDER}/Contents/MacOS/${KEXT}

.if defined(MINKAR_SDKROOT)
SDKROOT = ${MINKAR_SDKROOT}
.endif

.PATH: ${.OBJDIR}
SRCS += kmod_info.c
OBJS = ${SRCS:C/\..*$/.o/}

# Kexts are built optimized, as the kernel is (they were built without
# optimization: corecrypto's AES took 152 ms a swap segment), with no
# implicit SSE (kernel code must not touch the user's vector registers) and
# no builtins (printf must not become puts, which the kernel lacks). A kext
# may set KEXT_OPTIMIZE (-O0 to debug one).
KEXT_OPTIMIZE ?= -Os
CFLAGS += ${KEXT_OPTIMIZE} -fno-builtin -mno-implicit-float
# The kernel's own headers (KERNEL_SDKROOT: Darwin 25's xnu) before the
# SDK's, which are the userland's (Darwin 19's while the userland is).
.if defined(KERNEL_SDKROOT)
# Kexts read xnu's sources, not its installed headers, where unifdef has
# resolved the platform: they define it as the kernel's build does
# (MakeInc.def's DEPLOYMENT_TARGET_DEFINES and _FLAGS).
CFLAGS += -DXNU_PLATFORM_MacOSX -DXNU_TARGET_OS_OSX
CFLAGS += -I${KERNEL_SDKROOT}/usr/include \
	-I${KERNEL_SDKROOT}/usr/local/include/kernel
.endif
CFLAGS += -DKERNEL --sysroot=${SDKROOT} -I${SDKROOT}/usr/include \
	-I${SDKROOT}/usr/local/include -I${SDKROOT}/usr/local/include/kernel
CXXFLAGS += -fapple-kext ${CFLAGS}
LDFLAGS += -nostdlib -Wl,-bundle -Wl,-undefined,dynamic_lookup \
	-Wl,-kext -Wl,-segalign,0x1000

.if defined(RPATHS)
.for rpath in ${RPATHS}
LDFLAGS += -Wl,-rpath,${rpath}
.endfor
.endif

.if "${INSTALL_NAME_DIR}" != ""
LDFLAGS += -Wl,-install_name,${INSTALL_NAME_DIR}/${KEXT}
.elsif "${INSTALL_NAME}" != ""
LDFLAGS += -Wl,-install_name,${INSTALL_NAME}
.endif

.if defined(KERNEL_PRIVATE)
# xnu's KERNEL_PRIVATE headers use types its PRIVATE ones declare (as
# xnu's own build always defines both).
CFLAGS += -DKERNEL_PRIVATE -DPRIVATE
LDFLAGS += -L${SDKROOT}/usr/local/lib/kernel -lkmod
.endif

.if defined(MACOS_VERSION_MIN)
CFLAGS += -mmacos-version-min=${MACOS_VERSION_MIN}
LDFLAGS += -mmacos-version-min=${MACOS_VERSION_MIN}
.endif

.if defined(MAIN_FUNCTION)
MAIN_FUNCTION_DECL = extern kern_return_t ${MAIN_FUNCTION}(kmod_info_t *ki, void *data);
.else
MAIN_FUNCTION = 0
.endif

.if defined(ANTIMAIN_FUNCTION)
ANTIMAIN_FUNCTION_DECL = extern kern_return_t ${ANTIMAIN_FUNCTION}(kmod_info_t *ki, void *data);
.else
ANTIMAIN_FUNCTION = 0
.endif

all: ${_KEXT_LIB}

${_KEXT_FOLDER}:
	mkdir -p ${.TARGET}/Contents/MacOS

${_KEXT_FOLDER}/Contents/Info.plist: ${.CURDIR}/${INFO_PLIST}
	mkdir -p ${.TARGET:H}
	sed -e 's/@BUNDLE_IDENTIFIER@/${BUNDLE_IDENTIFIER}/' \
	    -e 's/@BUNDLE_VERSION@/${BUNDLE_VERSION}/' \
	    ${.CURDIR}/${INFO_PLIST} >${.TARGET}

${_KEXT_LIB}: ${_KEXT_FOLDER} ${_KEXT_FOLDER}/Contents/Info.plist ${OBJS} \
		${.OBJDIR}/kmod_info.c 
	${CXX} -o ${.TARGET} ${OBJS} ${LDFLAGS}

.if defined(KERNEL_PRIVATE)
${_KEXT_LIB}: ${SDKROOT}/usr/local/lib/kernel/libkmod.a
.endif

kmod_info.c: ${.OBJDIR}/kmod_info.c
${.OBJDIR}/kmod_info.c:
	(echo '#include <mach/kmod.h>'; \
	 echo 'extern kern_return_t _start(kmod_info_t *ki, void *data);'; \
	 echo 'extern kern_return_t _stop(kmod_info_t *ki, void *data);'; \
	 echo '${MAIN_FUNCTION_DECL}'; \
	 echo '${ANTIMAIN_FUNCTION_DECL}'; \
	 echo '__attribute__((visibility("default"))) KMOD_EXPLICIT_DECL(${BUNDLE_IDENTIFIER}, "${BUNDLE_VERSION}", _start, _stop)'; \
	 echo '__private_extern__ kmod_start_func_t *_realmain = ${MAIN_FUNCTION};'; \
	 echo '__private_extern__ kmod_stop_func_t *_antimain = ${ANTIMAIN_FUNCTION};'; \
	 echo '__private_extern__ int _kext_apple_cc = __APPLE_CC__;') >${.TARGET}

.include <bsd.lib.mk>
