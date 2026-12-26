/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The default handlers the user chose, by URL scheme and by content type,
 * in the user's preferences (domain org.minkar.LaunchServices, key
 * LSHandlers): an array of dictionaries, each with the scheme
 * (LSHandlerURLScheme) or the type (LSHandlerContentType) and the
 * application's bundle identifier (LSHandlerRoleAll). Minkar's own; not
 * installed.
 *
 * Shared by LSOpen.c, which reads the choices and writes those the system
 * does not ask about, and by the Default Application Agent
 * (CoreServices/launchservicesd/DefaultAppAgent), the only one that writes
 * the web browser's (http, https, HTML) after asking the user: for those,
 * LSSetDefaultHandlerForURLScheme and LSSetDefaultRoleHandlerForContentType
 * send the request to the agent instead (LSOpen.c).
 */

#ifndef LS_HANDLER_STORE_H
#define LS_HANDLER_STORE_H

#include <CoreFoundation/CoreFoundation.h>

#define kLSHandlerStoreDomain		CFSTR("org.minkar.LaunchServices")
#define kLSHandlerStoreKey		CFSTR("LSHandlers")
#define kLSHandlerStoreSchemeKey	CFSTR("LSHandlerURLScheme")
#define kLSHandlerStoreTypeKey		CFSTR("LSHandlerContentType")
#define kLSHandlerStoreRoleAllKey	CFSTR("LSHandlerRoleAll")

static inline Boolean
LSHandlerStoreMatches(CFDictionaryRef handler, CFStringRef kindKey, CFStringRef value)
{
	CFStringRef have = (CFStringRef)CFDictionaryGetValue(handler, kindKey);

	return have != NULL && CFGetTypeID(have) == CFStringGetTypeID() &&
	    CFStringCompare(have, value, kCFCompareCaseInsensitive) == kCFCompareEqualTo;
}

/* The bundle identifier the user chose, retained, or NULL. The store is
   read again first: other processes (the agent, System Preferences) write
   it, and a long-lived process must not answer with an old choice. */
static inline CFStringRef
LSHandlerStoreCopy(CFStringRef kindKey, CFStringRef value)
{
	CFPropertyListRef handlers;
	CFStringRef found = NULL;

	(void)CFPreferencesAppSynchronize(kLSHandlerStoreDomain);
	handlers = CFPreferencesCopyAppValue(kLSHandlerStoreKey, kLSHandlerStoreDomain);

	if (value != NULL && handlers != NULL && CFGetTypeID(handlers) == CFArrayGetTypeID()) {
		for (CFIndex i = 0, n = CFArrayGetCount((CFArrayRef)handlers); i < n && found == NULL; i++) {
			CFDictionaryRef handler = (CFDictionaryRef)CFArrayGetValueAtIndex((CFArrayRef)handlers, i);
			CFStringRef id;
			if (CFGetTypeID(handler) != CFDictionaryGetTypeID() ||
			    !LSHandlerStoreMatches(handler, kindKey, value))
				continue;
			id = (CFStringRef)CFDictionaryGetValue(handler, kLSHandlerStoreRoleAllKey);
			if (id != NULL && CFGetTypeID(id) == CFStringGetTypeID())
				found = (CFStringRef)CFRetain(id);
		}
	}
	if (handlers != NULL)
		CFRelease(handlers);
	return found;
}

/* The choice written (any earlier one for the same scheme or type
   replaced) and saved: 0, or -1 when it could not be saved. The store is
   read again first, so the array written back keeps what other processes
   saved since this one last read it. */
static inline int
LSHandlerStoreSet(CFStringRef kindKey, CFStringRef value, CFStringRef bundleID)
{
	CFPropertyListRef old;
	CFMutableArrayRef handlers;

	if (value == NULL || bundleID == NULL)
		return -1;
	(void)CFPreferencesAppSynchronize(kLSHandlerStoreDomain);
	old = CFPreferencesCopyAppValue(kLSHandlerStoreKey, kLSHandlerStoreDomain);
	handlers = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	if (old != NULL && CFGetTypeID(old) == CFArrayGetTypeID())
		for (CFIndex i = 0, n = CFArrayGetCount((CFArrayRef)old); i < n; i++) {
			CFDictionaryRef handler = (CFDictionaryRef)CFArrayGetValueAtIndex((CFArrayRef)old, i);
			if (CFGetTypeID(handler) == CFDictionaryGetTypeID() &&
			    LSHandlerStoreMatches(handler, kindKey, value))
				continue;
			CFArrayAppendValue(handlers, handler);
		}
	if (old != NULL)
		CFRelease(old);
	const void *keys[] = { kindKey, kLSHandlerStoreRoleAllKey };
	const void *values[] = { value, bundleID };
	CFDictionaryRef handler = CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks,
	    &kCFTypeDictionaryValueCallBacks);
	CFArrayAppendValue(handlers, handler);
	CFRelease(handler);
	CFPreferencesSetAppValue(kLSHandlerStoreKey, handlers, kLSHandlerStoreDomain);
	CFRelease(handlers);
	return CFPreferencesAppSynchronize(kLSHandlerStoreDomain) ? 0 : -1;
}

#endif
