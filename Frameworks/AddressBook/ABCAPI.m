/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The address book's C interface (16 Dec 2026, for LibreOffice's address
 * book driver): the C functions are the Objective-C classes' methods, the
 * references the objects themselves. ABTypeOfProperty and
 * ABMultiValuePropertyType are noisy stubs until the property types'
 * values come from the documentation (a clean-room task).
 * Built with ARC.
 */

#import <AddressBook/AddressBook.h>
#include <minkar/stub.h>

/* MINKAR-INTERFACE-UNSOURCED: the strings of the two keys below; the
   documentation gives the names, not the strings (each holds its own
   name, decided 16 Dec 2026). See Docs/Licensing.md. */
NSString *const kABPersonRecordType = @"kABPersonRecordType";
NSString *const kABTitleProperty = @"kABTitleProperty";

typedef CFTypeRef ABAddressBookRef, ABRecordRef, ABGroupRef, ABMultiValueRef;

ABAddressBookRef ABGetSharedAddressBook(void);
CFArrayRef ABCopyArrayOfAllPeople(ABAddressBookRef addressBook);
CFArrayRef ABCopyArrayOfAllGroups(ABAddressBookRef addressBook);
CFArrayRef ABGroupCopyArrayOfAllMembers(ABGroupRef group);
CFArrayRef ABCopyArrayOfPropertiesForRecordType(ABAddressBookRef addressBook, CFStringRef recordType);
CFTypeRef ABRecordCopyValue(ABRecordRef record, CFStringRef property);
CFIndex ABMultiValueCount(ABMultiValueRef multiValue);
CFTypeRef ABMultiValueCopyValueAtIndex(ABMultiValueRef multiValue, CFIndex index);
CFStringRef ABMultiValueCopyLabelAtIndex(ABMultiValueRef multiValue, CFIndex index);
CFStringRef ABCopyLocalizedPropertyOrLabel(CFStringRef labelOrProperty);
UInt32 ABTypeOfProperty(ABAddressBookRef addressBook, CFStringRef recordType, CFStringRef property);
UInt32 ABMultiValuePropertyType(ABMultiValueRef multiValue);

ABAddressBookRef ABGetSharedAddressBook(void) {
    return (__bridge ABAddressBookRef)[ABAddressBook sharedAddressBook];
}

CFArrayRef ABCopyArrayOfAllPeople(ABAddressBookRef addressBook) {
    ABAddressBook *book = (__bridge ABAddressBook *)addressBook;
    return book != nil ? (CFArrayRef)CFBridgingRetain([[book people] copy]) : NULL;
}

CFArrayRef ABCopyArrayOfAllGroups(ABAddressBookRef addressBook) {
    ABAddressBook *book = (__bridge ABAddressBook *)addressBook;
    return book != nil ? (CFArrayRef)CFBridgingRetain([[book groups] copy]) : NULL;
}

CFArrayRef ABGroupCopyArrayOfAllMembers(ABGroupRef group) {
    ABGroup *g = (__bridge ABGroup *)group;
    return [g isKindOfClass:[ABGroup class]] ? (CFArrayRef)CFBridgingRetain([[g members] copy]) : NULL;
}

/* The properties a person can have: those the book knows. Groups have a
   name. */
CFArrayRef ABCopyArrayOfPropertiesForRecordType(ABAddressBookRef addressBook, CFStringRef recordType) {
    NSArray *person = @[ kABUIDProperty, kABCreationDateProperty, kABModificationDateProperty, kABFirstNameProperty,
                         kABLastNameProperty, kABNicknameProperty, kABTitleProperty, kABOrganizationProperty,
                         kABDepartmentProperty, kABJobTitleProperty, kABBirthdayProperty, kABEmailProperty,
                         kABPhoneProperty, kABAddressProperty, kABHomePageProperty, kABInstantMessageProperty,
                         kABNoteProperty, kABOtherDatesProperty, kABPersonFlags ];
    NSArray *group = @[ kABUIDProperty, kABCreationDateProperty, kABModificationDateProperty, kABGroupNameProperty ];
    (void)addressBook;
    if (recordType == NULL)
        return NULL;
    if ([(__bridge NSString *)recordType isEqualToString:kABPersonRecordType])
        return (CFArrayRef)CFBridgingRetain(person);
    return (CFArrayRef)CFBridgingRetain(group);
}

CFTypeRef ABRecordCopyValue(ABRecordRef record, CFStringRef property) {
    ABRecord *r = (__bridge ABRecord *)record;
    if (![r isKindOfClass:[ABRecord class]] || property == NULL)
        return NULL;
    return CFBridgingRetain([r valueForProperty:(__bridge NSString *)property]);
}

CFIndex ABMultiValueCount(ABMultiValueRef multiValue) {
    ABMultiValue *m = (__bridge ABMultiValue *)multiValue;
    return [m isKindOfClass:[ABMultiValue class]] ? (CFIndex)[m count] : 0;
}

CFTypeRef ABMultiValueCopyValueAtIndex(ABMultiValueRef multiValue, CFIndex index) {
    ABMultiValue *m = (__bridge ABMultiValue *)multiValue;
    if (![m isKindOfClass:[ABMultiValue class]] || index < 0)
        return NULL;
    return CFBridgingRetain([m valueAtIndex:(NSUInteger)index]);
}

CFStringRef ABMultiValueCopyLabelAtIndex(ABMultiValueRef multiValue, CFIndex index) {
    ABMultiValue *m = (__bridge ABMultiValue *)multiValue;
    if (![m isKindOfClass:[ABMultiValue class]] || index < 0)
        return NULL;
    return (CFStringRef)CFBridgingRetain([m labelAtIndex:(NSUInteger)index]);
}

/* Names are not localized yet: the label or property itself. */
CFStringRef ABCopyLocalizedPropertyOrLabel(CFStringRef labelOrProperty) {
    return labelOrProperty != NULL ? CFStringCreateCopy(NULL, labelOrProperty) : NULL;
}

UInt32 ABTypeOfProperty(ABAddressBookRef addressBook, CFStringRef recordType, CFStringRef property) {
    MINKAR_STUB();
    return 0;
}

UInt32 ABMultiValuePropertyType(ABMultiValueRef multiValue) {
    MINKAR_STUB();
    return 0;
}
