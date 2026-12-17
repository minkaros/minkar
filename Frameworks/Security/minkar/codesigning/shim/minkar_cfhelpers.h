/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CoreFoundation helpers that APSL Security sources take from
 * SecCFWrappers.h, which Minkar does not build (it needs corecrypto).
 */
#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <Security/SecCertificate.h>

#define CFReleaseNull(cf) do { if (cf) { CFRelease(cf); (cf) = NULL; } } while (0)
#ifndef CFReleaseSafe
#define CFReleaseSafe(cf) do { if (cf) CFRelease(cf); } while (0)
#endif

static inline bool isBoolean(CFTypeRef cf) { return cf != NULL && CFGetTypeID(cf) == CFBooleanGetTypeID(); }

static inline CFMutableDictionaryRef CFDictionaryCreateMutableForCFTypes(CFAllocatorRef allocator)
{
	return CFDictionaryCreateMutable(allocator, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

static inline CFMutableArrayRef CFArrayCreateMutableForCFTypesWithCapacity(CFAllocatorRef allocator, CFIndex capacity)
{
	return CFArrayCreateMutable(allocator, capacity, &kCFTypeArrayCallBacks);
}
