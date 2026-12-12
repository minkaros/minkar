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
 */

/*
 * The DTrace probes libnotify's sources call, as no-ops that are never
 * enabled. Minkar has no dtrace, so there is no provider definition to
 * generate a header from; one goes here with dtrace, if it comes.
 */

#ifndef _NOTIFY_PROBES_H_
#define _NOTIFY_PROBES_H_

#define NOTIFY_REGISTER_MACH_PORT(name, port, flags, token)	((void)0)
#define NOTIFY_REGISTER_MACH_PORT_ENABLED()			(0)
#define NOTIFY_POST(name)					((void)0)
#define NOTIFY_POST_ENABLED()					(0)
#define NOTIFY_CHECK(token, check)				((void)0)
#define NOTIFY_CHECK_ENABLED()					(0)
#define NOTIFY_DELIVER_START(name)				((void)0)
#define NOTIFY_DELIVER_START_ENABLED()				(0)
#define NOTIFY_DELIVER_END(name)				((void)0)
#define NOTIFY_DELIVER_END_ENABLED()				(0)

#endif /* _NOTIFY_PROBES_H_ */
