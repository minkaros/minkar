/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The few functions of the C++ library dyld's code needs out of line with
 * the toolchain's libc++ (LLVM 21), for dyld, which links no C++ library:
 * libc++.a and libc++abi.a bring exceptions, stdio and thread-local
 * storage, none of which dyld may use. (dyld's glue.c has
 * std::__libcpp_verbose_abort and __cxa_pure_virtual.)
 *
 * - std::__hash_memory: the hash of std::hash for strings and the like,
 *   used by dyld's unordered maps. Any good hash will do inside one
 *   process: 64-bit FNV-1a. Defined by its mangled name, as <string>
 *   declares it otherwise in a file built without extern templates.
 * - operator new and delete: dyld has no heap of its own for them (its
 *   static libsyscall's malloc returns NULL, by design); its code only uses
 *   them in paths dyld itself never runs. new stops dyld, delete does
 *   nothing.
 * - std::string's members libc++ keeps out of line (the export trie's
 *   reader uses strings): instantiated here, this file being built with
 *   _LIBCPP_DISABLE_EXTERN_TEMPLATE.
 */

#include <stddef.h>
#include <stdint.h>
#include <unistd.h>
#include <string>

extern "C" int _simple_dprintf(int fd, const char *fmt, ...);

[[noreturn]] static void
minkar_dyld_stop(void)
{
	__builtin_trap();
}

extern "C" size_t minkar_hash_memory(const void *ptr, size_t size) noexcept
    __asm__("__ZNSt3__113__hash_memoryEPKvm");

size_t
minkar_hash_memory(const void *ptr, size_t size) noexcept
{
	const unsigned char *p = static_cast<const unsigned char *>(ptr);
	uint64_t h = 0xcbf29ce484222325ULL;

	for (size_t i = 0; i < size; i++) {
		h ^= p[i];
		h *= 0x100000001b3ULL;
	}
	return static_cast<size_t>(h);
}

template class std::basic_string<char>;

void *
operator new(size_t size)
{
	_simple_dprintf(2, "dyld: operator new(%lu) is not available in dyld\n", (unsigned long)size);
	minkar_dyld_stop();
}

void
operator delete(void *) noexcept
{
}

void
operator delete(void *, size_t) noexcept
{
}
