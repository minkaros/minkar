# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# libgpg-error, Libgcrypt's error codes (WebKit W0). The host is named
# x86_64-apple-darwin, without the version, so its lock object header
# (syscfg/lock-obj-pub.x86_64-apple-darwin.h) is found. Its build-host
# tool (mkheader) is made with CC_FOR_BUILD, gcc unless told: the host's
# cc, as dash and bash do (a host may have no gcc).

SUBDIR =
EXTLIB =	libgpg-error
EXTLIB_SYSTEM =	autotools
EXTLIB_OPTIONS = --disable-doc --disable-tests --disable-nls --disable-languages \
		--host=x86_64-apple-darwin \
		--enable-install-gpg-error-config
EXTLIB_LIBS =	libgpg-error.0.dylib
EXTLIB_SDK_FILES = usr/bin/gpgrt-config
EXTLIB_LICENSES = COPYING.LIB
EXTLIB_ENV =	CC_FOR_BUILD=cc

.include <minkar.extlib.mk>
