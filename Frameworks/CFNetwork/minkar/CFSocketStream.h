/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The keys of a socket stream's SSL settings (a dictionary given as the
 * kCFStreamPropertySSLSettings property). Each value is the key's own
 * name, as the APSL CFNetwork's Stream/CFSocketStream.c declares them.
 * Minkar's socket streams do not do TLS yet: the keys only name the
 * settings.
 */

#ifndef __CFSOCKETSTREAM__
#define __CFSOCKETSTREAM__

#include <CoreFoundation/CoreFoundation.h>

CF_EXTERN_C_BEGIN

CF_EXPORT const CFStringRef kCFStreamSSLLevel;
CF_EXPORT const CFStringRef kCFStreamSSLAllowsExpiredCertificates;
CF_EXPORT const CFStringRef kCFStreamSSLAllowsExpiredRoots;
CF_EXPORT const CFStringRef kCFStreamSSLAllowsAnyRoot;
CF_EXPORT const CFStringRef kCFStreamSSLValidatesCertificateChain;
CF_EXPORT const CFStringRef kCFStreamSSLPeerName;
CF_EXPORT const CFStringRef kCFStreamSSLCertificates;
CF_EXPORT const CFStringRef kCFStreamSSLIsServer;

CF_EXTERN_C_END

#endif /* __CFSOCKETSTREAM__ */
