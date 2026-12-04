/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * searchp: tries a file name in each directory of a colon-separated list.
 *
 * For each directory (an empty element is the current directory) the full
 * name "dir/file" is written to buf and passed to fn; the search stops at
 * the first call that returns 0, and searchp returns 0 with buf holding
 * that name. A file name with a slash in it is tried as it is, alone.
 * Returns -1, with errno from the last attempt, when no name was accepted.
 */

#include <errno.h>

#include "config.h"

int
searchp(const char *list, const char *file, char *buf, size_t size,
    int (*fn)(const char *, void *), void *arg)
{
	const char *dir, *end;
	size_t dlen;
	int n;

	if (strchr(file, '/') != NULL || list == NULL) {
		if ((size_t)snprintf(buf, size, "%s", file) >= size) {
			errno = ENAMETOOLONG;
			return -1;
		}
		return fn(buf, arg) == 0 ? 0 : -1;
	}

	errno = ENOENT;
	for (dir = list;; dir = end + 1) {
		end = strchr(dir, ':');
		dlen = end != NULL ? (size_t)(end - dir) : strlen(dir);
		if (dlen == 0)
			n = snprintf(buf, size, "%s", file);
		else if (dir[dlen - 1] == '/')
			n = snprintf(buf, size, "%.*s%s", (int)dlen, dir, file);
		else
			n = snprintf(buf, size, "%.*s/%s", (int)dlen, dir, file);
		if (n >= 0 && (size_t)n < size) {
			if (fn(buf, arg) == 0)
				return 0;
		} else {
			errno = ENAMETOOLONG;
		}
		if (end == NULL)
			return -1;
	}
}
