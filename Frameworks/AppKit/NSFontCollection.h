/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSFontCollection, after AppKit's documentation of the class: a set of
 * query descriptors (fonts that match any of them are in the collection)
 * and of exclusion descriptors (fonts that match one of them are not).
 * Named and saved collections are not kept: +fontCollectionWithName:
 * gives nil. Archiving is not offered: no source gives the archive's keys.
 */

#import <Foundation/NSObject.h>
#import <AppKit/AppKitExport.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>

@class NSLocale, NSFontDescriptor;

NS_ASSUME_NONNULL_BEGIN

typedef NSString *NSFontCollectionName;

@interface NSFontCollection : NSObject <NSCopying, NSMutableCopying> {
    NSArray *_queryDescriptors;
    NSArray *_exclusionDescriptors;
}

+ (NSFontCollection *)fontCollectionWithDescriptors:(NSArray<NSFontDescriptor *> *)queryDescriptors;
+ (NSFontCollection *)fontCollectionWithAllAvailableDescriptors;
+ (nullable NSFontCollection *)fontCollectionWithLocale:(NSLocale *)locale;
+ (nullable NSFontCollection *)fontCollectionWithName:(NSFontCollectionName)name;

@property (readonly, copy, nullable) NSArray<NSFontDescriptor *> *queryDescriptors;
@property (readonly, copy, nullable) NSArray<NSFontDescriptor *> *exclusionDescriptors;
@property (readonly, copy, nullable) NSArray<NSFontDescriptor *> *matchingDescriptors;

- (nullable NSArray<NSFontDescriptor *> *)matchingDescriptorsForFamily:(NSString *)family;

@end

@interface NSMutableFontCollection : NSFontCollection
@property (copy, nullable) NSArray<NSFontDescriptor *> *queryDescriptors;
@property (copy, nullable) NSArray<NSFontDescriptor *> *exclusionDescriptors;
- (void)addQueryForDescriptors:(NSArray<NSFontDescriptor *> *)descriptors;
- (void)removeQueryForDescriptors:(NSArray<NSFontDescriptor *> *)descriptors;
@end

NS_ASSUME_NONNULL_END
