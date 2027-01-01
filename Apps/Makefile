# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Atlas's apps that live in a repository of their own (Docs/Structure.md,
# R4): the commit MANIFEST pins, built against the SDK this build has just
# made and installed in the sysroot (build.sh).
#
#   APPS_SOURCE   a checkout of minkar-apps to build instead, as it is

SUBDIR =

# The SDK's version (tools/sdk/package.py): Minkar's, and a number that rises
# with what the SDK holds. The apps' manifests say the least one they need.
SDK_VERSION =	25.5.3-3

all: .PHONY
	env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL APPS_SOURCE="${APPS_SOURCE}" \
	    sh ${.CURDIR}/build.sh ${SDK_VERSION} ${MINKAR_SDKROOT} ${TOOLCHAIN} ${ROOT_BINARY_DIR} ${SYSROOT_DIR}

.include <bsd.subdir.mk>
