/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Contacts/CNContact.h>

NS_ASSUME_NONNULL_BEGIN

/* The values of the CNContactFormatterStyle reference documentation,
   written from the session's knowledge of that page, without network
   access to fetch it; to be checked by the audit. */
typedef NS_ENUM(NSInteger, CNContactFormatterStyle) {
    CNContactFormatterStyleFullName = 0,
    CNContactFormatterStylePhoneticFullName,
};

/* A contact's name as one string: the given and the family name, in that
   order, or the organization's name when it has neither. A contact is
   any object with the contact's properties (read by key-value coding). */
@interface CNContactFormatter : NSFormatter
+ (nullable NSString *)stringFromContact:(id)contact style:(CNContactFormatterStyle)style;
- (nullable NSString *)stringFromContact:(id)contact;
@property CNContactFormatterStyle style;
@end

NS_ASSUME_NONNULL_END
