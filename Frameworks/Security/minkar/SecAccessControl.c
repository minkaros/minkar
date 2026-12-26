/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Access control objects (SecAccessControl.h). One holds a protection and
 * constraint flags; the keychain keeps them with the item as a property
 * list and checks them when the item's secret is read (Keychain.c).
 *
 * SecAccessControlCreateWithFlags, as its documentation describes: the
 * protection is one of the kSecAttrAccessible values; on a bad protection
 * or flags it returns NULL and an error of the OSStatus domain with
 * errSecParam. Flags it does not know, or both kSecAccessControlOr and
 * kSecAccessControlAnd, are bad flags.
 */

#include "Security.h"
#include "SecInternal.h"
#include "KeychainItem.h"

struct __SecAccessControl {
    CFRuntimeBase base;
    CFStringRef protection;
    SecAccessControlCreateFlags flags;
};

static void accessControlFinalize(CFTypeRef cf) {
    struct __SecAccessControl *a = (struct __SecAccessControl *)cf;
    if (a->protection != NULL)
        CFRelease(a->protection);
}

SEC_TYPE(SecAccessControl, "SecAccessControl", accessControlFinalize)

static const SecAccessControlCreateFlags kKnownFlags =
    kSecAccessControlUserPresence | kSecAccessControlBiometryAny | kSecAccessControlBiometryCurrentSet |
    kSecAccessControlDevicePasscode | kSecAccessControlWatch | kSecAccessControlOr | kSecAccessControlAnd |
    kSecAccessControlPrivateKeyUsage | kSecAccessControlApplicationPassword;

/* What the user must do before the item is read. */
static const SecAccessControlCreateFlags kConstraintFlags =
    kSecAccessControlUserPresence | kSecAccessControlBiometryAny | kSecAccessControlBiometryCurrentSet |
    kSecAccessControlDevicePasscode | kSecAccessControlWatch | kSecAccessControlApplicationPassword;

Boolean _SecIsAccessibleValue(CFTypeRef value) {
    /* The kSecAttrAccessible values' strings: those Keychain.c defines and,
       for the ones it does not, the tree's Security under the APSL 2.0
       (OSX/sec/Security/SecItemConstants.c): Always "dk", Always this
       device only "dku", when a passcode is set this device only "akpu". */
    static const CFStringRef known[] = { CFSTR("ak"), CFSTR("aku"), CFSTR("ck"), CFSTR("cku"),
                                         CFSTR("dk"), CFSTR("dku"), CFSTR("akpu") };
    if (value == NULL || CFGetTypeID(value) != CFStringGetTypeID())
        return false;
    for (size_t i = 0; i < sizeof(known) / sizeof(known[0]); i++)
        if (CFEqual(value, known[i]))
            return true;
    return false;
}

static SecAccessControlRef create(CFStringRef protection, SecAccessControlCreateFlags flags) {
    struct __SecAccessControl *a = _SecCreateInstance(SecAccessControlGetTypeID(), sizeof(struct __SecAccessControl));
    if (a != NULL) {
        a->protection = CFStringCreateCopy(NULL, protection);
        a->flags = flags;
    }
    return a;
}

SecAccessControlRef SecAccessControlCreateWithFlags(CFAllocatorRef allocator, CFTypeRef protection,
                                                    SecAccessControlCreateFlags flags, CFErrorRef *error) {
    (void)allocator;
    if (error != NULL)
        *error = NULL;
    if (!_SecIsAccessibleValue(protection) || (flags & ~kKnownFlags) != 0 ||
        ((flags & kSecAccessControlOr) && (flags & kSecAccessControlAnd))) {
        if (error != NULL)
            *error = CFErrorCreate(NULL, kCFErrorDomainOSStatus, errSecParam, NULL);
        return NULL;
    }
    SecAccessControlRef a = create(protection, flags);
    if (a == NULL && error != NULL)
        *error = CFErrorCreate(NULL, kCFErrorDomainOSStatus, errSecAllocate, NULL);
    return a;
}

/* ---- For the keychain ---- */

#define kProtectionKey CFSTR("protection")
#define kFlagsKey CFSTR("flags")

CFDictionaryRef _SecAccessControlCopyPropertyList(SecAccessControlRef access) {
    struct __SecAccessControl *a = (struct __SecAccessControl *)access;
    long long flags = (long long)a->flags;
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberLongLongType, &flags);
    const void *keys[] = { kProtectionKey, kFlagsKey };
    const void *values[] = { a->protection, number };
    CFDictionaryRef plist = CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks,
                                               &kCFTypeDictionaryValueCallBacks);
    CFRelease(number);
    return plist;
}

static Boolean fromPropertyList(CFTypeRef plist, CFStringRef *protection, SecAccessControlCreateFlags *flags) {
    long long value = 0;
    if (plist == NULL || CFGetTypeID(plist) != CFDictionaryGetTypeID())
        return false;
    *protection = CFDictionaryGetValue(plist, kProtectionKey);
    CFTypeRef number = CFDictionaryGetValue(plist, kFlagsKey);
    if (!_SecIsAccessibleValue(*protection) || number == NULL || CFGetTypeID(number) != CFNumberGetTypeID() ||
        !CFNumberGetValue(number, kCFNumberLongLongType, &value))
        return false;
    *flags = (SecAccessControlCreateFlags)value;
    return true;
}

CFStringRef _SecAccessControlGetProtection(SecAccessControlRef access) {
    return ((struct __SecAccessControl *)access)->protection;
}

SecAccessControlRef _SecAccessControlCreateFromPropertyList(CFTypeRef plist) {
    CFStringRef protection;
    SecAccessControlCreateFlags flags;
    return fromPropertyList(plist, &protection, &flags) ? create(protection, flags) : NULL;
}

/* What reading an item kept with this property list needs of the user
   (KeychainItem.h): nothing, the login password (kSecAccessControlUserPresence
   is "biometry or the passcode", kSecAccessControlDevicePasscode the
   passcode, which here is the login password), or what cannot be had.
   Minkar has no biometry and no companion device, and an application
   password is not taken yet: a constraint on them alone cannot be met, as
   when the device has none. With kSecAccessControlOr one constraint the
   password meets is enough; otherwise (kSecAccessControlAnd, or neither,
   taken as "and": never less safe) every one must be met. A list that
   cannot be read cannot be met. */
int _SecAccessControlPropertyListUserNeed(CFTypeRef plist) {
    CFStringRef protection;
    SecAccessControlCreateFlags flags;
    const SecAccessControlCreateFlags byPassword = kSecAccessControlUserPresence | kSecAccessControlDevicePasscode;
    if (plist == NULL)
        return kSecUserNeedNothing;
    if (!fromPropertyList(plist, &protection, &flags))
        return kSecUserNeedImpossible;
    SecAccessControlCreateFlags constraints = flags & kConstraintFlags;
    if (constraints == 0)
        return kSecUserNeedNothing;
    if (flags & kSecAccessControlOr)
        return (constraints & byPassword) ? kSecUserNeedPassword : kSecUserNeedImpossible;
    return (constraints & ~byPassword) ? kSecUserNeedImpossible : kSecUserNeedPassword;
}

/* Whether an item kept with this property list needs an application
   password, which Minkar does not take yet. */
Boolean _SecAccessControlPropertyListNeedsApplicationPassword(CFTypeRef plist) {
    CFStringRef protection;
    SecAccessControlCreateFlags flags;
    return plist != NULL && fromPropertyList(plist, &protection, &flags) && (flags & kSecAccessControlApplicationPassword);
}

/* Whether reading an item kept with this property list needs the user.
   A list that cannot be read is taken to need it: never less safe. */
Boolean _SecAccessControlPropertyListNeedsUser(CFTypeRef plist) {
    CFStringRef protection;
    SecAccessControlCreateFlags flags;
    if (plist == NULL)
        return false;
    if (!fromPropertyList(plist, &protection, &flags))
        return true;
    return (flags & kConstraintFlags) != 0;
}
