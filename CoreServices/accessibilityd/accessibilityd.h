/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What accessibilityd and accessibilityctl share: where the permission is
 * kept, and how a file of theirs is written. Minkar's own; not installed.
 *
 * Trusted.plist is a dictionary with one key, Applications: an array of
 * dictionaries, each the code granted the permission, with
 *   Requirement  its designated requirement, as text (what is checked);
 *   Identifier   its signing identifier (shown, not checked);
 *   Path         where it was when granted (shown, not checked).
 * Requests.plist is an array of the paths of the executables that asked the
 * user for the permission and do not have it.
 */

#ifndef _ACCESSIBILITYD_H_
#define _ACCESSIBILITYD_H_

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define ACCESSIBILITY_DB_DIR "/private/var/db/accessibility"
#define ACCESSIBILITY_TRUSTED_FILE ACCESSIBILITY_DB_DIR "/Trusted.plist"
#define ACCESSIBILITY_REQUESTS_FILE ACCESSIBILITY_DB_DIR "/Requests.plist"
#define ACCESSIBILITY_KEY_APPLICATIONS "Applications"
#define ACCESSIBILITY_KEY_REQUIREMENT "Requirement"
#define ACCESSIBILITY_KEY_IDENTIFIER "Identifier"
#define ACCESSIBILITY_KEY_PATH "Path"
#define ACCESSIBILITY_MAX_FILE (1024 * 1024)
#define ACCESSIBILITY_MAX_REQUESTS 64

/* The directory, root's and 0700, made when missing; 0 or -1. */
static inline int accessibility_make_dir(void) {
    struct stat st;

    if (mkdir(ACCESSIBILITY_DB_DIR, 0700) != 0 && errno != EEXIST)
        return -1;
    if (lstat(ACCESSIBILITY_DB_DIR, &st) != 0 || !S_ISDIR(st.st_mode))
        return -1;
    if (st.st_uid != 0 && chown(ACCESSIBILITY_DB_DIR, 0, 0) != 0)
        return -1;
    if ((st.st_mode & 07777) != 0700 && chmod(ACCESSIBILITY_DB_DIR, 0700) != 0)
        return -1;
    return 0;
}

/* Replaces the file as a whole (a new file, root's and 0600, renamed over
   it): a reader sees the old one or the new one. 0 or -1. */
static inline int accessibility_write_file(const char *path, const void *bytes, size_t length) {
    char temporary[PATH_MAX];
    int fd;

    if (accessibility_make_dir() != 0)
        return -1;
    if (snprintf(temporary, sizeof(temporary), "%s.XXXXXX", path) >= (int)sizeof(temporary))
        return -1;
    fd = mkstemp(temporary);
    if (fd < 0)
        return -1;
    if (fchown(fd, 0, 0) != 0 || fchmod(fd, 0600) != 0 || write(fd, bytes, length) != (ssize_t)length ||
        fsync(fd) != 0) {
        close(fd);
        unlink(temporary);
        return -1;
    }
    close(fd);
    if (rename(temporary, path) != 0) {
        unlink(temporary);
        return -1;
    }
    return 0;
}

#endif
