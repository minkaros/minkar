# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ApfsFileSystemDriver: PureDarwin's (MIT; Kernel/_PROVENANCE). On an
# Apple_APFS partition it publishes the container's media, and on that one
# media per volume, for diskarbitrationd and the apfs kext. Its bundle
# identifier is Minkar's (the imported Info.plist named another project).

MK_WERROR = no
SUBDIR =
KEXT = ApfsFileSystemDriver
KERNEL_PRIVATE = yes
INFO_PLIST = Info.plist
BUNDLE_IDENTIFIER = org.minkar.driver.ApfsFileSystemDriver
BUNDLE_VERSION = 0.1

SRCS =	ApfsFileSystemDriver.cpp

CFLAGS = -I${.CURDIR:H}/apfs -I${.CURDIR:H}/apfs/libapfsrw/include -I${.CURDIR:H}/IOStorageFamily -Wno-sign-conversion -Wno-implicit-int-conversion \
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
