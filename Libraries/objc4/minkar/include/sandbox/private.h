/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * objc4-951 asks the sandbox with sandbox_check (objc-errors.mm: may it
 * write to syslog's socket?). Minkar's libsystem_sandbox declares it in
 * the public <sandbox.h>, which reaches the SDK only once Libsystem (built
 * after objc4) is installed: it is included from the source.
 */

#ifndef _MINKAR_OBJC4_SANDBOX_PRIVATE_H_
#define _MINKAR_OBJC4_SANDBOX_PRIVATE_H_

#include "../../../../Libsystem/libsystem_sandbox/sandbox.h"

#endif /* _MINKAR_OBJC4_SANDBOX_PRIVATE_H_ */
