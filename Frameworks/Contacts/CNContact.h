/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The keys of a contact's properties, which a fetch asks for. There is no
 * contact class yet: the store has no contacts to give.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#define CONTACTS_EXTERN extern __attribute__((visibility("default")))

/* What a fetch asks for: a key (an NSString) or a descriptor of several. */
@protocol CNKeyDescriptor <NSObject, NSSecureCoding, NSCopying>
@end

@interface NSString (Contacts) <CNKeyDescriptor>
@end

CONTACTS_EXTERN NSString * const CNContactGivenNameKey;
CONTACTS_EXTERN NSString * const CNContactFamilyNameKey;
CONTACTS_EXTERN NSString * const CNContactOrganizationNameKey;
CONTACTS_EXTERN NSString * const CNContactEmailAddressesKey;
CONTACTS_EXTERN NSString * const CNContactPhoneNumbersKey;
CONTACTS_EXTERN NSString * const CNContactPostalAddressesKey;

NS_ASSUME_NONNULL_END
