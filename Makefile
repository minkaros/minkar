# ------------------------------------------------------------------------
#  MINKAR BUILD SYSTEM - TOP LEVEL
# ------------------------------------------------------------------------
# From ravynOS.
# Modifications Copyright (c) 2026 The Minkar contributors

# The Minkar release (what users see) and the API version it is compatible
# with (ProductVersion: what @available, operatingSystemVersion and
# LSMinimumSystemVersion compare against; API 19 is 10.15). The release
# follows the kernel's Darwin number: the first two digits are the kernel's
# (Darwin 25.5.0 on devel), the third is Minkar's. "Pre Alpha" says it is
# still being made.
PROD_VERSION = 25.5.3
PROD_COMPAT_VERSION = 26.0
PROD_FAMILY = Pre Alpha

# Set ONE arch and ONE config
ARCH_CONFIGS = X86_64
KERNEL_CONFIGS = RELEASE

ROOT_SOURCE_DIR = ${.CURDIR}

# CpuArch is the Darwin name of the architecture, as in a triple (x86_64,
# arm64); BuildArch, LLVM's (X86, AArch64). BSD/share/mk's sys.mk keeps
# FreeBSD's names in MACHINE_CPUARCH (amd64, aarch64).
.if ${MACHINE} == "x86_64" || ${MACHINE} == "amd64"
    BuildArch = X86
    CpuArch = x86_64
.else
    BuildArch = AArch64
    CpuArch = arm64
.endif
MACHINE_CPUARCH = ${CpuArch}
MK_UNIFIED_OBJDIR = no
MK_AUTO_OBJ = yes

.SYSPATH: ${ROOT_SOURCE_DIR}/BSD/share/mk
.include "./BSD/share/mk/sys.mk"
.include "./BSD/share/mk/src.tools.mk"
.include "./BSD/share/mk/bsd.linker.mk"
.include "./BSD/share/mk/bsd.compiler.mk"

_ROOT_BINARY_DIR = ${ROOT_SOURCE_DIR}/../build
ROOT_BINARY_DIR = ${_ROOT_BINARY_DIR:tA}
SRCTOP = ${ROOT_SOURCE_DIR}
OBJTOP = ${ROOT_BINARY_DIR}
SRCROOT = ${ROOT_SOURCE_DIR}
OBJROOT = ${ROOT_BINARY_DIR}
MAKEOBJDIRPREFIX = ${ROOT_BINARY_DIR}

# ------------------------------------------------------------------------
#  Top level targets
# ------------------------------------------------------------------------

world: version BSD/hier Developer Kernel Libraries/libfirehose_kernel Libraries Frameworks \
	Kernel/Extensions CoreServices BSD SystemLibrary

# ------------------------------------------------------------------------

# Don't warn about Minkar.sdk vs MacOSX.sdk naming
CFLAGS = -Wno-incompatible-sysroot

# If we are building from a different OS, we want to use the host's tools
# to build our toolchain.
.if "${.MAKE.OS}" == "Darwin"
HOST_CC = ${CC}
HOST_CXX = ${CXX}
HOST_AR = ${AR}
.else
# The host compiler must be clang: the toolchain's sources (cctools, the
# reference platform's headers in Default.xctoolchain/include) reject gcc. On Linux,
# /usr/bin/cc is often gcc. Absolute paths: the kernel build puts the
# Minkar toolchain (whose clang targets Darwin) first in PATH.
HOST_CC ?= /usr/bin/clang
HOST_CXX ?= /usr/bin/clang++
HOST_AR ?= /usr/bin/ar
.endif

# If we have a toolchain bundle, default to not building it again
# TOOLCHAIN is initially set to /Library/Developer/... by sys.mk
.if exists(${TOOLCHAIN})
MK_TOOLCHAIN ?= no
.else
MK_TOOLCHAIN ?= yes
.endif

.if ${MK_TOOLCHAIN} == "yes"
TOOLCHAIN = ${ROOT_BINARY_DIR}/Developer/Platforms/Minkar.platform/Developer/Toolchains/Default.xctoolchain
.endif
TOOLS = ${TOOLCHAIN}/usr/bin
DEVEL = ${ROOT_SOURCE_DIR}/Developer

# The toolchain (Docs/Structure.md, R1) is a release of
# minkaros/minkar-toolchain, its two archives pinned in
# tools/toolchain/MANIFEST.bin and MANIFEST.src: Developer/toolchain
# fetches it (tools/toolchain/fetch.sh). Its sources (TOOLCHAIN_SRC) also
# build the system's own runtimes (compiler-rt, libc++, libunwind, Swift's
# standard library, the image's LLVM tools) and a few host tools
# (cctools' libmacho and libstuff, lzvndecode, the headers in include/).
# LLVM_HOST_DIR is the toolchain's LLVM built for the host, whose cmake
# packages Swift's standard library is built against. With
# TOOLCHAIN_SOURCE set to a checkout of minkar-toolchain, the toolchain is
# built from it instead.
TOOLCHAIN_MANIFEST = ${ROOT_SOURCE_DIR}/tools/toolchain/MANIFEST.bin
TOOLCHAIN_VERSION != awk '$$1 == "version" { print $$2 }' ${TOOLCHAIN_MANIFEST}
.if !empty(TOOLCHAIN_SOURCE)
TOOLCHAIN_SRC = ${TOOLCHAIN_SOURCE}
LLVM_HOST_DIR = ${ROOT_BINARY_DIR}${TOOLCHAIN_SRC}/llvm_host
.else
TOOLCHAIN_SRC = ${ROOT_BINARY_DIR}/src-cache/minkar-toolchain-${TOOLCHAIN_VERSION}-src
LLVM_HOST_DIR = ${ROOT_BINARY_DIR}/toolchain/llvm_host
.endif

# The Darwin version of the kernel and the userland (stage 3 of
# Docs/ADR/0003-Kernel-Upgrade.md moved the userland to Darwin 25). It and
# TARGET_TRIPLE are only exported; the kernel reports its own version
# (Kernel/makefile).
DARWIN_VERSION = 25.5.0

# LLVM's version: from its sources, or before they are fetched, from the
# release's manifest.
.if exists(${TOOLCHAIN_SRC}/llvm/cmake/Modules/LLVMVersion.cmake)
LLVM_VERSION_MAJOR != grep 'set.LLVM_VERSION_MAJOR' ${TOOLCHAIN_SRC}/llvm/cmake/Modules/LLVMVersion.cmake | sed -E 's/^.* ([0-9]+).*$$/\1/'
LLVM_VERSION_MINOR != grep 'set.LLVM_VERSION_MINOR' ${TOOLCHAIN_SRC}/llvm/cmake/Modules/LLVMVersion.cmake | sed -E 's/^.* ([0-9]+).*$$/\1/'
LLVM_VERSION_PATCH != grep 'set.LLVM_VERSION_PATCH' ${TOOLCHAIN_SRC}/llvm/cmake/Modules/LLVMVersion.cmake | sed -E 's/^.* ([0-9]+).*$$/\1/'
.else
LLVM_VERSION_MAJOR != awk '$$1 == "llvm" { split($$2, v, "."); print v[1] }' ${TOOLCHAIN_MANIFEST}
LLVM_VERSION_MINOR != awk '$$1 == "llvm" { split($$2, v, "."); print v[2] }' ${TOOLCHAIN_MANIFEST}
LLVM_VERSION_PATCH != awk '$$1 == "llvm" { split($$2, v, "."); print v[3] }' ${TOOLCHAIN_MANIFEST}
.endif

LLVM_VERSION = ${LLVM_VERSION_MAJOR}.${LLVM_VERSION_MINOR}.${LLVM_VERSION_PATCH}
LLVM_MAJOR = ${LLVM_VERSION_MAJOR}
LLVM_MINOR = ${LLVM_VERSION_MINOR}
LLVM_PATCH = ${LLVM_VERSION_PATCH}

PROD_MAJOR = ${PROD_VERSION:C/\..*//}
PROD_MINOR = ${PROD_VERSION:C/^[0-9]*\.//:C/\..*//}
PROD_PATCH = ${PROD_VERSION:C/^[0-9]*\.[0-9]*\.?//}

DARWIN_MAJOR = ${DARWIN_VERSION:C/\..*//}
DARWIN_MINOR = ${DARWIN_VERSION:C/^[0-9]*\.//:C/\..*//}
DARWIN_PATCH = ${DARWIN_VERSION:C/^[0-9]*\.[0-9]*\.?//}

MACOSX_DEPLOYMENT_TARGET = 26.0

# Nested build systems (ninja, GNU make) under bmake -j each take one of
# bmake's job slots but run many jobs of their own: several at once took
# the load to 50-70 on 24 CPUs, with swapping. They get bmake's job count
# (-j) and start no new job while the load average is above the number of
# CPUs (NESTED_LOAD, -l, which both ninja and GNU make take).
MINKAR_NCPU != getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1
NESTED_LOAD = -l${MINKAR_NCPU}

# ccache (optional, off by default; Docs/BUILDING.md): MINKAR_CCACHE=yes
# compiles C, C++ and Objective-C through ccache, with the cache in
# MINKAR_CCACHE_DIR (default: build/../ccache, outside the source and the
# build trees, so it outlives a build from scratch), up to
# MINKAR_CCACHE_SIZE. The compilers become two scripts (MINKAR_CC and
# MINKAR_CXX, in build/ccache-bin) that run the toolchain's clang through
# ccache: one word each, as CC and CXX, which the Makefiles hand to
# configure scripts and CMake as they are (FreeBSD's WITH_CCACHE_BUILD of
# bsd.compiler.mk puts "ccache clang" in CC, two words those break on).
# The external libraries take them in their CMake, Meson and autotools
# files. ccache's direct mode hashes every header a file includes, the
# SDK's among them, and the command line with its --sysroot; sloppiness
# is left empty (strict) whatever ccache's own configuration says, so a
# header changed in the SDK is never served from the cache. A build can
# ask for more in MINKAR_CCACHE_SLOPPINESS: WebKit, whose files use
# precompiled headers, which ccache caches only with pch_defines and
# time_macros (BSD/lib/wpewebkit/Makefile). No CCACHE_BASEDIR: objects
# are shared between builds of the same checkout, not across checkouts,
# whose paths (__FILE__) they would carry. ccache identifies the compiler
# by its contents, not by its date (its default): a build from scratch
# unpacks the toolchain again, and with the date nothing would be found.
.if ${MINKAR_CCACHE:Uno} == "yes"
MINKAR_CCACHE_DIR ?=	${ROOT_BINARY_DIR:H}/ccache
MINKAR_CCACHE_SIZE ?=	30G
CCACHE_PROG !=		command -v ccache || echo ccache-not-found
.if !exists(${CCACHE_PROG})
.error MINKAR_CCACHE=yes: no ccache on the build host (apt install ccache)
.endif
# The rest of the toolchain's tools are linked beside the two scripts, here
# and again once the toolchain is fetched (ccache-links.sh says why).
_CCACHE_BIN =		${ROOT_BINARY_DIR}/ccache-bin
_CCACHE_SETUP !=	mkdir -p ${_CCACHE_BIN} ${MINKAR_CCACHE_DIR} && \
	for c in clang clang++; do \
		printf '\#!/bin/sh\nexport CCACHE_DIR=%s CCACHE_MAXSIZE=%s CCACHE_COMPILERCHECK=content CCACHE_SLOPPINESS="$${MINKAR_CCACHE_SLOPPINESS-}"\nexec %s %s/%s "$$@"\n' \
		    ${MINKAR_CCACHE_DIR} ${MINKAR_CCACHE_SIZE} ${CCACHE_PROG} ${TOOLS} $$c \
		    > ${_CCACHE_BIN}/$$c.new && chmod 0755 ${_CCACHE_BIN}/$$c.new && \
		{ cmp -s ${_CCACHE_BIN}/$$c.new ${_CCACHE_BIN}/$$c || \
		    mv -f ${_CCACHE_BIN}/$$c.new ${_CCACHE_BIN}/$$c; } && \
		rm -f ${_CCACHE_BIN}/$$c.new; \
	done; \
	sh ${.CURDIR}/tools/toolchain/ccache-links.sh ${TOOLS} ${_CCACHE_BIN}; echo
MINKAR_CC =		${_CCACHE_BIN}/clang
MINKAR_CXX =		${_CCACHE_BIN}/clang++
CCACHE_DIR =		${MINKAR_CCACHE_DIR}
.export MINKAR_CC MINKAR_CXX CCACHE_DIR
.endif
# Some builds look for ccache themselves and use it once it is installed,
# with ccache's own cache in root's home: WebKit's CMake (WebKitCCache.cmake)
# and Meson for the build host's compilers (glib/host, pcre2/host). WebKit's
# never (with MINKAR_CCACHE=yes the scripts above already wrap its
# compilers), and ccache nowhere unless MINKAR_CCACHE=yes asks for it.
WK_USE_CCACHE =		NO
.if ${MINKAR_CCACHE:Uno} != "yes"
CCACHE_DISABLE =	1
.export CCACHE_DISABLE
.endif
.export WK_USE_CCACHE

# Reproducible builds: __DATE__, __TIME__ and the tools that honour
# SOURCE_DATE_EPOCH use the last commit's date, not the build's
# (the toolchain's tools/MANIFEST). root's git needs safe.directory here.
SOURCE_DATE_EPOCH != git -c safe.directory='*' -C ${ROOT_SOURCE_DIR} log -1 --format=%ct 2>/dev/null || true
.if empty(SOURCE_DATE_EPOCH)
SOURCE_DATE_EPOCH = 0
.endif
MACOS_VERSION_MIN = 26.0

RUNTIME_SPEC_PATH = ${ROOT_SOURCE_DIR}/Developer/xcbuild/Specifications

XNU_SOURCE_DIR = ${ROOT_SOURCE_DIR}/Kernel/xnu
# The userland's xnu: the kernel's own (Darwin 25) since stage 3, block 1,
# step 5. Its userland headers go into Minkar.sdk (installhdrs_userland,
# build products in XNU_USERLAND_OBJ); the kernel's build installs them
# into KERNEL_SDKROOT too, for the kernel and the kexts.
XNU_USERLAND = ${XNU_SOURCE_DIR}
XNU_USERLAND_OBJ = ${ROOT_BINARY_DIR}/Kernel/xnu-userland
KERNEL_SDKROOT = ${ROOT_BINARY_DIR}/Kernel/sdk
KEXT_SOURCE_DIR = ${ROOT_SOURCE_DIR}/Kernel/Extensions
SDK_SOURCE_DIR = ${ROOT_SOURCE_DIR}/Developer/Minkar.sdk
PLATFORM_SOURCE_DIR = ${ROOT_SOURCE_DIR}/Developer/Minkar.platform
MINKAR_SDKROOT = ${ROOT_BINARY_DIR}/Developer/Platforms/Minkar.platform/Developer/SDKs/Minkar.sdk
MINKAR_SDKROOT_MACOSX = ${ROOT_BINARY_DIR}/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk
SYSROOT_DIR = ${ROOT_BINARY_DIR}/sysroot

TARGET_TRIPLE = ${CpuArch}-apple-darwin${DARWIN_MAJOR}

# BSD/hier lays out the sysroot (/private, /var, /Library...) before anything
# installs into it.
# Kernel/Extensions needs headers from Libraries (dispatch) and Frameworks
# (CoreFoundation), so it is built after them rather than inside Kernel.
# CoreServices (WindowServer) links against the Frameworks.
# Frameworks/JavaScriptCore and Frameworks/WebKit link WPE WebKit, an
# external library of BSD/lib. Frameworks/SwiftUI comes after WebKit: its
# engine's AppKit backend imports it; Frameworks/Charts after SwiftUI.
# Apps builds the applications of other repositories against the public
# SDK, so it comes after everything that puts something in it.
SUBDIR ?= BSD/hier .WAIT Developer .WAIT Kernel Libraries Frameworks Kernel/Extensions \
	CoreServices BSD Frameworks/JavaScriptCore Frameworks/WebKit Frameworks/SwiftUI \
	Frameworks/Charts Apps SystemLibrary

# 'bmake ONLY_STAGE=Frameworks Frameworks' builds that stage alone, without
# walking (and re-checking) the stages before it first.
.if defined(ONLY_STAGE)
SUBDIR :=	${ONLY_STAGE}
.endif

.export ROOT_SOURCE_DIR ROOT_BINARY_DIR ARCH_CONFIGS KERNEL_CONFIGS \
	PROD_VERSION PROD_COMPAT_VERSION PROD_FAMILY CFLAGS DEVEL DARWIN_VERSION \
	LLVM_VERSION_MAJOR LLVM_VERSION_MINOR LLVM_VERSION_PATCH \
	LLVM_VERSION PROD_MAJOR PROD_MINOR PROD_PATCH DARWIN_MAJOR \
	DARWIN_MINOR DARWIN_PATCH MACOS_VERSION_MIN MACOSX_DEPLOYMENT_TARGET \
	RUNTIME_SPEC_PATH OPSYS MACHINE BuildArch CpuArch XNU_SOURCE_DIR \
	KEXT_SOURCE_DIR SDK_SOURCE_DIR PLATFORM_SOURCE_DIR MINKAR_SDKROOT \
	MINKAR_SDKROOT_MACOSX SYSROOT_DIR TARGET_TRIPLE MAKEOBJDIRPREFIX \
	TOOLCHAIN TOOLS SRCTOP OBJTOP SRCROOT OBJROOT MK_AUTO_OBJ MK_UNIFIED_OBJDIR \
	HOST_CC HOST_CXX HOST_AR SOURCE_DATE_EPOCH TOOLCHAIN_SOURCE TOOLCHAIN_SRC \
	LLVM_HOST_DIR XNU_USERLAND XNU_USERLAND_OBJ \
	KERNEL_SDKROOT MINKAR_NCPU NESTED_LOAD

version:
	${MAKE} -C ${.CURDIR}/SystemLibrary SystemVersion.plist

# The progress page (Docs/Progress.md) and its
# SVGs, from Docs/progress/status.toml, and the generated parts of
# Docs/Compatibility.md and .es.md (the matrix from gate BC's results, the
# frameworks the designated apps ask for from Docs/progress/frameworks.tsv),
# and Docs/Userland.md's command tables from Docs/progress/commands.tsv.
# CI checks they are current.
progress: .PHONY
	python3 ${.CURDIR}/tools/progress/gen.py ${.CURDIR}/Docs/progress/status.toml \
	    ${.CURDIR}/Docs/progress ${.CURDIR}/Docs/Progress.md ${.CURDIR}/README.md \
	    ${.CURDIR}/README.es.md
	python3 -B ${.CURDIR}/tools/compat/matrix.py ${.CURDIR}/Docs/progress/compatibility.tsv \
	    ${.CURDIR}/Docs/progress/frameworks.tsv \
	    ${.CURDIR}/Docs/Compatibility.md ${.CURDIR}/Docs/Compatibility.es.md
	python3 -B ${.CURDIR}/tools/check/commands-report.py \
	    --data ${.CURDIR}/Docs/progress/commands.tsv --page ${.CURDIR}/Docs/Userland.md

# Bootable disk image and QEMU boot test (Image/Makefile). Not part of
# "world": they need root, network access for the EFI loader, and time.
efiloader image installer-image release-image boottest boottest-key: .PHONY
	${MAKE} -C ${.CURDIR}/Image ${.TARGET}

# ------------------------------------------------------------------------
#  Per-layer targets
# ------------------------------------------------------------------------
# 'bmake <layer>' builds a layer's stages alone, in order (as ONLY_STAGE
# does), on the layers below it already built ('world' builds them all).
# 'bmake <layer>-check' checks what the layer installed, without booting;
# 'layers-check' runs them all, and 'image-check' boots the image to gate
# M2 (after 'image').
#
#   layer       stages                       <layer>-check
#   toolchain   BSD/hier Developer           the toolchain manifest
#   kernel      Kernel Kernel/Extensions     the kernel is a Mach-O and the
#                                            kernelcache well formed; every
#                                            kext a kext bundle
#   libsystem   Libraries                    what /usr/lib loads is there
#   frameworks  Frameworks                   what the frameworks load is
#                                            there; their plists parse
#   userland    BSD                          what the commands load is there
#   sysapps     CoreServices                 what CoreServices loads is
#               Frameworks/JavaScriptCore
#               Frameworks/WebKit
#               Frameworks/SwiftUI
#               Frameworks/Charts Apps
#               SystemLibrary
#                                            there; the system's plists parse
LAYERS =		toolchain kernel libsystem frameworks userland sysapps
LAYER_toolchain =	BSD/hier Developer
LAYER_kernel =		Kernel Kernel/Extensions
LAYER_libsystem =	Libraries
LAYER_frameworks =	Frameworks
LAYER_userland =	BSD
LAYER_sysapps =		CoreServices Frameworks/JavaScriptCore Frameworks/WebKit \
			Frameworks/SwiftUI Frameworks/Charts Apps SystemLibrary
SYSROOT_CHECK =		python3 -B ${ROOT_SOURCE_DIR}/tools/check/sysroot-check.py \
			--sysroot ${SYSROOT_DIR} --tools ${TOOLS}

.for l in ${LAYERS}
${l}: .PHONY
.for s in ${LAYER_${l}}
	${MAKE} -m ${ROOT_SOURCE_DIR}/BSD/share/mk ONLY_STAGE=${s} ${s}
.endfor
.endfor

toolchain-check: .PHONY
	env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL sh ${TOOLCHAIN_SRC}/tools/manifest.sh check ${TOOLCHAIN}

kernel-check: .PHONY
	${SYSROOT_CHECK} macho /System/Library/Kernels/kernel
	${SYSROOT_CHECK} kernelcache ${ROOT_BINARY_DIR}/kernelcache
	${SYSROOT_CHECK} kexts /System/Library/Extensions

libsystem-check: .PHONY
	${SYSROOT_CHECK} links /usr/lib

frameworks-check: .PHONY
	${SYSROOT_CHECK} links /System/Library/Frameworks
	${SYSROOT_CHECK} plists /System/Library/Frameworks

userland-check: .PHONY
	${SYSROOT_CHECK} links /bin /sbin /usr/bin /usr/sbin /usr/libexec

sysapps-check: .PHONY
	${SYSROOT_CHECK} links /System/Library/CoreServices
	${SYSROOT_CHECK} plists /System/Library/LaunchDaemons \
	    /System/Library/CoreServices /Library /etc

layers-check: .PHONY ${LAYERS:S/$/-check/}

image-check: .PHONY
	${MAKE} -C ${.CURDIR}/Image boottest GATE=M2

# Gate M3: the tools of Tests/M3, built on the host with their tests and
# installed in the sysroot ('m3-tools', then 'image'); 'm3-check' boots
# the image and runs their tests in it.
m3-tools: .PHONY
	${MAKE} -m ${ROOT_SOURCE_DIR}/BSD/share/mk ONLY_STAGE=Tests/M3 Tests/M3

# Gate BC (Docs/ROADMAP.md, lane BC): the designated apps' published
# binaries (tools/symbols/reference-apps.tsv) run in the image. 'bc-tools'
# puts Tests/BC's watcher and runner in the sysroot, before 'bmake image';
# 'bc-check' downloads the apps to BC_APPS (kept between runs, never put
# in the image), boots the image and runs each one, and fails on a
# regression against Docs/progress/compatibility.tsv. BC_UPDATE=yes writes
# the new results there (then 'bmake progress' for Docs/Compatibility.md).
bc-tools: .PHONY
	${MAKE} -m ${ROOT_SOURCE_DIR}/BSD/share/mk ONLY_STAGE=Tests/BC Tests/BC

BC_APPS ?=	${ROOT_BINARY_DIR}/bc-apps
bc-check: .PHONY
	python3 -B ${.CURDIR}/tools/compat/bc-gate.py --image ${ROOT_BINARY_DIR}/Minkar.img \
	    --apps ${BC_APPS} --log ${ROOT_BINARY_DIR}/boottest-BC.log \
	    ${BC_UPDATE:Myes:S/yes/--update/} ${BC_ARGS}

# Lane ARM's ARM0: tools/ci/arm64-compile.sh compiles the objects of
# ARM64_DIRS for arm64 with ARM64_CC and ARM64_CXX, into ARM64_OBJ; nothing
# is linked.
arm64-objs: .PHONY
.for d in ${ARM64_DIRS}
	@objs=$$(${MAKE} -C ${.CURDIR}/${d} -V OBJS | tr ' ' '\n' | grep -E '\.(o|pieo|pico)$$' | sort -u); \
	echo "arm64-objs: ${d}: $$(echo $$objs | wc -w) objects"; \
	[ -n "$$objs" ] || { echo "arm64-objs: ${d} has no OBJS" >&2; exit 1; }; \
	${MAKE} -C ${.CURDIR}/${d} MAKEOBJDIRPREFIX=${ARM64_OBJ} CC=${ARM64_CC} \
	    CXX=${ARM64_CXX} OBJC=${ARM64_CC} $$objs
.endfor

# Gallery (Tests/Gallery): a development app with every AppKit control and
# a report of what AppKit lacks, for test images only: 'bmake gallery'
# before 'bmake image' puts it in /Applications/Developer.
gallery: .PHONY
	${MAKE} -m ${ROOT_SOURCE_DIR}/BSD/share/mk ONLY_STAGE=Tests/Gallery Tests/Gallery

# The template Atlas's apps start from (Developer/Templates/AtlasApp), for
# test images: 'bmake atlas-app-template' before 'bmake image' puts it in
# /Applications/Developer as Sample.app.
atlas-app-template: .PHONY
	${MAKE} -m ${ROOT_SOURCE_DIR}/BSD/share/mk ONLY_STAGE=Developer/Templates/AtlasApp Developer/Templates/AtlasApp

# SwiftFormat's suite alone takes about half an hour in a VM.
m3-check: .PHONY
	${MAKE} -C ${.CURDIR}/Image boottest GATE=M3 BOOTTEST_TIMEOUT=${M3_BOOTTEST_TIMEOUT:U5400}

# Gate W0: WebKit's dependencies (BSD/lib) pass their own tests: each one
# built again with them into /usr/local/tests/w0 ('w0-tests', then
# 'image'); 'w0-check' boots the image and runs them.
w0-tests: .PHONY
	${MAKE} -m ${ROOT_SOURCE_DIR}/BSD/share/mk ONLY_STAGE=Tests/W0 Tests/W0

# Gate W0 runs on a physical machine running Minkar (W0_HOST=root@address,
# W0_SSH_KEY: the key to log in with): in nested VMs GLib's lock tests do
# not finish. w0-check-vm is the same in boottest's VM, for development.
# Every library of Tests/W0 (a directory with a run.sh; httpd is a tool).
W0_LIBS !=	cd ${.CURDIR}/Tests/W0 && ls */run.sh | sed 's|/run.sh||'
w0-check: .PHONY
.if !defined(W0_HOST)
	@echo "w0-check: W0_HOST=root@address (a physical machine running Minkar) is required" >&2; false
.else
	sh ${.CURDIR}/Tests/W0/runner/check-host.sh ${SYSROOT_DIR} ${W0_HOST} "${W0_SSH_KEY:U}" ${W0_LIBS}
.endif

w0-check-vm: .PHONY
	${MAKE} -C ${.CURDIR}/Image boottest GATE=W0 BOOTTEST_TIMEOUT=${W0_BOOTTEST_TIMEOUT:U5400}

# Gate W1: JavaScriptCore passes JSTests' suites (Tests/W1/check-host.sh,
# WebKit's own runner over ssh) on a machine running Minkar: W1_HOST=
# user@address[:port], W1_SSH_KEY the key to log in with, W1_SUITES some
# suites only (es6.yaml stress ...). The results go to W1_OUT. The jsc is
# WPE WebKit's (W1_JSC, built by BSD/lib/wpewebkit and not installed): the
# JavaScriptCore the system ships, linked into it statically.
W1_OUT ?=	${ROOT_BINARY_DIR:U${.OBJDIR}}/w1-results
W1_JSC ?=	${MAKEOBJDIRPREFIX}${.CURDIR:tA}/BSD/lib/wpewebkit/build/bin/jsc
w1-check: .PHONY
.if !defined(W1_HOST)
	@echo "w1-check: W1_HOST=user@address[:port] (a machine running Minkar) is required" >&2; false
.else
	webkit=$$(sh ${.CURDIR}/BSD/lib/libdrm/fetch.sh ${.CURDIR}/Tests/W1/MANIFEST \
	    ${ROOT_BINARY_DIR:U${.OBJDIR}}/src-cache) && \
	sh ${.CURDIR}/Tests/W1/check-host.sh ${W1_JSC} $$webkit ${W1_HOST} "${W1_SSH_KEY:U}" \
	    ${W1_OUT} ${W1_SUITES:U}
.endif

# Gate W2: WPE WebKit draws Tests/W2/page.html on a machine running Minkar
# and the image matches the page's reference (Tests/W2/check-host.sh):
# W2_HOST=user@address[:port], W2_SSH_KEY the key to log in with. The
# rendering, the reference and their difference go to W2_OUT.
W2_OUT ?=	${ROOT_BINARY_DIR:U${.OBJDIR}}/w2-results
w2-check: .PHONY
.if !defined(W2_HOST)
	@echo "w2-check: W2_HOST=user@address[:port] (a machine running Minkar) is required" >&2; false
.else
	sh ${.CURDIR}/Tests/W2/check-host.sh ${TOOLCHAIN}/usr/bin ${MINKAR_SDKROOT} ${W2_HOST} \
	    "${W2_SSH_KEY:U}" ${W2_OUT}
.endif

.include "./BSD/share/mk/bsd.subdir.mk"
