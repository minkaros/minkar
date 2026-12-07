/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Included before every C and C++ source of Swift's runtime.
 *
 * With objc4-951's <objc/objc-internal.h> and dyld-1378's
 * <mach-o/dyld_priv.h> in the SDK, the runtime's ImageInspectionMachO.cpp
 * takes the objc_addLoadImageFunc2 path, which declares
 * _dyld_lookup_section_info weak with LLVM_ATTRIBUTE_WEAK without
 * including llvm/Support/Compiler.h, where it is defined. Defined here
 * the same way.
 */
#ifndef LLVM_ATTRIBUTE_WEAK
#define LLVM_ATTRIBUTE_WEAK __attribute__((__weak__))
#endif
