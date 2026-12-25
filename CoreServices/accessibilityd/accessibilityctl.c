/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * accessibilityctl: grants and withdraws the accessibility permission
 * (accessibilityd.c), for the administrator and the tests. Root only; the
 * window that asks the user belongs to the system's settings.
 *
 *   accessibilityctl grant PATH     the code at PATH (an app bundle or an
 *                                   executable), by its designated
 *                                   requirement; unsigned code is refused
 *   accessibilityctl revoke PATH    the same code, or every entry with the
 *                                   identifier PATH when PATH is not a file
 *   accessibilityctl reset          nothing is trusted
 *   accessibilityctl list           what is trusted
 *   accessibilityctl requests       who asked and is not trusted
 */

#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>
#include <mach/mach.h>
#include <servers/bootstrap.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "AXWire.h"
#include "accessibilityd.h"

static void usage(void) {
    fprintf(stderr, "usage: accessibilityctl grant PATH | revoke PATH|IDENTIFIER | reset | list | requests\n");
    exit(64);
}

static char *copyCString(CFStringRef s) {
    CFIndex size;
    char *bytes;

    if (s == NULL || CFGetTypeID(s) != CFStringGetTypeID())
        return strdup("");
    size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(s), kCFStringEncodingUTF8) + 1;
    bytes = malloc((size_t)size);
    if (bytes == NULL || !CFStringGetCString(s, bytes, size, kCFStringEncodingUTF8)) {
        free(bytes);
        return strdup("");
    }
    return bytes;
}

static CFPropertyListRef readPlist(const char *path) {
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)path, (CFIndex)strlen(path), false);
    CFReadStreamRef stream = CFReadStreamCreateWithFile(NULL, url);
    CFPropertyListRef list = NULL;

    CFRelease(url);
    if (stream != NULL && CFReadStreamOpen(stream)) {
        list = CFPropertyListCreateWithStream(NULL, stream, 0, kCFPropertyListImmutable, NULL, NULL);
        CFReadStreamClose(stream);
    }
    if (stream != NULL)
        CFRelease(stream);
    return list;
}

/* The granted entries, as a mutable copy. */
static CFMutableArrayRef readApplications(void) {
    CFPropertyListRef list = readPlist(ACCESSIBILITY_TRUSTED_FILE);
    CFArrayRef apps = NULL;
    CFMutableArrayRef result = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);

    if (list != NULL && CFGetTypeID(list) == CFDictionaryGetTypeID())
        apps = CFDictionaryGetValue(list, CFSTR(ACCESSIBILITY_KEY_APPLICATIONS));
    if (apps != NULL && CFGetTypeID(apps) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(apps); i++) {
            CFTypeRef entry = CFArrayGetValueAtIndex(apps, i);
            if (CFGetTypeID(entry) == CFDictionaryGetTypeID())
                CFArrayAppendValue(result, entry);
        }
    if (list != NULL)
        CFRelease(list);
    return result;
}

/* Tells accessibilityd the list changed (it would also see it at its next
   request). */
static void tellService(void) {
    mach_port_t service = MACH_PORT_NULL;
    axw_msg_t m;

    if (bootstrap_look_up(bootstrap_port, AXW_SERVICE_NAME, &service) != KERN_SUCCESS)
        return;
    axw_msg_init(&m, AXW_OP_RELOAD, service, MACH_MSG_TYPE_COPY_SEND, MACH_PORT_NULL, 0, MACH_PORT_NULL, 0, NULL,
                 0, 0);
    axw_send(&m, 1000);
    mach_port_deallocate(mach_task_self(), service);
}

static int writeApplications(CFArrayRef apps) {
    const void *key = CFSTR(ACCESSIBILITY_KEY_APPLICATIONS), *value = apps;
    CFDictionaryRef list = CFDictionaryCreate(NULL, &key, &value, 1, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
    CFDataRef data = CFPropertyListCreateData(NULL, list, kCFPropertyListXMLFormat_v1_0, 0, NULL);
    int result;

    CFRelease(list);
    if (data == NULL) {
        fprintf(stderr, "accessibilityctl: cannot encode the list\n");
        return 1;
    }
    result = accessibility_write_file(ACCESSIBILITY_TRUSTED_FILE, CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
    CFRelease(data);
    if (result != 0) {
        perror("accessibilityctl: " ACCESSIBILITY_TRUSTED_FILE);
        return 1;
    }
    tellService();
    return 0;
}

/* The designated requirement and identifier of the signed code at path;
   false (and why, on stderr) when it is unsigned or its signature is not
   valid. */
static bool requirementOf(const char *path, CFStringRef *requirementText, CFStringRef *identifier) {
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)path, (CFIndex)strlen(path), false);
    SecStaticCodeRef code = NULL;
    SecRequirementRef requirement = NULL;
    CFDictionaryRef info = NULL;
    OSStatus status;
    bool ok = false;

    *requirementText = NULL;
    *identifier = NULL;
    status = SecStaticCodeCreateWithPath(url, kSecCSDefaultFlags, &code);
    CFRelease(url);
    if (status != errSecSuccess) {
        fprintf(stderr, "accessibilityctl: %s: not code (%d)\n", path, (int)status);
        return false;
    }
    status = SecStaticCodeCheckValidity(code, kSecCSDefaultFlags, NULL);
    if (status != errSecSuccess)
        fprintf(stderr, "accessibilityctl: %s: unsigned, or its signature is not valid (%d)\n", path, (int)status);
    else if ((status = SecCodeCopyDesignatedRequirement(code, kSecCSDefaultFlags, &requirement)) != errSecSuccess)
        fprintf(stderr, "accessibilityctl: %s: no designated requirement (%d)\n", path, (int)status);
    else if ((status = SecRequirementCopyString(requirement, kSecCSDefaultFlags, requirementText)) != errSecSuccess)
        fprintf(stderr, "accessibilityctl: %s: the requirement cannot be written (%d)\n", path, (int)status);
    else {
        ok = true;
        if (SecCodeCopySigningInformation(code, kSecCSDefaultFlags, &info) == errSecSuccess && info != NULL) {
            CFStringRef id = CFDictionaryGetValue(info, kSecCodeInfoIdentifier);
            if (id != NULL && CFGetTypeID(id) == CFStringGetTypeID())
                *identifier = CFRetain(id);
            CFRelease(info);
        }
    }
    if (requirement != NULL)
        CFRelease(requirement);
    CFRelease(code);
    return ok;
}

static void removeMatching(CFMutableArrayRef apps, CFStringRef key, CFStringRef value) {
    for (CFIndex i = CFArrayGetCount(apps) - 1; i >= 0; i--) {
        CFTypeRef own = CFDictionaryGetValue(CFArrayGetValueAtIndex(apps, i), key);
        if (value != NULL && own != NULL && CFEqual(own, value))
            CFArrayRemoveValueAtIndex(apps, i);
    }
}

static int grant(const char *path) {
    CFStringRef requirement, identifier, pathString;
    CFMutableArrayRef apps;
    CFMutableDictionaryRef entry;
    char *text;
    int result;

    if (!requirementOf(path, &requirement, &identifier))
        return 1;
    apps = readApplications();
    removeMatching(apps, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT), requirement);
    entry = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(entry, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT), requirement);
    if (identifier != NULL)
        CFDictionarySetValue(entry, CFSTR(ACCESSIBILITY_KEY_IDENTIFIER), identifier);
    pathString = CFStringCreateWithFileSystemRepresentation(NULL, path);
    if (pathString != NULL) {
        CFDictionarySetValue(entry, CFSTR(ACCESSIBILITY_KEY_PATH), pathString);
        CFRelease(pathString);
    }
    CFArrayAppendValue(apps, entry);
    CFRelease(entry);
    result = writeApplications(apps);
    if (result == 0) {
        text = copyCString(requirement);
        printf("granted: %s (%s)\n", path, text);
        free(text);
    }
    CFRelease(apps);
    CFRelease(requirement);
    if (identifier != NULL)
        CFRelease(identifier);
    return result;
}

static int revokeEntry(const char *what) {
    CFMutableArrayRef apps = readApplications();
    CFIndex before = CFArrayGetCount(apps);
    CFStringRef requirement = NULL, identifier = NULL;
    int result;

    if (access(what, F_OK) == 0) {
        if (!requirementOf(what, &requirement, &identifier)) {
            CFRelease(apps);
            return 1;
        }
        removeMatching(apps, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT), requirement);
    } else {
        identifier = CFStringCreateWithCString(NULL, what, kCFStringEncodingUTF8);
        removeMatching(apps, CFSTR(ACCESSIBILITY_KEY_IDENTIFIER), identifier);
    }
    if (CFArrayGetCount(apps) == before) {
        fprintf(stderr, "accessibilityctl: %s: not trusted\n", what);
        result = 1;
    } else if ((result = writeApplications(apps)) == 0)
        printf("revoked: %s\n", what);
    CFRelease(apps);
    if (requirement != NULL)
        CFRelease(requirement);
    if (identifier != NULL)
        CFRelease(identifier);
    return result;
}

static int list(void) {
    CFMutableArrayRef apps = readApplications();

    for (CFIndex i = 0; i < CFArrayGetCount(apps); i++) {
        CFDictionaryRef entry = CFArrayGetValueAtIndex(apps, i);
        char *identifier = copyCString(CFDictionaryGetValue(entry, CFSTR(ACCESSIBILITY_KEY_IDENTIFIER)));
        char *path = copyCString(CFDictionaryGetValue(entry, CFSTR(ACCESSIBILITY_KEY_PATH)));
        char *requirement = copyCString(CFDictionaryGetValue(entry, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT)));
        printf("%s\t%s\t%s\n", identifier, path, requirement);
        free(identifier);
        free(path);
        free(requirement);
    }
    CFRelease(apps);
    return 0;
}

static int requests(void) {
    CFPropertyListRef list = readPlist(ACCESSIBILITY_REQUESTS_FILE);

    if (list != NULL && CFGetTypeID(list) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
            char *path = copyCString(CFArrayGetValueAtIndex(list, i));
            printf("%s\n", path);
            free(path);
        }
    if (list != NULL)
        CFRelease(list);
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2)
        usage();
    if (geteuid() != 0) {
        fprintf(stderr, "accessibilityctl: only root may change or read the accessibility permission\n");
        return 77;
    }
    if (strcmp(argv[1], "grant") == 0 && argc == 3)
        return grant(argv[2]);
    if (strcmp(argv[1], "revoke") == 0 && argc == 3)
        return revokeEntry(argv[2]);
    if (strcmp(argv[1], "reset") == 0 && argc == 2) {
        CFArrayRef empty = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
        int result = writeApplications(empty);
        CFRelease(empty);
        if (result == 0)
            unlink(ACCESSIBILITY_REQUESTS_FILE);
        return result;
    }
    if (strcmp(argv[1], "list") == 0 && argc == 2)
        return list();
    if (strcmp(argv[1], "requests") == 0 && argc == 2)
        return requests();
    usage();
    return 64;
}
