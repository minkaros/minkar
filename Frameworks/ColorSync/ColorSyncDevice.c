/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A display's UUID, from what the window server knows of it, which
 * CoreGraphics gives: the vendor, product and serial numbers of its EDID
 * (CGDisplayVendorNumber, CGDisplayModelNumber, CGDisplaySerialNumber),
 * or, for a display without an EDID, its unit number
 * (CGDisplayUnitNumber). The name made of them is the window server's
 * persistent key for the display ("edid:vendor:product:serial", or
 * "unit:n"; WSDisplay.m's persistentKey, which keeps a display's
 * arrangement), so the UUID stays the same across calls and restarts
 * while the display does, and two displays of the same model differ when
 * their EDIDs give serial numbers.
 *
 * The UUID is a name-based one of RFC 4122, section 4.3, version 5 (SHA-1)
 * of that name in a namespace of Minkar's own. No binary compares a
 * display's UUID with a value of its own (an app keeps the UUID it was
 * given), so the namespace is not interface: it is chosen here.
 */

#include <ColorSync/ColorSyncDevice.h>
#include <CommonCrypto/CommonDigest.h>
#include <stdio.h>
#include <string.h>

/* Minkar's namespace for display names (a random UUID, 18 Dec 2026). */
static const uint8_t kDisplayNamespace[16] = {
	0x7f, 0x24, 0x85, 0xc1, 0x2a, 0x19, 0x46, 0xc8,
	0x8c, 0x79, 0x1a, 0x4d, 0xe9, 0x90, 0x68, 0xc9,
};

/* IODisplay's vendor for a display without an EDID ('unkn'). */
#define kUnknownVendor	0x756e6b6eu
/* What CoreGraphics answers for a display it does not know. */
#define kNoNumber	0xFFFFFFFFu

static int
online(CGDirectDisplayID display)
{
	CGDirectDisplayID displays[32];
	uint32_t count = 0;

	if (display == kCGNullDirectDisplay ||
	    CGGetOnlineDisplayList(32, displays, &count) != kCGErrorSuccess)
		return 0;
	for (uint32_t i = 0; i < count; i++)
		if (displays[i] == display)
			return 1;
	return 0;
}

/* The window server's persistent key for the display. */
static int
displayName(CGDirectDisplayID display, char *name, size_t size)
{
	uint32_t vendor = CGDisplayVendorNumber(display);
	uint32_t model = CGDisplayModelNumber(display);
	uint32_t serial = CGDisplaySerialNumber(display);

	if (vendor == kNoNumber && model == kNoNumber)
		return 0;
	if ((vendor != 0 || model != 0) && vendor != kUnknownVendor)
		snprintf(name, size, "edid:%x:%x:%x", vendor, model, serial);
	else
		snprintf(name, size, "unit:%u", CGDisplayUnitNumber(display));
	return 1;
}

CFUUIDRef
CGDisplayCreateUUIDFromDisplayID(uint32_t displayID)
{
	char name[64];
	uint8_t digest[CC_SHA1_DIGEST_LENGTH];
	CC_SHA1_CTX sha;

	if (!online(displayID) || !displayName(displayID, name, sizeof(name)))
		return NULL;
	CC_SHA1_Init(&sha);
	CC_SHA1_Update(&sha, kDisplayNamespace, sizeof(kDisplayNamespace));
	CC_SHA1_Update(&sha, name, (CC_LONG)strlen(name));
	CC_SHA1_Final(digest, &sha);
	/* RFC 4122, 4.3: version 5 in the top bits of time_hi_and_version,
	   the variant 10 in clock_seq_hi_and_reserved. */
	digest[6] = (uint8_t)((digest[6] & 0x0f) | 0x50);
	digest[8] = (uint8_t)((digest[8] & 0x3f) | 0x80);
	return CFUUIDCreateWithBytes(kCFAllocatorDefault,
	    digest[0], digest[1], digest[2], digest[3], digest[4], digest[5],
	    digest[6], digest[7], digest[8], digest[9], digest[10], digest[11],
	    digest[12], digest[13], digest[14], digest[15]);
}

CGDirectDisplayID
CGDisplayGetDisplayIDFromUUID(CFUUIDRef uuid)
{
	CGDirectDisplayID displays[32];
	uint32_t count = 0;

	if (uuid == NULL || CGGetOnlineDisplayList(32, displays, &count) != kCGErrorSuccess)
		return kCGNullDirectDisplay;
	for (uint32_t i = 0; i < count; i++) {
		CFUUIDRef own = CGDisplayCreateUUIDFromDisplayID(displays[i]);
		int same = own != NULL && CFEqual(own, uuid);
		if (own != NULL)
			CFRelease(own);
		if (same)
			return displays[i];
	}
	return kCGNullDirectDisplay;
}
