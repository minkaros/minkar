/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <CodeSignature/Entitlements.h>: the entitlement names Darwin 25's xnu
 * checks by constant. Not published; Minkar's own, clean room (ADR 0003,
 * decision 5). The constants are those that bsd/kern/kern_exec.c and
 * bsd/net/necp_client.c of xnu-12377.121.6 use, passed where an
 * entitlement's name (const char *) is expected; their values are the
 * browser engine entitlements' names as the platform's public developer
 * documentation lists them (BrowserEngineKit): host, rendering (the GPU
 * process), networking and web content.
 */
#ifndef _MINKAR_CODESIGNATURE_ENTITLEMENTS_H_
#define _MINKAR_CODESIGNATURE_ENTITLEMENTS_H_

#define kCSWebBrowserHostEntitlement       "com.apple.developer.web-browser-engine.host"
#define kCSWebBrowserGPUEntitlement        "com.apple.developer.web-browser-engine.rendering"
#define kCSWebBrowserNetworkEntitlement    "com.apple.developer.web-browser-engine.networking"
#define kCSWebBrowserWebContentEntitlement "com.apple.developer.web-browser-engine.webcontent"

#endif /* _MINKAR_CODESIGNATURE_ENTITLEMENTS_H_ */
