# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The toolchain (Docs/Structure.md, R1), built from its sources in
# TOOLCHAIN_SOURCE (the top-level Makefile), into TOOLCHAIN.

all install clean: .PHONY
	${MAKE} -C ${TOOLCHAIN_SOURCE} ${.TARGET}
