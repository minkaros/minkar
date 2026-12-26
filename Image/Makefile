# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ------------------------------------------------------------------------
#  MINKAR BUILD SYSTEM - Bootable image and boot tests (plan, Phase 0)
# ------------------------------------------------------------------------
#
#   bmake -m BSD/share/mk image       loader + disk image   (needs root)
#   bmake -m BSD/share/mk boottest    boot it in QEMU, gate M0
#   bmake -m BSD/share/mk boottest GATE=M1
#
# Run from the top of the tree after "world"; the top-level Makefile
# forwards these targets here.
#
# The EFI loader is ravynsoft/efiloader (MIT; EDK2 is BSD-2-Clause-Patent),
# fetched at a pinned commit into the build directory and built with the
# Minkar toolchain's clang (EDK2 CLANGDWARF). Set EFILOADER_SRC to use an
# existing checkout.

EFILOADER_REPO ?=	https://github.com/ravynsoft/efiloader.git
EFILOADER_COMMIT ?=	05c194f2a59f582f0ffcf3c68bcd86a982de80c5
# efiloader lacks EDK2's BaseTools/Source/Python/build (its ".gitignore"
# entry "Build/" swallowed it on a case-insensitive disk). Restore it from
# the EDK2 revision the loader's tree matches.
EDK2_RAW ?=		https://raw.githubusercontent.com/tianocore/edk2
EDK2_COMMIT ?=		e0184abff13fccd9df69bb44fa9edbd4062cc99e
EDK2_BUILD_PY =		BuildReport.py __init__.py build.py buildoptions.py

# Our changes on top of the pinned commit (patches/): a fix to send
# upstream, then Minkar's boot paths and loader banner, the volume the
# loader reads from (its own, not the first one the firmware found), and
# memory reserved from the firmware before the loader writes to it, the
# EFI configuration tables' addresses (SMBIOS's for the kernel), the
# bus and TSC frequencies measured on real Intel processors, and display
# controllers' option ROMs as the firmware read them (for GPU drivers),
# the firmware's startup sound turned off or on, one boot's settings
# for once (org.minkar.boot.once.plist, deleted as it is read), and the
# graphical boot (the boot screen, Command-V for verbose mode, the boot
# picker on Alt).
EFILOADER_PATCHES =	efiloader-0001-macho-16-char-names.patch \
			efiloader-0002-minkar-boot-paths.patch \
			efiloader-0003-boot-volume.patch \
			efiloader-0004-kernel-memory.patch \
			efiloader-0005-graphics-mode.patch \
			efiloader-0006-configuration-table-address.patch \
			efiloader-0007-bus-and-tsc-frequency.patch \
			efiloader-0008-loader-log.patch \
			efiloader-0009-pci-option-roms.patch \
			efiloader-0010-startup-sound.patch \
			efiloader-0011-boot-once.patch \
			efiloader-0012-graphical-boot.patch \
			efiloader-0013-kernel-entry.patch \
			efiloader-0014-fileset-collection.patch \
			efiloader-0015-csr-boot.patch \
			efiloader-0016-picker-and-log-times.patch \
			efiloader-0017-picker-end-without-text-console.patch \
			efiloader-0018-entropy-or-stop.patch

EFILOADER_SRC ?=	${ROOT_BINARY_DIR}/src/efiloader
EFILOADER_TOOLS =	${ROOT_BINARY_DIR}/src/efiloader-tools
LOADER =		${EFILOADER_SRC}/Build/EmulatorX64/DEBUG_CLANGDWARF/X64/loader.efi

IMAGE ?=		${ROOT_BINARY_DIR}/Minkar.img
# 4.5 GB: room for large apps and their caches in the test VMs; gate BC
# installs UTM (1.4 GB) on a system that leaves 1.4 GB of 3 GB free. A
# sparse file: only what is written takes room on the host.
IMAGE_SIZE_MB ?=	4608
KERNELCACHE ?=		${ROOT_BINARY_DIR}/kernelcache
# msgbuf: dmesg keeps the whole boot (a release kernel's 16 KB fill before
# the login; the NVMe test reads its driver's boot lines there). -v: the
# development and test images boot verbose (their console on the serial
# port, which the tests read); the installer and the systems it installs
# boot graphical (INSTALLER_BOOT_ARGS).
BOOT_ARGS ?=		-v debug=0x14e serial=3 keepsyms=1 msgbuf=1048576
# csr-active-config for the image's loader plist (Docs/BootArgs.md); unset,
# the loader's default, 0x3FB. The clean room's reference images use 0x3FF
# (with CSR_ALLOW_TASK_FOR_PID) so DYLD_INSERT_LIBRARIES reaches platform
# binaries for interposition measurements.
CSR_ACTIVE_CONFIG ?=
.if !empty(CSR_ACTIVE_CONFIG)
CSR_ARGS =		--csr-active-config ${CSR_ACTIVE_CONFIG}
.endif
# PID 1 until launchd runs (gate M1); empty to boot /sbin/launchd itself.
INIT ?=			/sbin/minkarinit
.if !empty(INIT)
INIT_ARGS =		--init ${INIT}
.endif
# ROOT_PASSWORD=...: root's password, for development images (passed to
# mkdiskimage through the environment, not the command line). Without it
# root has no password and nobody can log in on the console.
.if defined(ROOT_PASSWORD)
.export ROOT_PASSWORD
BOOTTEST_PASSWORD ?=	${ROOT_PASSWORD}
.endif
# The password login gates type (GATE=M2-login), by default ROOT_PASSWORD.
.if defined(BOOTTEST_PASSWORD)
.export BOOTTEST_PASSWORD
.endif
# ROOT_AUTHORIZED_KEYS=file: public keys root can log in with over ssh.
# BOOTTEST_SSH_KEY=file: the private key the M2 gate's ssh steps use.
# "bmake boottest-key" makes a pair for the tests in ${BOOTTEST_KEY}.
BOOTTEST_KEY =		${ROOT_BINARY_DIR}/boottest-ssh/id_ed25519
.if defined(ROOT_AUTHORIZED_KEYS)
.export ROOT_AUTHORIZED_KEYS
.endif
.if defined(BOOTTEST_SSH_KEY)
.export BOOTTEST_SSH_KEY
.endif
# TEST_USER=name TEST_USER_PASSWORD=...: a login account for testing (uid
# 501, group staff, admin), for development images.
.if defined(TEST_USER)
.export TEST_USER TEST_USER_PASSWORD
.endif
# AUTO_LOGIN_USER=name: the user loginwindow logs in at the first start,
# without the login window (autoLoginUser); empty: the login window asks.
# root by default until the session's user is the tests' (M5).
AUTO_LOGIN_USER ?=	root
.export AUTO_LOGIN_USER
# SSH_ROOT_LOGIN=yes: root may log in over ssh, also with its password. On
# by default for development images until version 1.0; "no" turns it off.
SSH_ROOT_LOGIN ?=	yes
.if ${SSH_ROOT_LOGIN} == "yes"
INIT_ARGS +=		--ssh-root-login
.endif
# LAUNCHD_DEBUG=1: launchd logs at debug level to the console.
.if !empty(LAUNCHD_DEBUG)
INIT_ARGS +=		--launchd-debug
.endif
# LOADER_PAUSE=<seconds>: the loader keeps its output on the screen that
# long before the kernel starts, for photos of a hardware test.
.if !empty(LOADER_PAUSE)
INIT_ARGS +=		--loader-pause ${LOADER_PAUSE}
.endif
# GRAPHICS_MODE=native, WIDTHxHEIGHT or max: the display mode the loader sets
# for the kernel (the display's own from its EDID, the largest that fits,
# or the largest);
# without it the firmware's mode stays.
.if !empty(GRAPHICS_MODE)
INIT_ARGS +=		--graphics-mode ${GRAPHICS_MODE}
.endif
GATE ?=			M0
BOOTTEST_TIMEOUT ?=	900

PYTHON ?=		python3 -B

all: image

efiloader: ${LOADER}

${EFILOADER_SRC}:
	git clone ${EFILOADER_REPO} ${.TARGET}
	git -C ${.TARGET} checkout -q ${EFILOADER_COMMIT}

${LOADER}: ${EFILOADER_SRC} ${EFILOADER_PATCHES:S,^,${.CURDIR}/patches/,}
	@test "$$(git -C ${EFILOADER_SRC} rev-parse HEAD)" = "${EFILOADER_COMMIT}" || \
	    { echo "${EFILOADER_SRC} is not at ${EFILOADER_COMMIT}"; exit 1; }
	# The patches as a set: when it changes, the tree goes back to the
	# pinned commit and they are applied again, in order (several touch
	# the same files, so one cannot be checked on its own). The files they
	# add to the loader are removed first (checkout leaves them).
	cat ${EFILOADER_PATCHES:S,^,${.CURDIR}/patches/,} | cksum > ${EFILOADER_SRC}/.minkar-patches.new
	if ! cmp -s ${EFILOADER_SRC}/.minkar-patches.new ${EFILOADER_SRC}/.minkar-patches; then \
	    git -C ${EFILOADER_SRC} checkout -q -- . && \
	    git -C ${EFILOADER_SRC} clean -fq -- MdeModulePkg/Application/Loader && \
	    for p in ${EFILOADER_PATCHES}; do \
	        git -C ${EFILOADER_SRC} apply ${.CURDIR}/patches/$$p || exit 1; \
	    done; \
	fi
	mv ${EFILOADER_SRC}/.minkar-patches.new ${EFILOADER_SRC}/.minkar-patches
	mkdir -p ${EFILOADER_SRC}/BaseTools/Source/Python/build
.for f in ${EDK2_BUILD_PY}
	test -s ${EFILOADER_SRC}/BaseTools/Source/Python/build/${f} || \
	    curl -sfL --retry 5 --retry-delay 3 --retry-all-errors -o ${EFILOADER_SRC}/BaseTools/Source/Python/build/${f} \
	    ${EDK2_RAW}/${EDK2_COMMIT}/BaseTools/Source/Python/build/${f}
.endfor
	test -x ${EFILOADER_SRC}/BaseTools/Source/C/bin/GenFw || \
	    MAKEFLAGS="" CC=${HOST_CC} CXX=${HOST_CXX} ${TOOLS}/gmake \
	    -C ${EFILOADER_SRC}/BaseTools/Source/C
	# clang wrapper: the SDK, not the Linux host, provides system headers.
	mkdir -p ${EFILOADER_TOOLS}
	printf '#!/bin/sh\nexec %s/clang --sysroot=%s "$$@"\n' ${TOOLS} \
	    ${MINKAR_SDKROOT} > ${EFILOADER_TOOLS}/clang
	chmod 755 ${EFILOADER_TOOLS}/clang
.for t in llvm-ar ld.lld lld llvm-objcopy
	ln -sf ${TOOLS}/${t} ${EFILOADER_TOOLS}/${t}
.endfor
	# edksetup.sh reloads what its last run saved, with that build tree's
	# paths: a cache copied from another tree would not find "build".
	rm -f ${EFILOADER_SRC}/Conf/BuildEnv.sh
	cd ${EFILOADER_SRC} && env -u WORKSPACE -u EDK_TOOLS_PATH -u MAKEFLAGS \
	    CLANG_BIN=${EFILOADER_TOOLS}/ \
	    CPATH=${MINKAR_SDKROOT}/System/Library/Frameworks/Kernel.framework/Versions/A/Headers:${MINKAR_SDKROOT}/usr/include \
	    bash -c '. ./edksetup.sh >/dev/null && build -t CLANGDWARF -a X64 \
	        -p EmulatorPkg/EmulatorPkg.dsc \
	        -m MdeModulePkg/Application/Loader/Loader.inf'

# Signs the sysroot's executables and writes its static trust cache
# (Docs/ADR/0001-Kernel-Entitlements.md). cstest's copies outside the
# cache stay out of it.
TRUST_CACHE_EXCLUDE ?=	/usr/local/tests/codesign/outside

# The boot picker's icons (tools/boot/picker-icons.py), drawn once.
PICKER_ICONS =		${ROOT_BINARY_DIR}/boot-picker-icons
${PICKER_ICONS}/.done: ${.CURDIR:H}/tools/boot/picker-icons.py ${.CURDIR:H}/tools/boot/pngraw.py
	${PYTHON} ${.CURDIR:H}/tools/boot/picker-icons.py ${PICKER_ICONS}
	touch ${.TARGET}

# Which commit an image is of, in it: the whole hash, whether the tree had
# changes not committed, and when the image was made. ProductBuildVersion
# only has seven digits. Written with every image, as the tree is then.
COMMIT_FILE =		${SYSROOT_DIR}/System/Library/CoreServices/MinkarCommit
build-commit: .PHONY
	cd ${.CURDIR:H} && { \
	    echo "commit $$(git rev-parse HEAD)" && \
	    echo "changes $$(test -z "$$(git --no-optional-locks status --porcelain --untracked-files=no)" && echo no || echo yes)" && \
	    echo "image $$(date -u +%Y-%m-%dT%H:%M:%SZ)"; } > ${COMMIT_FILE}.new
	mv ${COMMIT_FILE}.new ${COMMIT_FILE}
	chmod 644 ${COMMIT_FILE}

image: ${LOADER} ${PICKER_ICONS}/.done build-commit
	${PYTHON} ${.CURDIR:H}/tools/mktrustcache.py \
	    ${TRUST_CACHE_EXCLUDE:S/^/--exclude /} ${SYSROOT_DIR}
	${PYTHON} ${.CURDIR}/mkdiskimage.py --sysroot ${SYSROOT_DIR} \
	    --kernelcache ${KERNELCACHE} --loader ${LOADER} --output ${IMAGE} \
	    --picker-icons ${PICKER_ICONS} \
	    --size-mb ${IMAGE_SIZE_MB} --boot-args "${BOOT_ARGS}" \
	    ${CSR_ARGS} \
	    ${INIT_ARGS}

# The installation medium (I3, the maintainer's choices of 23 Nov 2026):
# the same system, starting the Installer alone (no accounts, no automatic
# login, no ssh for root, no Setup). Written to a USB stick as it is (dd).
# INSTALLER_ROOT_AUTHORIZED_KEYS: root's ssh keys, for the installation
# tests only.
INSTALLER_IMAGE ?=	${ROOT_BINARY_DIR}/MinkarInstaller.img
# The graphical boot (the logo and the bar; Command-V or the boot picker,
# Alt, for verbose mode), and so, as bless keeps the medium's boot
# settings, for the system it installs. No serial=3: it moves the console
# to a serial port, which a computer's screen then never shows.
INSTALLER_BOOT_ARGS ?=	keepsyms=1 msgbuf=1048576 panic_summary=1
# The display's own mode (from its EDID) for the medium, and so, as bless
# keeps the medium's boot settings, for the system it installs.
INSTALLER_GRAPHICS_MODE ?=	native
# The medium as large as its content (0), not IMAGE_SIZE_MB: less to write
# to a USB stick. The system it installs has the whole disk.
INSTALLER_SIZE_MB ?=	0
.if !empty(INSTALLER_ROOT_AUTHORIZED_KEYS)
INSTALLER_ARGS =	--root-authorized-keys ${INSTALLER_ROOT_AUTHORIZED_KEYS} --ssh-root-login
.endif
.if !empty(INIT)
INSTALLER_ARGS +=	--init ${INIT}
.endif
# Paths of the system left off the medium (and so off the systems it
# installs).
INSTALLER_EXCLUDE ?=

installer-image: ${LOADER} ${PICKER_ICONS}/.done build-commit
	${PYTHON} ${.CURDIR:H}/tools/mktrustcache.py \
	    ${TRUST_CACHE_EXCLUDE:S/^/--exclude /} ${SYSROOT_DIR}
	env -u ROOT_PASSWORD -u ROOT_AUTHORIZED_KEYS -u TEST_USER -u TEST_USER_PASSWORD \
	    -u AUTO_LOGIN_USER ${PYTHON} ${.CURDIR}/mkdiskimage.py --sysroot ${SYSROOT_DIR} \
	    --kernelcache ${KERNELCACHE} --loader ${LOADER} --output ${INSTALLER_IMAGE} \
	    --picker-icons ${PICKER_ICONS} \
	    --size-mb ${INSTALLER_SIZE_MB} --volume-name "Minkar Installer" --boot-args "${INSTALLER_BOOT_ARGS}" \
	    --graphics-mode ${INSTALLER_GRAPHICS_MODE} --installer-medium ${INSTALLER_ARGS} \
	    ${INSTALLER_EXCLUDE:@p@--exclude ${p}@}

# The release: the installation medium with nothing of the development
# images. launchd itself as PID 1 (no INIT), no ssh keys for root, and
# nothing of the tests (/usr/local: Tests/W0, W1 and the test tools), then
# checked (check-release.sh). Named after the version.
RELEASE_IMAGE ?=	${ROOT_BINARY_DIR}/Minkar-${PROD_VERSION}.img
RELEASE_EXCLUDE ?=	/usr/local
release-image: .PHONY
	${MAKE} -C ${.CURDIR} installer-image INIT= INSTALLER_ROOT_AUTHORIZED_KEYS= \
	    INSTALLER_IMAGE=${RELEASE_IMAGE} INSTALLER_EXCLUDE="${RELEASE_EXCLUDE}"
	sh ${.CURDIR}/check-release.sh ${RELEASE_IMAGE} "${PROD_VERSION}" "${PROD_FAMILY}"

boottest-key:
	test -f ${BOOTTEST_KEY} || { mkdir -p ${BOOTTEST_KEY:H} && \
	    ssh-keygen -q -t ed25519 -N '' -C minkar-boottest -f ${BOOTTEST_KEY}; }
	@echo "image:    ROOT_AUTHORIZED_KEYS=${BOOTTEST_KEY}.pub"
	@echo "boottest: BOOTTEST_SSH_KEY=${BOOTTEST_KEY}"

# A panic is printed with function names from the unstripped kernel and
# the kexts of this build (tools/panic-report.py).
BOOTTEST_KERNEL ?=	${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/${KERNEL_CONFIGS}_${ARCH_CONFIGS}/kernel.unstripped
BOOTTEST_KEXTS ?=	${SYSROOT_DIR}/System/Library/Extensions

boottest:
	${PYTHON} ${.CURDIR}/boottest.py --image ${IMAGE} --gate ${GATE} \
	    --timeout ${BOOTTEST_TIMEOUT} --log ${ROOT_BINARY_DIR}/boottest-${GATE}.log \
	    --kernel ${BOOTTEST_KERNEL} --kexts ${BOOTTEST_KEXTS}

.PHONY: all efiloader image boottest boottest-key
