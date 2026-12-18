/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Contacts/CNContact.h>

NS_ASSUME_NONNULL_BEGIN

/* The values of the CNContactSortOrder reference documentation, written
   from the session's knowledge of that page, without network access to
   fetch it; to be checked by the audit. */
typedef NS_ENUM(NSInteger, CNContactSortOrder) {
    CNContactSortOrderNone = 0,
    CNContactSortOrderUserDefault,
    CNContactSortOrderGivenName,
    CNContactSortOrderFamilyName,
};

/* What a fetch of contacts asks for. Kept; the store has none to give. */
@interface CNContactFetchRequest : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithKeysToFetch:(NSArray<id<CNKeyDescriptor>> *)keysToFetch;
@property (copy) NSArray<id<CNKeyDescriptor>> *keysToFetch;
@property (nullable, copy) NSPredicate *predicate;
@property BOOL mutableObjects;
@property BOOL unifyResults;
@property CNContactSortOrder sortOrder;
@end

NS_ASSUME_NONNULL_END
