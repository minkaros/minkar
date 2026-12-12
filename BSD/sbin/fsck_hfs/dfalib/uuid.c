/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Finding a volume's external journal (SVerify1.c, IsJournalEmpty).
 *
 * A journaled HFS Plus volume whose journal is on another device keeps,
 * in its journal info block, the UUID of that device as a string
 * (ext_jnl_uuid): newfs_hfs copies it from the journal partition's
 * IOMedia "UUID" property. Here the IOMedia with that UUID is looked up
 * and its raw device opened for reading; fsck_hfs only reads the journal.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <unistd.h>
#include <util.h>
#include <uuid/uuid.h>

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOBSD.h>
#include <IOKit/storage/IOMedia.h>

int OpenDeviceByUUID(void *uuidp, char **nameptr);

/* From fsck_hfs.h: debug is set by -d; plog writes to the log and stdout. */
extern char debug;
void plog(const char *fmt, ...);

/* The BSD name ("disk2s1") of the IOMedia whose UUID is uuid, or 0. */
static int
media_bsd_name(const char *uuid, char *name, size_t len)
{
	io_iterator_t iter;
	io_service_t media;
	int found = 0;

	if (IOServiceGetMatchingServices(kIOMasterPortDefault,
	    IOServiceMatching(kIOMediaClass), &iter) != KERN_SUCCESS)
		return 0;

	while (!found && (media = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
		CFTypeRef u, b;
		char str[sizeof(uuid_string_t)];

		u = IORegistryEntryCreateCFProperty(media,
		    CFSTR(kIOMediaUUIDKey), kCFAllocatorDefault, 0);
		if (u != NULL && CFGetTypeID(u) == CFStringGetTypeID() &&
		    CFStringGetCString(u, str, sizeof(str), kCFStringEncodingUTF8) &&
		    strcasecmp(str, uuid) == 0) {
			b = IORegistryEntryCreateCFProperty(media,
			    CFSTR(kIOBSDNameKey), kCFAllocatorDefault, 0);
			if (b != NULL && CFGetTypeID(b) == CFStringGetTypeID() &&
			    CFStringGetCString(b, name, len, kCFStringEncodingUTF8))
				found = 1;
			if (b != NULL)
				CFRelease(b);
		}
		if (u != NULL)
			CFRelease(u);
		IOObjectRelease(media);
	}
	IOObjectRelease(iter);
	return found;
}

/*
 * Opens, read-only, the raw device of the media whose UUID is the
 * string at uuidp. Returns the descriptor, or -1. If nameptr is not
 * NULL and the device opens, *nameptr gets its path, which the caller
 * frees.
 */
int
OpenDeviceByUUID(void *uuidp, char **nameptr)
{
	char uuid[sizeof(uuid_string_t)];
	char name[64];
	char *path = NULL;
	int fd;

	/* The field holds 36 characters and need not be terminated. */
	memcpy(uuid, uuidp, sizeof(uuid) - 1);
	uuid[sizeof(uuid) - 1] = '\0';
	if (uuid[0] == '\0' || !media_bsd_name(uuid, name, sizeof(name))) {
		errno = ENOENT;
		return -1;
	}
	if (debug)
		plog("external journal device name = `%s'\n", name);

	/*
	 * The partition named, not its whole disk: with OPENDEV_PART,
	 * opendev(3) opens the raw partition, the one for the entire disk
	 * (disk5s2 becomes /dev/rdisk5), where the journal's offset, which
	 * is relative to its own partition, finds no journal. Without it,
	 * opendev opens /dev/r<name>.
	 */
	fd = opendev(name, O_RDONLY, 0, &path);
	if (fd == -1)
		return -1;

	if (nameptr != NULL) {
		*nameptr = strdup(path);
		if (*nameptr == NULL) {
			close(fd);
			return -1;
		}
	}
	return fd;
}
