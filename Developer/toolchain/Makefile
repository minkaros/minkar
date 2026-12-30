# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The toolchain (Docs/Structure.md, R1), into TOOLCHAIN: the release
# pinned in tools/toolchain/MANIFEST.bin and MANIFEST.src, fetched and
# checked (tools/toolchain/fetch.sh); or, with TOOLCHAIN_SOURCE set to a
# checkout of minkaros/minkar-toolchain, built from it. Built so, its
# SOURCE_DATE_EPOCH is the date of that checkout's commit, not of this
# tree's: the same toolchain commit makes the same bytes whatever Minkar
# commit builds it (tools/manifest.sh checks the bytes).

.if !empty(TOOLCHAIN_SOURCE)
all install clean: .PHONY
	env SOURCE_DATE_EPOCH=$$(git -c safe.directory='*' -C ${TOOLCHAIN_SOURCE} log -1 --format=%ct) \
	    ${MAKE} -C ${TOOLCHAIN_SOURCE} ${.TARGET}
.if ${MINKAR_CCACHE:Uno} == "yes"
	sh ${ROOT_SOURCE_DIR}/tools/toolchain/ccache-links.sh ${TOOLCHAIN}/usr/bin ${MINKAR_CC:H}
.endif
.else
all install: .PHONY
	sh ${ROOT_SOURCE_DIR}/tools/toolchain/fetch.sh ${TOOLCHAIN} ${LLVM_HOST_DIR} \
	    ${ROOT_BINARY_DIR}/src-cache > /dev/null
.if ${MINKAR_CCACHE:Uno} == "yes"
	sh ${ROOT_SOURCE_DIR}/tools/toolchain/ccache-links.sh ${TOOLCHAIN}/usr/bin ${MINKAR_CC:H}
.endif

clean: .PHONY
.endif
