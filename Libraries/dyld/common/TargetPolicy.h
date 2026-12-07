/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * How mach_o's checks of a binary (mach_o/Image.cpp, mach_o/UnsafeHeader.cpp)
 * behave in the program they are linked into. mach_o/ is built once for
 * both dyld and libdyld; TargetPolicy.cpp is built for each of them and
 * sets these.
 *
 * gImageValidateInitializers: Image::validate() also checks that every
 *     initializer points into an executable segment.
 * gImageAssumeContentRebased: the image's pointers are already slid (it
 *     was loaded by dyld), so an initializer pointer is read as an
 *     address, not as an unslid value of the file.
 * gHeaderAllowEmptyPlatform: a binary with no platform load command is
 *     valid (UnsafeHeader::validSemanticsPlatform(): "allow empty
 *     platform in static linker").
 * gHeaderAddImplicitPlatform: an old binary with no platform load
 *     command counts as built for the platform its CPU implies, objects,
 *     preloads, kext bundles and static executables too
 *     (UnsafeHeader::forEachPlatformLoadCommand(): "no implicit platforms
 *     in static linker").
 */

#ifndef DYLD_TargetPolicy_h
#define DYLD_TargetPolicy_h

#include "Defines.h"

namespace mach_o {

VIS_HIDDEN extern const bool gImageValidateInitializers;
VIS_HIDDEN extern const bool gImageAssumeContentRebased;
VIS_HIDDEN extern const bool gHeaderAllowEmptyPlatform;
VIS_HIDDEN extern const bool gHeaderAddImplicitPlatform;

} // namespace mach_o

#endif /* DYLD_TargetPolicy_h */
