// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The two operator new variants that take a type descriptor, which the
// libc++ of the toolchain (LLVM 21) does not have. Darwin 25's dyld binds
// every replaceable operator new and delete it lists (common/MachOFile.cpp,
// sTreatAsWeak) for a main executable with weak definitions, these two
// among them, so without them such an app (iTerm2) did not load. The
// descriptor only describes the type allocated: the memory is what the
// plain operator new gives, through it, so an app's own operator new and
// the new handler apply.

#include <cstddef>
#include <new>

namespace std {
enum class __type_descriptor_t : unsigned long long {};
}

__attribute__((visibility("default")))
void *operator new(std::size_t size, std::__type_descriptor_t) {
    return ::operator new(size);
}

__attribute__((visibility("default")))
void *operator new[](std::size_t size, std::__type_descriptor_t) {
    return ::operator new[](size);
}
