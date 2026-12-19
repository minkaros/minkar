/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CFFileSecurity: a file's owner, group and mode (permission bits). The
 * object is Foundation's NSFileSecurity, which NSURL gives for
 * NSURLFileSecurityKey (read with lstat) and applies when it is set
 * (lchown, lchmod); these functions are its accessors, called through the
 * Objective-C runtime as CF is below Foundation. Written on 19 Dec 2026
 * (group cr/vscodium-libs) from the public documentation of
 * CFFileSecurity: a getter returns false when the property is not set,
 * a setter true when it was set. The access control list and the UUIDs
 * are not kept.
 */

#include <CoreFoundation/CFFileSecurity.h>
#include <objc/runtime.h>
#include <objc/message.h>

static id
newSecurity(void)
{
    Class cls = (Class)objc_getClass("NSFileSecurity");

    if (cls == NULL)
        return NULL;
    return ((id (*)(id, SEL))objc_msgSend)(((id (*)(id, SEL))objc_msgSend)((id)cls, sel_registerName("alloc")),
        sel_registerName("init"));
}

CFFileSecurityRef
CFFileSecurityCreate(CFAllocatorRef allocator)
{
    return (CFFileSecurityRef)newSecurity();
}

CFFileSecurityRef
CFFileSecurityCreateCopy(CFAllocatorRef allocator, CFFileSecurityRef fileSec)
{
    if (fileSec == NULL)
        return NULL;
    return (CFFileSecurityRef)((id (*)(id, SEL))objc_msgSend)((id)fileSec, sel_registerName("copy"));
}

#define GETTER(name, type, selector) \
    Boolean name(CFFileSecurityRef fileSec, type *value) { \
        if (fileSec == NULL) \
            return false; \
        return ((signed char (*)(id, SEL, type *))objc_msgSend)((id)fileSec, sel_registerName(selector), value) != 0; \
    }
#define SETTER(name, type, selector) \
    Boolean name(CFFileSecurityRef fileSec, type value) { \
        if (fileSec == NULL) \
            return false; \
        return ((signed char (*)(id, SEL, type))objc_msgSend)((id)fileSec, sel_registerName(selector), value) != 0; \
    }

GETTER(CFFileSecurityGetOwner, uid_t, "_cfGetOwner:")
SETTER(CFFileSecuritySetOwner, uid_t, "_cfSetOwner:")
GETTER(CFFileSecurityGetGroup, gid_t, "_cfGetGroup:")
SETTER(CFFileSecuritySetGroup, gid_t, "_cfSetGroup:")
GETTER(CFFileSecurityGetMode, mode_t, "_cfGetMode:")
SETTER(CFFileSecuritySetMode, mode_t, "_cfSetMode:")
