/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * libcharset: /usr/lib/libcharset.1.dylib, which programs built with GNU
 * libiconv's tools link next to libiconv. Its public interface, from GNU
 * libcharset's documentation: locale_charset() names the character
 * encoding of the current locale (LC_CTYPE) in the spelling iconv_open()
 * accepts; libcharset_set_relocation_prefix() is for relocatable
 * installations and has nothing to relocate here.
 */

#include <langinfo.h>
#include <string.h>

const char *
locale_charset(void)
{
	const char *codeset = nl_langinfo(CODESET);

	/* The documented fallbacks: never NULL nor empty. The C and POSIX
	 * locales are ASCII. */
	if (codeset == NULL || codeset[0] == '\0')
		return "ASCII";
	if (strcmp(codeset, "US-ASCII") == 0)
		return "ASCII";
	return codeset;
}

void
libcharset_set_relocation_prefix(const char *orig_prefix, const char *curr_prefix)
{
	(void)orig_prefix;
	(void)curr_prefix;
}
