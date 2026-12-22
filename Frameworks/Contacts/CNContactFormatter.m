/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The phonetic style reads the phonetic names. The property names are
 * those of the documented CNContact class.
 */

#import <Contacts/CNContactFormatter.h>
#import <Contacts/CNContactFetchRequest.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of the phonetic name keys (the
   documented CNContactPhoneticGivenNameKey, CNContactPhoneticFamilyNameKey
   and CNContactPhoneticOrganizationNameKey): the documentation gives the
   names, not the strings. They hold their own names, as the other keys
   (decided 16 Dec 2026); not exported yet. Searched for in group
   cr/unsourced-11 (21 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
static NSString * const phoneticGivenNameKey = @"CNContactPhoneticGivenNameKey";
static NSString * const phoneticFamilyNameKey = @"CNContactPhoneticFamilyNameKey";
static NSString * const phoneticOrganizationNameKey = @"CNContactPhoneticOrganizationNameKey";

/* Minkar: the keys a formatter reads for a style, as one key descriptor.
   Immutable: a copy is itself. Not archived: the archive's keys have no
   source. */
@interface _CNContactFormatterKeyDescriptor : NSObject <CNKeyDescriptor>
- (instancetype)initWithStyle:(CNContactFormatterStyle)style keys:(NSArray<NSString *> *)keys;
@property (readonly) CNContactFormatterStyle style;
@property (readonly, copy) NSArray<NSString *> *keys;
@end

@implementation _CNContactFormatterKeyDescriptor

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (instancetype)initWithStyle:(CNContactFormatterStyle)style keys:(NSArray<NSString *> *)keys {
    if ((self = [super init]) != nil) {
        _style = style;
        _keys = [keys copy];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    NSUnimplementedMethod();
    return nil;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    NSUnimplementedMethod();
}

- (id)copyWithZone:(NSZone *)zone {
    return self;
}

- (BOOL)isEqual:(id)other {
    if (other == self)
        return YES;
    if (![other isKindOfClass:[_CNContactFormatterKeyDescriptor class]])
        return NO;
    return [_keys isEqualToArray:((_CNContactFormatterKeyDescriptor *)other).keys];
}

- (NSUInteger)hash {
    return _keys.hash;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<CNContactFormatter keys for style %ld: %@>", (long)_style,
                     [_keys componentsJoinedByString:@", "]];
}

@end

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

+ (id<CNKeyDescriptor>)descriptorForRequiredKeysForStyle:(CNContactFormatterStyle)style {
    NSArray<NSString *> *keys;

    if (style == CNContactFormatterStylePhoneticFullName)
        keys = @[ phoneticGivenNameKey, phoneticFamilyNameKey, phoneticOrganizationNameKey ];
    else
        keys = @[ CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey ];
    return [[_CNContactFormatterKeyDescriptor alloc] initWithStyle:style keys:keys];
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
