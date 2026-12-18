/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The contacts store. Minkar has no contacts database yet: access is
 * restricted (the user cannot grant it), a request for it is refused with
 * CNErrorCodeAuthorizationDenied, and a fetch says so once in the system
 * log and fails with that error.
 */

#import <Contacts/CNContact.h>
#import <Contacts/CNError.h>
#import <Contacts/CNContactFetchRequest.h>

NS_ASSUME_NONNULL_BEGIN

/* The values of the CNEntityType and CNAuthorizationStatus reference
   documentation, written from the session's knowledge of that page,
   without network access to fetch it; to be checked by the audit. */
typedef NS_ENUM(NSInteger, CNEntityType) {
    CNEntityTypeContacts = 0,
};

typedef NS_ENUM(NSInteger, CNAuthorizationStatus) {
    CNAuthorizationStatusNotDetermined = 0,
    CNAuthorizationStatusRestricted,
    CNAuthorizationStatusDenied,
    CNAuthorizationStatusAuthorized,
};

@interface CNContactStore : NSObject
+ (CNAuthorizationStatus)authorizationStatusForEntityType:(CNEntityType)entityType;
- (void)requestAccessForEntityType:(CNEntityType)entityType
                 completionHandler:(void (^)(BOOL granted, NSError * _Nullable error))completionHandler;
- (nullable NSArray *)unifiedContactsMatchingPredicate:(NSPredicate *)predicate
                                           keysToFetch:(NSArray<id<CNKeyDescriptor>> *)keys
                                                 error:(NSError **)error;
- (BOOL)enumerateContactsWithFetchRequest:(CNContactFetchRequest *)fetchRequest
                                    error:(NSError **)error
                               usingBlock:(void (^)(id contact, BOOL *stop))block;
- (nullable NSString *)defaultContainerIdentifier;
@end

NS_ASSUME_NONNULL_END
