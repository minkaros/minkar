/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Contacts/CNContactFetchRequest.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of the six keys; the
   documentation gives the names, not the strings. They hold their own
   names (decided 16 Dec 2026). Searched for in group cr/unsourced-11 (21
   Dec 2026) without a source; not searched again (Docs/Licensing.md). */
NSString * const CNContactGivenNameKey = @"CNContactGivenNameKey";
NSString * const CNContactFamilyNameKey = @"CNContactFamilyNameKey";
NSString * const CNContactOrganizationNameKey = @"CNContactOrganizationNameKey";
NSString * const CNContactEmailAddressesKey = @"CNContactEmailAddressesKey";
NSString * const CNContactPhoneNumbersKey = @"CNContactPhoneNumbersKey";
NSString * const CNContactPostalAddressesKey = @"CNContactPostalAddressesKey";

@implementation CNContactFetchRequest

- (instancetype)initWithKeysToFetch:(NSArray *)keysToFetch {
    if ((self = [super init]) != nil) {
        _keysToFetch = [keysToFetch copy] ?: @[];
        _unifyResults = YES;
        _sortOrder = CNContactSortOrderNone;
    }
    return self;
}

@end

@implementation NSString (Contacts)
@end
