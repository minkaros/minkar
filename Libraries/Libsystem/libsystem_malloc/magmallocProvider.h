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
 * libmalloc's dtrace probes (provider magmalloc), as dtrace -h would declare
 * them, all disabled: Minkar does not build the provider (its
 * magmallocProvider.d carries no license notice). The arguments are those
 * its callers pass (dtrace.h, magazine_*.c).
 */

#ifndef _MAGMALLOCPROVIDER_H
#define _MAGMALLOCPROVIDER_H

#define MAGMALLOC_ALLOCREGION(arg0, arg1, arg2, arg3)
#define MAGMALLOC_ALLOCREGION_ENABLED() (0)
#define MAGMALLOC_DEALLOCREGION(arg0, arg1, arg2)
#define MAGMALLOC_DEALLOCREGION_ENABLED() (0)
#define MAGMALLOC_DEPOTREGION(arg0, arg1, arg2, arg3, arg4)
#define MAGMALLOC_DEPOTREGION_ENABLED() (0)
#define MAGMALLOC_MADVFREEREGION(arg0, arg1, arg2, arg3)
#define MAGMALLOC_MADVFREEREGION_ENABLED() (0)
#define MAGMALLOC_MALLOCERRORBREAK()
#define MAGMALLOC_MALLOCERRORBREAK_ENABLED() (0)
#define MAGMALLOC_PRESSURERELIEFBEGIN(arg0, arg1, arg2)
#define MAGMALLOC_PRESSURERELIEFBEGIN_ENABLED() (0)
#define MAGMALLOC_PRESSURERELIEFEND(arg0, arg1, arg2, arg3)
#define MAGMALLOC_PRESSURERELIEFEND_ENABLED() (0)
#define MAGMALLOC_RECIRCREGION(arg0, arg1, arg2, arg3, arg4)
#define MAGMALLOC_RECIRCREGION_ENABLED() (0)
#define MAGMALLOC_REFRESHINDEX(arg0, arg1, arg2)
#define MAGMALLOC_REFRESHINDEX_ENABLED() (0)

#endif /* _MAGMALLOCPROVIDER_H */
