/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * TargetPolicy.h's settings for the program this file is built into,
 * dyld or libdyld; neither is the static linker, so neither allows a
 * missing platform and both infer one for old binaries.
 *
 * dyld validates images it has loaded and slid (mach_o/Image.cpp: "in
 * dyld, when this is called, the image is already rebased"). libdyld
 * validates Mach-O files a program hands it whole (libdyld/utils.cpp's
 * macho_* functions, Image::MappingKind::wholeSliceMapped): their
 * pointers are the file's. Both check initializers: the reference
 * system's libdyld rejects a dylib whose initializer points into __DATA.
 */

#include "TargetPolicy.h"

namespace mach_o {

const bool gImageValidateInitializers = true;
#if BUILDING_DYLD
const bool gImageAssumeContentRebased = true;
#else
const bool gImageAssumeContentRebased = false;
#endif
const bool gHeaderAllowEmptyPlatform = false;
const bool gHeaderAddImplicitPlatform = true;

} // namespace mach_o
