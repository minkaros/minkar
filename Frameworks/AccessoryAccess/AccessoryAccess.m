/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See AccessoryAccess.h.
 */

#import <AccessoryAccess/AccessoryAccess.h>
#import <objc/runtime.h>
#include <stdio.h>

extern void _minkar_stub(const char *what, const void *caller);

/* A message the class does not implement: a noisy stub that answers nil
   (zero), instead of the unrecognized-selector exception. The name and
   the arguments of the reference's methods have no allowed source. */
static void unimplemented(id object, SEL selector) {
    char what[256];
    snprintf(what, sizeof(what), "%c[%s %s]", object_isClass(object) ? '+' : '-',
             class_getName(object_isClass(object) ? (Class)object : object_getClass(object)), sel_getName(selector));
    _minkar_stub(what, __builtin_return_address(0));
}

#define FORWARD_UNIMPLEMENTED(prefix)                                                   \
    prefix(NSMethodSignature *)methodSignatureForSelector:(SEL)selector {             \
        NSMethodSignature *signature = [super methodSignatureForSelector:selector];  \
        return signature != nil ? signature : [NSMethodSignature signatureWithObjCTypes:"@@:"]; \
    }                                                                                 \
    prefix(void)forwardInvocation:(NSInvocation *)invocation {                        \
        id nothing = nil;                                                             \
        unimplemented(self, [invocation selector]);                                   \
        [invocation setReturnValue:&nothing];                                         \
    }

@implementation AAUSBAccessory
FORWARD_UNIMPLEMENTED(+)
FORWARD_UNIMPLEMENTED(-)
@end

@implementation AAUSBAccessoryManager
FORWARD_UNIMPLEMENTED(+)
FORWARD_UNIMPLEMENTED(-)
@end

@implementation AAUSBAccessoryMatchingCriteria
FORWARD_UNIMPLEMENTED(+)
FORWARD_UNIMPLEMENTED(-)
@end
