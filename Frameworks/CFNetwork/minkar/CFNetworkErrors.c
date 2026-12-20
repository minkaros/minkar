/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CFNetwork's error domain. Its text is the one CFNetwork's errors show
 * ("kCFErrorDomainCFNetwork error N"), as CFProxySupport.c already used.
 */

#include "CFNetworkErrors.h"

const CFStringRef kCFErrorDomainCFNetwork = CFSTR("kCFErrorDomainCFNetwork");
