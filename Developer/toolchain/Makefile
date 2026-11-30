# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The toolchain (Docs/Structure.md, R1), into TOOLCHAIN: the release
# pinned in tools/toolchain/MANIFEST.bin and MANIFEST.src, fetched and
# checked (tools/toolchain/fetch.sh); or, with TOOLCHAIN_SOURCE set to a
# checkout of minkaros/minkar-toolchain, built from it.

.if !empty(TOOLCHAIN_SOURCE)
all install clean: .PHONY
	${MAKE} -C ${TOOLCHAIN_SOURCE} ${.TARGET}
.else
all install: .PHONY
	sh ${ROOT_SOURCE_DIR}/tools/toolchain/fetch.sh ${TOOLCHAIN} ${LLVM_HOST_DIR} \
	    ${ROOT_BINARY_DIR}/src-cache > /dev/null

clean: .PHONY
.endif
