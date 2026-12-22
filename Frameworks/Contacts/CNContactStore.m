/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See CNContactStore.h.
 */

#import <Contacts/CNContactStore.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
NSErrorDomain const CNErrorDomain = @"CNErrorDomain";

static NSError *denied(void) {
    return [NSError errorWithDomain:CNErrorDomain code:CNErrorCodeAuthorizationDenied userInfo:nil];
}

@implementation CNContactStore

+ (CNAuthorizationStatus)authorizationStatusForEntityType:(CNEntityType)entityType {
    return CNAuthorizationStatusRestricted;
}

- (void)requestAccessForEntityType:(CNEntityType)entityType
                 completionHandler:(void (^)(BOOL, NSError *))completionHandler {
    if (completionHandler != nil)
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completionHandler(NO, denied()); });
}

- (NSArray *)unifiedContactsMatchingPredicate:(NSPredicate *)predicate keysToFetch:(NSArray *)keys
                                        error:(NSError **)error {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = denied();
    return nil;
}

- (BOOL)enumerateContactsWithFetchRequest:(CNContactFetchRequest *)fetchRequest error:(NSError **)error
                               usingBlock:(void (^)(id, BOOL *))block {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = denied();
    return NO;
}

- (NSString *)defaultContainerIdentifier {
    return nil;
}

/* There is no contacts database, so no card is the user's; access is
   refused first, as for every fetch. */
- (id)unifiedMeContactWithKeysToFetch:(NSArray *)keys error:(NSError **)error {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = denied();
    return nil;
}

@end
