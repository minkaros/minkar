/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The phonetic style reads the phonetic names. The property names are
 * those of the documented CNContact class.
 */

#import <Contacts/CNContactFormatter.h>

static NSString *stringFor(id contact, NSString *key) {
    @try {
        id value = [contact valueForKey:key];
        return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
    } @catch (NSException *e) {
        return nil;
    }
}

@implementation CNContactFormatter

+ (NSString *)stringFromContact:(id)contact style:(CNContactFormatterStyle)style {
    CNContactFormatter *formatter = [[self alloc] init];
    formatter.style = style;
    return [formatter stringFromContact:contact];
}

- (NSString *)stringFromContact:(id)contact {
    BOOL phonetic = _style == CNContactFormatterStylePhoneticFullName;
    NSMutableArray *parts = [NSMutableArray array];
    NSString *given = stringFor(contact, phonetic ? @"phoneticGivenName" : @"givenName");
    NSString *family = stringFor(contact, phonetic ? @"phoneticFamilyName" : @"familyName");

    if (contact == nil)
        return nil;
    if (given != nil)
        [parts addObject:given];
    if (family != nil)
        [parts addObject:family];
    if (parts.count > 0)
        return [parts componentsJoinedByString:@" "];
    return stringFor(contact, phonetic ? @"phoneticOrganizationName" : @"organizationName");
}

- (NSString *)stringForObjectValue:(id)object {
    return [self stringFromContact:object];
}

@end
