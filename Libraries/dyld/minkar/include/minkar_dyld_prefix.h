/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Included before every source of Minkar's build of dyld-1378.
 *
 * The platform names dyld uses that xnu-12377's <mach-o/loader.h> spells
 * differently (the same numbers: visionOS is xrOS, Mac Catalyst was
 * iOSMac) or lacks (no platform, 0, free-standing firmware, 13, and
 * sepOS, 14, the numbers before the ones dyld's mach_o/Platform.cpp
 * defines itself), the
 * tool number of LLVM's linker and the n_desc bit of a cold function
 * (both as LLVM's BinaryFormat/MachO.h has them), and the availability
 * annotation dyld's headers carry for a platform the SDK does not know.
 */
#ifndef _MINKAR_DYLD_PREFIX_H_
#define _MINKAR_DYLD_PREFIX_H_

#include <mach-o/loader.h>

#if !defined(PLATFORM_IOSMAC) && defined(PLATFORM_MACCATALYST)
#define PLATFORM_IOSMAC			PLATFORM_MACCATALYST
#endif
#if !defined(PLATFORM_VISIONOS) && defined(PLATFORM_XROS)
#define PLATFORM_VISIONOS		PLATFORM_XROS
#endif
#if !defined(PLATFORM_VISIONOSSIMULATOR) && defined(PLATFORM_XROSSIMULATOR)
#define PLATFORM_VISIONOSSIMULATOR	PLATFORM_XROSSIMULATOR
#endif

#ifndef PLATFORM_UNKNOWN
#define PLATFORM_UNKNOWN		0
#endif
#ifndef PLATFORM_FIRMWARE
#define PLATFORM_FIRMWARE		13
#endif
#ifndef PLATFORM_SEPOS
#define PLATFORM_SEPOS			14
#endif
#ifndef TOOL_LLD
#define TOOL_LLD			4
#endif
#ifndef N_COLD_FUNC
#define N_COLD_FUNC			0x0400
#endif

#ifndef DYLD_EXCLAVEKIT_UNAVAILABLE
#define DYLD_EXCLAVEKIT_UNAVAILABLE
#endif

#endif /* _MINKAR_DYLD_PREFIX_H_ */
