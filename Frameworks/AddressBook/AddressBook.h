// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The address book. There is no contacts database yet: the book holds one
// person, the user ("me"), with the name from the user's account.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const kABFirstNameProperty;
FOUNDATION_EXPORT NSString *const kABLastNameProperty;
FOUNDATION_EXPORT NSString *const kABNicknameProperty;
FOUNDATION_EXPORT NSString *const kABOrganizationProperty;
FOUNDATION_EXPORT NSString *const kABEmailProperty;
FOUNDATION_EXPORT NSString *const kABPhoneProperty;
FOUNDATION_EXPORT NSString *const kABAddressProperty;
FOUNDATION_EXPORT NSString *const kABUIDProperty;
FOUNDATION_EXPORT NSString *const kABEmailWorkLabel;
FOUNDATION_EXPORT NSString *const kABEmailHomeLabel;
FOUNDATION_EXPORT NSString *const kABOtherLabel;
FOUNDATION_EXPORT NSString *const kABDatabaseChangedExternallyNotification;
// The values measured on the reference platform (2026-11-21).
FOUNDATION_EXPORT NSString *const kABGroupNameProperty;
FOUNDATION_EXPORT NSString *const kABTitleProperty;
FOUNDATION_EXPORT NSString *const kABPersonRecordType;
FOUNDATION_EXPORT NSString *const kABModificationDateProperty;
FOUNDATION_EXPORT NSString *const kABCreationDateProperty;
FOUNDATION_EXPORT NSString *const kABAddressCityKey;
FOUNDATION_EXPORT NSString *const kABAddressCountryKey;
FOUNDATION_EXPORT NSString *const kABAddressStateKey;
FOUNDATION_EXPORT NSString *const kABAddressStreetKey;
FOUNDATION_EXPORT NSString *const kABAddressZIPKey;
FOUNDATION_EXPORT NSString *const kABAddressHomeLabel;
FOUNDATION_EXPORT NSString *const kABAddressWorkLabel;
FOUNDATION_EXPORT NSString *const kABAnniversaryLabel;
FOUNDATION_EXPORT NSString *const kABBirthdayProperty;
FOUNDATION_EXPORT NSString *const kABDepartmentProperty;
FOUNDATION_EXPORT NSString *const kABHomePageProperty;
FOUNDATION_EXPORT NSString *const kABInstantMessageProperty;
FOUNDATION_EXPORT NSString *const kABJobTitleProperty;
FOUNDATION_EXPORT NSString *const kABNoteProperty;
FOUNDATION_EXPORT NSString *const kABOtherDatesProperty;
FOUNDATION_EXPORT NSString *const kABPersonFlags;
FOUNDATION_EXPORT NSString *const kABPhoneHomeLabel;
FOUNDATION_EXPORT NSString *const kABPhoneMobileLabel;
FOUNDATION_EXPORT NSString *const kABPhonePagerLabel;
FOUNDATION_EXPORT NSString *const kABPhoneWorkFAXLabel;
FOUNDATION_EXPORT NSString *const kABPhoneWorkLabel;
FOUNDATION_EXPORT NSString *const kABInsertedRecords;
FOUNDATION_EXPORT NSString *const kABUpdatedRecords;
FOUNDATION_EXPORT NSString *const kABDeletedRecords;
FOUNDATION_EXPORT NSString *const kABDatabaseChangedNotification;

// The types of properties and of multivalues' values (17 Dec 2026, clean
// room, group carbon-events-abtypes): the names and values from the public
// Address Book C Reference and Address Book Objective-C Constants
// Reference ("Property Types"), written from the session's knowledge of
// them without network access; to be checked by the audit. A multivalue's
// type is its values' type with kABMultiValueMask. ABPropertyType is a
// CFIndex there; a caller that reads it as 32 bits gets the same values.
typedef CFIndex ABPropertyType;
#define kABMultiValueMask 0x100
enum {
    kABErrorInProperty = 0x0,
    kABStringProperty = 0x1,
    kABIntegerProperty = 0x2,
    kABRealProperty = 0x3,
    kABDateProperty = 0x4,
    kABArrayProperty = 0x5,
    kABDictionaryProperty = 0x6,
    kABDataProperty = 0x7,
    kABDateComponentsProperty = 0x8,
    kABMultiStringProperty = kABMultiValueMask | kABStringProperty,
    kABMultiIntegerProperty = kABMultiValueMask | kABIntegerProperty,
    kABMultiRealProperty = kABMultiValueMask | kABRealProperty,
    kABMultiDateProperty = kABMultiValueMask | kABDateProperty,
    kABMultiArrayProperty = kABMultiValueMask | kABArrayProperty,
    kABMultiDictionaryProperty = kABMultiValueMask | kABDictionaryProperty,
    kABMultiDataProperty = kABMultiValueMask | kABDataProperty,
    kABMultiDateComponentsProperty = kABMultiValueMask | kABDateComponentsProperty
};

@interface ABMultiValue : NSObject <NSCopying, NSFastEnumeration>
- (NSUInteger)count;
- (id)valueAtIndex:(NSUInteger)index;
- (NSString *)labelAtIndex:(NSUInteger)index;
- (NSString *)identifierAtIndex:(NSUInteger)index;
- (NSUInteger)indexForIdentifier:(NSString *)identifier;
- (nullable NSString *)primaryIdentifier;
// The values' type with kABMultiValueMask; kABErrorInProperty when the
// list is empty or its values are not all of one type.
- (ABPropertyType)propertyType;
@end

@interface ABMutableMultiValue : ABMultiValue
- (NSString *)addValue:(id)value withLabel:(NSString *)label;
- (BOOL)setPrimaryIdentifier:(NSString *)identifier;
@end

@interface ABRecord : NSObject
- (nullable id)valueForProperty:(NSString *)property;
- (BOOL)setValue:(nullable id)value forProperty:(NSString *)property;
- (BOOL)removeValueForProperty:(NSString *)property;
@property (readonly, copy) NSString *uniqueId;
@end

@interface ABPerson : ABRecord
// A person's property's type; kABErrorInProperty for one people do not have.
+ (ABPropertyType)typeOfProperty:(NSString *)property;
- (NSArray *)parentGroups;
@end

// A group of people. The book has no groups yet: they are all empty.
@interface ABGroup : ABRecord
// A group's property's type; kABErrorInProperty for one groups do not have.
+ (ABPropertyType)typeOfProperty:(NSString *)property;
- (NSArray<ABPerson *> *)members;
- (NSArray<ABGroup *> *)subgroups;
- (NSArray<ABGroup *> *)parentGroups;
- (BOOL)addMember:(ABPerson *)person;
- (BOOL)removeMember:(ABPerson *)person;
@end

@interface ABAddressBook : NSObject
+ (nullable ABAddressBook *)sharedAddressBook;
+ (nullable ABAddressBook *)addressBook;
- (nullable ABPerson *)me;
- (NSArray<ABPerson *> *)people;
- (NSArray<ABGroup *> *)groups;
- (BOOL)addRecord:(ABRecord *)record;
- (BOOL)removeRecord:(ABRecord *)record;
- (nullable ABRecord *)recordForUniqueId:(NSString *)uniqueId;
- (BOOL)save;
- (BOOL)hasUnsavedChanges;
@end

NS_ASSUME_NONNULL_END
