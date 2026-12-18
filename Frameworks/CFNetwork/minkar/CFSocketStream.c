/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The SSL settings keys (see CFSocketStream.h).
 */

#include "CFSocketStream.h"

#define KEY(name) const CFStringRef name = CFSTR(#name)
KEY(kCFStreamSSLLevel);
KEY(kCFStreamSSLAllowsExpiredCertificates);
KEY(kCFStreamSSLAllowsExpiredRoots);
KEY(kCFStreamSSLAllowsAnyRoot);
KEY(kCFStreamSSLValidatesCertificateChain);
KEY(kCFStreamSSLPeerName);
KEY(kCFStreamSSLCertificates);
KEY(kCFStreamSSLIsServer);
