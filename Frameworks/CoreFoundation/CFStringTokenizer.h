/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CFStringTokenizer. Only the language guess is provided so far; the
 * tokenizer type and its functions are not.
 */

#if !defined(__COREFOUNDATION_CFSTRINGTOKENIZER__)
#define __COREFOUNDATION_CFSTRINGTOKENIZER__ 1

#include <CoreFoundation/CFBase.h>
#include <CoreFoundation/CFString.h>

CF_EXTERN_C_BEGIN

/* The language a range of a string is most likely in, as a BCP 47 code
   ("en", "ja", "zh-Hans"), or NULL when it cannot tell. */
CF_EXPORT CFStringRef CFStringTokenizerCopyBestStringLanguage(CFStringRef string, CFRange range);

CF_EXTERN_C_END

#endif
