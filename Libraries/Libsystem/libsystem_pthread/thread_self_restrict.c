/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 *
 * The per-thread W^X switch libpthread's JIT write protection calls
 * (pthread_jit_write_protect_np and the rest). Darwin 25's published
 * <os/thread_self_restrict.h> is empty: these come from Minkar. The switch
 * exists on arm64's hardware only; on x86-64 there is none, so it is not
 * supported and switching does nothing, as there.
 */

#include <stdbool.h>

#define OS_THREAD_SELF_RESTRICT_HIDDEN __attribute__((visibility("hidden")))

OS_THREAD_SELF_RESTRICT_HIDDEN bool os_thread_self_restrict_rwx_is_supported(void);
OS_THREAD_SELF_RESTRICT_HIDDEN void os_thread_self_restrict_rwx_to_rx(void);
OS_THREAD_SELF_RESTRICT_HIDDEN void os_thread_self_restrict_rwx_to_rw(void);

bool
os_thread_self_restrict_rwx_is_supported(void)
{
	return false;
}

void
os_thread_self_restrict_rwx_to_rx(void)
{
}

void
os_thread_self_restrict_rwx_to_rw(void)
{
}
