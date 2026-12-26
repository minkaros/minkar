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
 * kItemReadersKey, kItemAnyoneKey and kItemUnclaimedKey, and never sends
 * them; what a client sends under them is dropped. In a list it sends
 * kItemAllowedKey instead, and no secret.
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
/* The designated requirements, as text, of the applications the user let
   read the secret for good ("Always Allow" in the Keychain Agent): they may
   read it, not change or delete the item. */
#define kItemReadersKey CFSTR("_rd")
/* Its access lets any application have it. */
#define kItemAnyoneKey CFSTR("_any")
/* From the file before keychaind, which kept no owner: the first
   application that asks for its secret becomes it. */
#define kItemUnclaimedKey CFSTR("_unclaimed")
/* In a list: whether the caller may have the secret. */
#define kItemAllowedKey CFSTR("_ok")

#define KEYCHAIND_SERVICE "org.minkar.keychaind"
#define KEYCHAIN_AGENT_SERVICE "org.minkar.keychainagent"
/* The Keychain Agent's signing identifier (its CFBundleIdentifier): a
   platform binary of the static trust cache. */
#define KEYCHAIN_AGENT_ID "org.minkar.KeychainAgent"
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
   item and update may also carry:
     prompt    the application's kSecUseOperationPrompt, shown as its text
     noask     true: the user is not to be asked (kSecUseAuthenticationUIFail
               and ...Skip)
     ticket    a question answered (below)
   When the user's say is needed (another application's item, or an access
   control that asks for the user) and can be had, the reply is
   errSecInteractionRequired with "ticket", a number: the application gives
   it to the Keychain Agent (op "access"), which asks the user, and then
   sends the same request again with it. Without "ticket" in that reply the
   user cannot be asked (noask, or nothing the user could do would do).
   With a ticket the answer is the item, or errSecUserCanceled when the user
   did not allow it.
   The Keychain Agent's own, checked by its code signature:
     question  ticket, for    what to ask: label, service, server, account,
                              prompt (strings, when there), password (the
                              user's login password is needed), other (the
                              item is another application's), always
                              ("Always Allow" may be offered)
     answer    ticket, for, choice (KEYCHAIN_DENY, _ALLOW, _ALWAYS),
               password       errSecAuthFailed: a wrong password, ask again
   "for" is the audit token (bytes) of the application that gave the
   ticket, as the agent received it.
   and root's only:
     login     uid, password  a password just checked
     logout    uid
     password  uid, old, new  (old: absent when not known) */
/* What an item's access control needs of the user before its secret is
   read (Security's _SecAccessControlPropertyListUserNeed). */
enum { kSecUserNeedNothing = 0, kSecUserNeedPassword = 1, kSecUserNeedImpossible = 2 };
enum { KEYCHAIN_DENY = 0, KEYCHAIN_ALLOW = 1, KEYCHAIN_ALWAYS = 2 };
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
