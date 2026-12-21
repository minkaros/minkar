/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#include "Security.h"
#include "SecInternal.h"
#include <stdio.h>

static const struct { OSStatus status; const char *message; } kMessages[] = {
    { errSecSuccess, "No error." },
    { errSecUnimplemented, "Function or operation not implemented." },
    { errSecIO, "I/O error." },
    { errSecParam, "One or more parameters passed to a function were not valid." },
    { errSecWrPerm, "Write permissions error." },
    { errSecAllocate, "Failed to allocate memory." },
    { errSecUserCanceled, "User canceled the operation." },
    { errSecNotAvailable, "No keychain is available." },
    { errSecAuthFailed, "The user name or passphrase you entered is not correct." },
    { errSecNoSuchKeychain, "The specified keychain could not be found." },
    { errSecDuplicateItem, "The specified item already exists in the keychain." },
    { errSecItemNotFound, "The specified item could not be found in the keychain." },
    { errSecInteractionNotAllowed, "User interaction is not allowed." },
    { errSecNoTrustSettings, "No trust settings were found." },
    { errSecDecode, "Unable to decode the provided data." },
    { errSecVerifyFailed, "A cryptographic verification failure has occurred." },
    { errSecUnknownFormat, "The item you are trying to import has an unknown format." },
    { errSecUnsupportedFormat, "The specified import or export format is not supported." },
    { errSecInvalidAlgorithm, "An invalid algorithm was encountered." },
    { errSecCSUnsigned, "The code object is not signed at all." },
    { errSecCSSignatureFailed, "Invalid signature (code or signature have been modified)." },
    { errSecCSReqFailed, "The code failed to satisfy one of the code requirements." },
    { errSecCSStaticCodeNotFound, "The code object could not be found." },
    { -60005, "The authorization was denied." },
    { -60006, "The authorization was canceled by the user." },
    { -60007, "The authorization required interaction, which was not allowed." },
};

CFStringRef SecCopyErrorMessageString(OSStatus status, void *reserved) {
    for (size_t i = 0; i < sizeof(kMessages) / sizeof(kMessages[0]); i++)
        if (kMessages[i].status == status)
            return CFStringCreateWithCString(NULL, kMessages[i].message, kCFStringEncodingUTF8);
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("OSStatus %d"), (int)status);
}

/* cssmPerror (SecBase.h; group cr/cyberduck-skim-swift, 19 Dec 2026):
   as perror(3), "how: message" (or the message alone) and a newline on
   the standard error, the message SecCopyErrorMessageString's for the
   code (a code it has no sentence for is given by its number). */
void cssmPerror(const char *how, CSSM_RETURN error) {
    CFStringRef message = SecCopyErrorMessageString((OSStatus)error, NULL);
    char text[512] = "";
    if (message != NULL) {
        CFStringGetCString(message, text, sizeof(text), kCFStringEncodingUTF8);
        CFRelease(message);
    }
    if (how != NULL && how[0] != '\0')
        fprintf(stderr, "%s: %s\n", how, text);
    else
        fprintf(stderr, "%s\n", text);
}

/* One CF class per type; the instance's finalizer is its own. */
CFTypeID _SecRegisterClassWithEquality(CFTypeID *storage, const char *name, void (*finalize)(CFTypeRef),
                                       Boolean (*equal)(CFTypeRef, CFTypeRef), CFHashCode (*hash)(CFTypeRef)) {
    if (*storage == 0) {
        CFRuntimeClass *cls = calloc(1, sizeof(CFRuntimeClass));
        cls->className = name;
        cls->finalize = finalize;
        cls->equal = equal;
        cls->hash = hash;
        *storage = _CFRuntimeRegisterClass(cls);
    }
    return *storage;
}

CFTypeID _SecRegisterClass(CFTypeID *storage, const char *name, void (*finalize)(CFTypeRef)) {
    return _SecRegisterClassWithEquality(storage, name, finalize, NULL, NULL);
}

void *_SecCreateInstance(CFTypeID type, size_t size) {
    return (void *)_CFRuntimeCreateInstance(NULL, type, (CFIndex)(size - sizeof(CFRuntimeBase)), NULL);
}
