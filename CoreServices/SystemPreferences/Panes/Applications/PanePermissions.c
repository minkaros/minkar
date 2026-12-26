/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The user's decisions about notifications and the microphone, asked of
 * permissionsd (ADR 0010; CoreServices/permissionsd/Permissions.h), which
 * answers only System Preferences and root. In C: XPC's objects are
 * libxpc's, not Objective-C objects ARC could manage.
 */
#include <CoreFoundation/CoreFoundation.h>
#include "Permissions.h"

#define HIDDEN __attribute__((visibility("hidden")))

HIDDEN CFDictionaryRef _PPCopyPermissions(void);
HIDDEN int _PPSetPermission(const char *service, CFStringRef requirement, int64_t pid, int64_t pidversion, int state);

/* {"notifications": [entry...], "microphone": [entry...]}, or NULL. */
HIDDEN CFDictionaryRef _PPCopyPermissions(void)
{
    size_t length = 0;
    void *bytes = permission_copy_list(&length);
    CFDataRef data;
    CFPropertyListRef list = NULL;

    if (bytes == NULL)
        return NULL;
    data = CFDataCreate(NULL, bytes, (CFIndex)length);
    free(bytes);
    if (data != NULL) {
        list = CFPropertyListCreateWithData(NULL, data, kCFPropertyListImmutable, NULL, NULL);
        CFRelease(data);
    }
    if (list != NULL && CFGetTypeID(list) != CFDictionaryGetTypeID()) {
        CFRelease(list);
        list = NULL;
    }
    return list;
}

/* 0 when permissionsd changed it. */
HIDDEN int _PPSetPermission(const char *service, CFStringRef requirement, int64_t pid, int64_t pidversion, int state)
{
    char text[8192];

    if (requirement == NULL)
        return (int)permission_set(service, NULL, pid, pidversion, state);
    if (!CFStringGetCString(requirement, text, sizeof(text), kCFStringEncodingUTF8))
        return PERMISSION_ERR_INVALID;
    return (int)permission_set(service, text, pid, pidversion, state);
}
