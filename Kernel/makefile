# ------------------------------------------------------------------------
#  MINKAR BUILD SYSTEM - Kernel and Extensions
# ------------------------------------------------------------------------

AVAILABILITY_PL = ${MINKAR_SDKROOT}/usr/local/libexec/availability.pl
AVAILABILITY_PL_PATH = ${MINKAR_SDKROOT}/usr/local/libexec/availability.pl
SEED_DEFINES = -DRC_ENABLE_XNU_PRODUCT_INFO_FILTER
PATH := ${TOOLCHAIN}/usr/bin:${PATH}

.if "${KERNEL_CONFIGS}" == "DEBUG"
DEBUG = .debug
.else
DEBUG =
.endif

.if "${.MAKE.OS}" ==  "Linux"
HOST_CODESIGN = /bin/true
HOST_LD ?= /usr/bin/ld
.endif
# DriverKit's interfaces are translated by the toolchain's iig (Minkar's own).
IIG = ${TOOLCHAIN}/usr/bin/iig

# What xnu's makefiles would ask the host with sysctl, which Linux lacks:
# its memory and processors (MakeInc.top: how many kernels build at once).
XNU_MEMORY != awk '/^MemTotal/ { printf "%d", $$2 * 1024 }' /proc/meminfo 2>/dev/null || echo 17179869184
XNU_NCPU != nproc 2>/dev/null || echo 4
XNU_HOST = OPSYS=${.MAKE.OS} MEMORY_SIZE=${XNU_MEMORY} \
	SYSCTL_HW_PHYSICALCPU=${XNU_NCPU} SYSCTL_HW_LOGICALCPU=${XNU_NCPU} \
	KERNEL_BUILDS_IN_PARALLEL=1 HOST_GM4=m4 PYTHON=python3 \
	PLUTIL=/bin/true RC_DARWIN_KERNEL_VERSION=25.5.0
TARGETS = xnu_all

# xnu's gmake must not see bmake's flags: they are cleared for it alone.
# It runs its commands with bash, as on macOS: its makefiles use bash
# (MakeInc.def computes the kernel's link addresses with $[ ]), and /bin/sh
# is dash on Debian and Ubuntu. With dash the addresses came out as 0 and
# the kernel did not link on the CI.
XNU_SHELL ?= /bin/bash
# (Clearing them for the whole file also took the jobs from the sub-makes,
# so all of Libraries, ICU included, was built one job at a time.)

PLATFORM_DIR=${ROOT_BINARY_DIR}/Developer/Platforms/Minkar.platform

# The SUBDIRs (added to this list by bsd.subdir.mk) after xnu, as before.
all: ${TARGETS} .WAIT
# xnu-12377 installs its headers twice: the userland's into Minkar.sdk
# (XNU_USERLAND, the same xnu since stage 3, block 1, step 1) and the
# kernel's into KERNEL_SDKROOT, which the kernel and the kexts build against.
installhdrs: .PHONY installhdrs_userland installhdrs_kernel

installhdrs_userland: .PHONY
	mkdir -p ${XNU_USERLAND_OBJ}
	touch ${XNU_USERLAND_OBJ}/.mach_kernel.timestamp
	touch ${XNU_USERLAND_OBJ}/.symbolset.timestamp
	MAKEFLAGS= PATH="${PATH}" ${GMAKE} -C ${XNU_USERLAND} SHELL=${XNU_SHELL} LOGCOLORS=y PLATFORM=MacOSX BUILD_LTO=0 \
		BUILD_PROFILE=0 BUILD_WERROR=0 DO_CTFMERGE=0 \
		SDKVERSION=${MACOS_VERSION_MIN} SRCROOT=${XNU_USERLAND} \
		OBJROOT=${XNU_USERLAND_OBJ} DSTROOT=${MINKAR_SDKROOT} \
		MIGCOM=${MIGCOM} MIG=${MIG} IIG=${IIG} MIGCC=${CC} \
		CC=${CC} CXX=${CXX} HOST_OS_VERSION=${MACOS_VERSION_MIN} \
		UNIFDEF=${UNIFDEF} CTFCONVERT=${CTFCONVERT} \
		CTFMERGE=${CTFMERGE} CTFINSERT=${CTFINSERT} \
		HOST_SDKROOT=${MINKAR_SDKROOT} VERBOSE=yes \
		AVAILABILITY_PL=${AVAILABILITY_PL} SDKROOT=macosx \
		AVAILABILITY_PL_PATH=${AVAILABILITY_PL_PATH} XCRUN=${XCRUN} \
		KERNEL_CONFIGS=${KERNEL_CONFIGS} ARCH_CONFIGS=${ARCH_CONFIGS} \
		DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer HOST_FLEX=flex \
		SYMROOT=${ROOT_BINARY_DIR} HOST_CC=${HOST_CC} HOST_BISON=bison \
		HOST_CXX=${HOST_CXX} HOST_LD=${HOST_LD} \
		HOST_CODESIGN_ALLOCATE=/bin/true ${XNU_HOST} installhdrs
	# Darwin 25's xnu leaves the MIG interfaces' user headers to libsyscall.
	${MAKE} -C ${ROOT_SOURCE_DIR}/Libraries/Libsystem/libsystem_kernel mig-headers

# The kernel's headers that are not xnu's (Kernel/include: Darwin 25's
# firehose SPI) are looked up before the SDK's, which are the userland's.
XNU_INCFLAGS_SDK = -I${KERNEL_SDKROOT}/usr/local/include/kernel \
	-I${MINKAR_SDKROOT}/usr/local/include/kernel \
	-I${MINKAR_SDKROOT}/usr/local/include/iBoot \
	-I${KERNEL_SDKROOT}/System/Library/Frameworks/Kernel.framework/Versions/A/PrivateHeaders/AppleFeatures \
	-I${MINKAR_SDKROOT}/System/Library/Frameworks/Kernel.framework/Versions/A/PrivateHeaders/AppleFeatures

# The kernel's libraries (MakeInc.def's LD_KERNEL_LIBS) and LLVM's profile
# runtime, which OSKext's PGO support calls (__llvm_profile_*); Darwin 19's
# build added it in MakeInc.kernel.
XNU_LD_KERNEL_LIBS = -lcc_kext \
	-L${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Libraries/llvm_target/compiler-rt/lib/minkar \
	-lclang_rt.profile_osx

# The kernel carries its CTF (dtrace's view of its types) in version 4, with
# 32-bit type ids: it has more types than version 3's 16 bits hold. The
# toolchain's ctf tools (dtrace-413's) write it, and dtrace's libctf
# (BSD/usr.sbin/dtrace) reads it.
XNU_CTFMERGE = 1

installhdrs_kernel: .PHONY
	mkdir -p ${ROOT_BINARY_DIR}${.CURDIR}/xnu ${KERNEL_SDKROOT}/usr/local/include/kernel
	rsync -rlc ${.CURDIR}/include/ ${KERNEL_SDKROOT}/usr/local/include/kernel/
	touch ${ROOT_BINARY_DIR}${.CURDIR}/xnu/.mach_kernel.timestamp
	touch ${ROOT_BINARY_DIR}${.CURDIR}/xnu/.symbolset.timestamp
	MAKEFLAGS= PATH="${PATH}" ${GMAKE} -C ${.CURDIR}/xnu SHELL=${XNU_SHELL} LOGCOLORS=y PLATFORM=MacOSX BUILD_LTO=0 \
		BUILD_PROFILE=0 BUILD_WERROR=0 DO_CTFMERGE=0 \
		SDKVERSION=${MACOS_VERSION_MIN} SRCROOT=${.CURDIR}/xnu \
		OBJROOT=${.OBJDIR}/xnu DSTROOT=${KERNEL_SDKROOT} \
		MIGCOM=${MIGCOM} MIG=${MIG} IIG=${IIG} MIGCC=${CC} \
		CC=${CC} CXX=${CXX} HOST_OS_VERSION=${MACOS_VERSION_MIN} \
		UNIFDEF=${UNIFDEF} CTFCONVERT=${CTFCONVERT} \
		CTFMERGE=${CTFMERGE} CTFINSERT=${CTFINSERT} \
		HOST_SDKROOT=${MINKAR_SDKROOT} VERBOSE=yes \
		AVAILABILITY_PL=${AVAILABILITY_PL} SDKROOT=macosx \
		AVAILABILITY_PL_PATH=${AVAILABILITY_PL_PATH} XCRUN=${XCRUN} \
		KERNEL_CONFIGS=${KERNEL_CONFIGS} ARCH_CONFIGS=${ARCH_CONFIGS} \
		DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer HOST_FLEX=flex \
		SYMROOT=${ROOT_BINARY_DIR} HOST_CC=${HOST_CC} HOST_BISON=bison \
		HOST_CXX=${HOST_CXX} HOST_LD=${HOST_LD} \
		HOST_CODESIGN_ALLOCATE=/bin/true ${XNU_HOST} installhdrs

libfirehose_kernel: .PHONY
	${MAKE} -C ${ROOT_SOURCE_DIR}/Libraries/libfirehose_kernel all

# CoreFoundation's headers into the SDK before Libraries: libdispatch's
# Objective-C parts include Foundation's headers (from the source tree),
# which include <CoreFoundation/...>, and in a build from scratch the
# Frameworks stage that installs CoreFoundation comes later.
SDK_CF = ${MINKAR_SDKROOT}/System/Library/Frameworks/CoreFoundation.framework
cf_headers: .PHONY
	${MAKE} -C ${ROOT_SOURCE_DIR}/Frameworks/CoreFoundation _copy_headers _copy_private_headers
	mkdir -p ${SDK_CF}
	# Copied by content: a header written again unchanged, newer, made the
	# libraries that include it (WebKit's precompiled headers) build again.
	rsync -rlc "$$(${MAKE} -C ${ROOT_SOURCE_DIR}/Frameworks/CoreFoundation -V .OBJDIR)/CoreFoundation.framework/Versions" \
	    ${SDK_CF}/
	# The bundle's links, which CoreFoundation's own rule makes only with
	# the bundle itself.
	v=$$(${MAKE} -C ${ROOT_SOURCE_DIR}/Frameworks/CoreFoundation -V FMWK_VERSION); \
	cd ${SDK_CF} && ln -sfn $$v Versions/Current && \
	ln -sfn Versions/Current/Headers Headers && \
	ln -sfn Versions/Current/PrivateHeaders PrivateHeaders

compiler_rt: .PHONY cf_headers
	${MAKE} -C ${ROOT_SOURCE_DIR}/Libraries all

# In this order, also with -j: Libraries needs the kernel headers, and
# libfirehose_kernel archives Libraries' libplatform, libkernel and libc++.
# The kernel carries its CTF (__CTF), the types dtrace reads: the
# toolchain's ctfconvert, ctfmerge and ctf_insert make it from the dSYM.
KERNEL_CTF =	${.OBJDIR}/xnu/${KERNEL_CONFIGS}_${ARCH_CONFIGS}/kernel${DEBUG}.ctf
xnu_all: installhdrs .WAIT compiler_rt .WAIT libfirehose_kernel
	MAKEFLAGS= PATH="${PATH}" ${GMAKE} -C ${.CURDIR}/xnu SHELL=${XNU_SHELL} LOGCOLORS=y \
		PLATFORM=MacOSX BUILD_LTO=0 BUILD_WERROR=0 DO_CTFMERGE=${XNU_CTFMERGE} \
		SDKVERSION=${MACOS_VERSION_MIN} SRCROOT=${.CURDIR}/xnu \
		OBJROOT=${.OBJDIR}/xnu DSTROOT=${KERNEL_SDKROOT} \
		SYMROOT=${.OBJDIR}/xnu/sym BUILD_STATIC_LINK=1 \
		MIGCOM=${MIGCOM} MIG=${MIG} IIG=${IIG} CC=${CC} CXX=${CXX} \
		UNIFDEF=${UNIFDEF} CTFCONVERT=${CTFCONVERT} LD="${CC} --ld-path=${LD}" \
		CTFMERGE=${CTFMERGE} CTFINSERT=${CTFINSERT} AR=${AR} \
		NM=${NM} NMEDIT=${NMEDIT} DSYMUTIL=${DSYMUTIL} LIPO=${LIPO} \
	    STRIP=${STRIPBIN} AS=${AS} AVAILABILITY_PL=${AVAILABILITY_PL} \
		MACHINE=${MACHINE} XCRUN=${XCRUN} SDKROOT=macosx \
		HOST_OS_VERSION=${MACOS_VERSION_MIN} VERBOSE=yes \
		AVAILABILITY_PL_PATH=${AVAILABILITY_PL_PATH} \
		DEVELOPER_DIR=${ROOT_BINARY_DIR}/Developer \
		LIBTOOL=${TOOLCHAIN}/usr/bin/libtool VERBOSE=yes \
		KERNEL_CONFIGS=${KERNEL_CONFIGS} ARCH_CONFIGS=${ARCH_CONFIGS} \
		HOST_CC=${HOST_CC} HOST_CXX=${HOST_CXX} HOST_LD=${HOST_LD} ${XNU_HOST} \
		INCFLAGS_SDK="${XNU_INCFLAGS_SDK}" LD_KERNEL_LIBS="${XNU_LD_KERNEL_LIBS}" all install
.for target_dir in ${MINKAR_SDKROOT}/System/Library/Kernels \
  ${SYSROOT_DIR}/System/Library/Kernels
	mkdir -p ${target_dir} ${target_dir:H}/Extensions
	rsync -rlc ${.OBJDIR}/xnu/sym/kernel${DEBUG}.dSYM ${target_dir}/
	rsync -cL ${.OBJDIR}/xnu/sym/kernel${DEBUG} ${target_dir}/
	# The installed kernel (with all its symbols) gets its CTF from the
	# types xnu converted, merged again against its own symbol table (the
	# CTF maps symbols to types by their index); sym/kernel, which the
	# kernel cache takes, stays as linked.
	if [ ${XNU_CTFMERGE} = 1 ] && [ -s ${KERNEL_CTF} ]; then rm -f ${target_dir}/kernel${DEBUG}.ctfdata && \
	    ${CTFMERGE} -l xnu -o ${target_dir}/kernel${DEBUG} \
	    -Z ${target_dir}/kernel${DEBUG}.ctfdata ${KERNEL_CTF} && \
	    ${CTFINSERT} ${target_dir}/kernel${DEBUG} -arch x86_64 \
	    ${target_dir}/kernel${DEBUG}.ctfdata -o ${target_dir}/kernel${DEBUG} && \
	    rm -f ${target_dir}/kernel${DEBUG}.ctfdata; fi
	rsync -rlc ${.OBJDIR}/xnu/sym/System.kext ${target_dir:H}/Extensions/
.endfor

# NOTE! This kxld build is for the host toolchain. The target kxld is built
# later in IOKitUser
SUBDIR = xnu/libkern/kmod xnu/libkern/kxld
# IOKitUser (IOKit.framework) links CoreFoundation: Frameworks builds it.
# Extensions is built from the top level, after Frameworks.

.include <bsd.subdir.mk>
