/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Included before every APSL code-signing source: availability macros
 * the sources use that the SDK does not define, and headers they expect
 * from their own prefix.
 */
#define __STDC_WANT_LIB_EXT1__ 1
#include <AvailabilityMacros.h>
#ifndef AVAILABLE_MAC_OS_X_VERSION_10_13_AND_LATER
#define AVAILABLE_MAC_OS_X_VERSION_10_13_AND_LATER
#endif
#ifndef AVAILABLE_MAC_OS_X_VERSION_10_14_AND_LATER
#define AVAILABLE_MAC_OS_X_VERSION_10_14_AND_LATER
#endif
#ifndef AVAILABLE_MAC_OS_X_VERSION_10_15_AND_LATER
#define AVAILABLE_MAC_OS_X_VERSION_10_15_AND_LATER
#endif
#include <Availability.h>
#include <os/availability.h>
#ifndef SPI_AVAILABLE
#define SPI_AVAILABLE(...)
#endif
#ifndef SPI_DEPRECATED
#define SPI_DEPRECATED(...)
#endif
#ifndef SPI_DEPRECATED_WITH_REPLACEMENT
#define SPI_DEPRECATED_WITH_REPLACEMENT(...)
#endif
#ifndef SPI_UNAVAILABLE
#define SPI_UNAVAILABLE(...)
#endif
#include <sys/param.h>
#include <libDER/libDER.h>
