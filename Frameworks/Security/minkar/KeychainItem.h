/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What Security (Keychain.c) and keychaind share: how an item is kept and
 * the messages between them (ADR 0009). Minkar's own; not installed.
 *
 * An item is a dictionary: its attributes under the names SecItem gives
 * them, and the keys below. keychaind alone writes kItemOwnersKey,
 * kItemAnyoneKey and kItemUnclaimedKey, and never sends them; what a
 * client sends under them is dropped. In a list it sends kItemAllowedKey
 * instead, and no secret.
 */

#ifndef _MINKAR_KEYCHAIN_ITEM_H_
#define _MINKAR_KEYCHAIN_ITEM_H_

#include <CoreFoundation/CoreFoundation.h>

#define kItemClassKey CFSTR("class")
#define kItemDataKey CFSTR("v_Data")
#define kItemIDKey CFSTR("_id")
/* An item's access control, as a property list (SecAccessControl.c). */
#define kItemAccessKey CFSTR("_accc")
/* An item's access (kSecAttrAccess), as a property list (Access.c). */
#define kItemACLKey CFSTR("_acls")
/* The designated requirements, as text, of the code that may have the secret. */
#define kItemOwnersKey CFSTR("_own")
/* Its access lets any application have it. */
#define kItemAnyoneKey CFSTR("_any")
/* From the file before keychaind, which kept no owner: the first
   application that asks for its secret becomes it. */
#define kItemUnclaimedKey CFSTR("_unclaimed")
/* In a list: whether the caller may have the secret. */
#define kItemAllowedKey CFSTR("_ok")

#define KEYCHAIND_SERVICE "org.minkar.keychaind"
#define KEYCHAIN_AGENT_SERVICE "org.minkar.keychainagent"
#define KEYCHAIN_FILE "login.minkar-keychain"

/* A request: "op", and what the op needs. A reply: "status", an OSStatus
   (errSecInteractionNotAllowed: the keychain is locked), and its answer.
     list                     items: the caller's user's, without secrets
     item      id             item: whole
     add       item
     update    id, item       (without v_Data, the secret stays)
     delete    id
     unlock    password       the caller's user's; makes it the first time
     lock
     state                    state: KEYCHAIN_NONE, _LOCKED or _UNLOCKED
   and root's only:
     login     uid, password  a password just checked
     logout    uid
     password  uid, old, new  (old: absent when not known) */
enum { KEYCHAIN_NONE = 0, KEYCHAIN_LOCKED = 1, KEYCHAIN_UNLOCKED = 2 };

static inline Boolean _KeychainValuesEqual(CFTypeRef a, CFTypeRef b) {
    return a == NULL || b == NULL ? a == b : CFEqual(a, b);
}

/* Two items that cannot both be in a keychain. */
static inline Boolean _KeychainSameIdentity(CFDictionaryRef a, CFDictionaryRef b) {
    const CFStringRef generic[] = { CFSTR("acct"), CFSTR("svce") };
    const CFStringRef internet[] = { CFSTR("acct"), CFSTR("srvr"), CFSTR("ptcl"), CFSTR("port"), CFSTR("path"),
                                     CFSTR("sdmn"), CFSTR("atyp") };
    const CFStringRef key[] = { CFSTR("klbl"), CFSTR("atag"), CFSTR("type"), CFSTR("kcls"), CFSTR("bsiz") };
    CFTypeRef cls = CFDictionaryGetValue(a, kItemClassKey);
    const CFStringRef *keys = generic;
    size_t n = 2;

    if (cls == NULL || !_KeychainValuesEqual(cls, CFDictionaryGetValue(b, kItemClassKey)))
        return false;
    if (CFEqual(cls, CFSTR("cert")))
        return _KeychainValuesEqual(CFDictionaryGetValue(a, kItemDataKey), CFDictionaryGetValue(b, kItemDataKey));
    if (CFEqual(cls, CFSTR("inet"))) {
        keys = internet;
        n = sizeof(internet) / sizeof(*internet);
    } else if (CFEqual(cls, CFSTR("keys"))) {
        keys = key;
        n = sizeof(key) / sizeof(*key);
    }
    for (size_t i = 0; i < n; i++)
        if (!_KeychainValuesEqual(CFDictionaryGetValue(a, keys[i]), CFDictionaryGetValue(b, keys[i])))
            return false;
    return true;
}

#endif
