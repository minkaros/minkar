/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * libelf's 64-bit section cooking: clscook.c compiled a second time with
 * _ELF64 defined, as clscook.c's own comment asks ("This module is
 * compiled twice, the second time having -D_ELF64 defined"). That pass
 * also gives elf_macho_str_off, which clscook.c defines only then.
 */

#define	_ELF64
#include "clscook.c"
