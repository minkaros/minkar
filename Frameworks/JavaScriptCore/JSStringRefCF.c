/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JSStringRefCF.h's two functions, which WPE WebKit's JavaScriptCore does
 * not build (it has no CoreFoundation): a JavaScript string's UTF-16 code
 * units to and from a CFString's.
 */

#include <stdlib.h>
#include <CoreFoundation/CoreFoundation.h>
#include <JavaScriptCore/JSStringRef.h>
#include <JavaScriptCore/JSStringRefCF.h>

JSStringRef JSStringCreateWithCFString(CFStringRef string)
{
	CFIndex length = string ? CFStringGetLength(string) : 0;
	const UniChar *direct = length ? CFStringGetCharactersPtr(string) : NULL;
	JSStringRef result;
	UniChar *buffer;

	if (length == 0)
		return JSStringCreateWithCharacters(NULL, 0);
	if (direct != NULL)
		return JSStringCreateWithCharacters((const JSChar *)direct, (size_t)length);
	buffer = malloc((size_t)length * sizeof(UniChar));
	if (buffer == NULL)
		return JSStringCreateWithCharacters(NULL, 0);
	CFStringGetCharacters(string, CFRangeMake(0, length), buffer);
	result = JSStringCreateWithCharacters((const JSChar *)buffer, (size_t)length);
	free(buffer);
	return result;
}

CFStringRef JSStringCopyCFString(CFAllocatorRef allocator, JSStringRef string)
{
	if (string == NULL)
		return NULL;
	return CFStringCreateWithCharacters(allocator, (const UniChar *)JSStringGetCharactersPtr(string),
	    (CFIndex)JSStringGetLength(string));
}
