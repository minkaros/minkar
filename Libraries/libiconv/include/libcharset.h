/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#ifndef _LIBCHARSET_H_
#define _LIBCHARSET_H_

#include <sys/cdefs.h>

__BEGIN_DECLS
/* The character encoding of the current locale, as iconv_open() names it. */
const char *locale_charset(void);
/* For relocatable installations; nothing to relocate on this system. */
void libcharset_set_relocation_prefix(const char *orig_prefix, const char *curr_prefix);
__END_DECLS

#endif /* !_LIBCHARSET_H_ */
