# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# apfs: PureDarwin's APFS kext and libapfsrw (MIT; Kernel/_PROVENANCE),
# reading and writing APFS containers of 4096-byte blocks, unencrypted,
# one volume each. libapfsrw is built for the kernel (APFSRW_KERNEL).

MK_WERROR = no
SUBDIR =
KEXT = apfs
KERNEL_PRIVATE = yes
INFO_PLIST = Info.plist
BUNDLE_IDENTIFIER = com.apple.filesystems.apfs
BUNDLE_VERSION = 0.1

.PATH: ${.CURDIR}/libapfsrw/src
SRCS =	apfs_btree.c apfs_decmpfs.c apfs_iokit.cpp apfs_vfsops.c apfs_vnops.c \
	apfsrw.c apfsrw_kern.c apfsrw_name.c

# The exported headers before xnu's sources (machine_routines.h is
# private there); sys/malloc.h for _MALLOC, which Darwin 25's headers no
# longer bring in, with its size_t; IOInterrupts.h for the handler type
# machine_routines.h names (the kext uses XNU_KERNEL_PRIVATE headers).
CFLAGS = -DAPFSRW_KERNEL=1 -include sys/types.h -include sys/malloc.h -include IOKit/IOInterrupts.h -Wno-sign-conversion -Wno-implicit-int-conversion \
	-I${.CURDIR} -I${.CURDIR}/libapfsrw/include \
	-I${.CURDIR}/libapfsrw/third_party/utf8proc \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/osfmk \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/san \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS/bsd \
	-I${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu/EXPORT_HDRS \
	-I${ROOT_SOURCE_DIR}/Kernel/xnu/EXTERNAL_HEADERS \
	-I${ROOT_SOURCE_DIR}/Kernel/xnu/iokit \
	-I${ROOT_SOURCE_DIR}/Kernel/xnu/osfmk \
	-I${ROOT_SOURCE_DIR}/Kernel/xnu/bsd \
	-I${ROOT_SOURCE_DIR}/Kernel/xnu/libkern

.include <minkar.kext.mk>
