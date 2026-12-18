/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSFontCollection, after AppKit's documentation of the class. The fonts
 * come from NSFontDescriptor's matching (the font manager's fonts when the
 * collection has every font).
 */

#import <AppKit/NSFontCollection.h>
#import <AppKit/NSFontDescriptor.h>
#import <AppKit/NSFontManager.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>

@implementation NSFontCollection

-(instancetype)_initWithQuery:(NSArray *)query exclusion:(NSArray *)exclusion {
   if((self=[super init])==nil)
    return nil;
   _queryDescriptors=[query copy];
   _exclusionDescriptors=[exclusion copy];
   return self;
}

+(NSFontCollection *)fontCollectionWithDescriptors:(NSArray *)queryDescriptors {
   return [[[self alloc] _initWithQuery:queryDescriptors exclusion:nil] autorelease];
}

/* Every font: a query that names no attribute. */
+(NSFontCollection *)fontCollectionWithAllAvailableDescriptors {
   NSFontDescriptor *all=[NSFontDescriptor fontDescriptorWithFontAttributes:[NSDictionary dictionary]];

   return [self fontCollectionWithDescriptors:[NSArray arrayWithObject:all]];
}

/* The fonts that support a locale's language: Minkar does not tell fonts
   apart by language here, so every font. */
+(NSFontCollection *)fontCollectionWithLocale:(NSLocale *)locale {
   return [self fontCollectionWithAllAvailableDescriptors];
}

+(NSFontCollection *)fontCollectionWithName:(NSFontCollectionName)name {
   return nil;
}

-(void)dealloc {
   [_queryDescriptors release];
   [_exclusionDescriptors release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   return [[NSFontCollection allocWithZone:zone] _initWithQuery:_queryDescriptors exclusion:_exclusionDescriptors];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableFontCollection allocWithZone:zone] _initWithQuery:_queryDescriptors exclusion:_exclusionDescriptors];
}

-(NSArray *)queryDescriptors {
   return [[_queryDescriptors copy] autorelease];
}

-(NSArray *)exclusionDescriptors {
   return [[_exclusionDescriptors copy] autorelease];
}

static NSArray *descriptorsMatching(NSFontDescriptor *query) {
   if([[query fontAttributes] count]==0){
    NSArray        *names=[[NSFontManager sharedFontManager] availableFonts];
    NSMutableArray *result=[NSMutableArray arrayWithCapacity:[names count]];

    for(NSString *name in names)
     [result addObject:[NSFontDescriptor fontDescriptorWithFontAttributes:
        [NSDictionary dictionaryWithObject:name forKey:NSFontNameAttribute]]];
    return result;
   }
   return [query matchingFontDescriptorsWithMandatoryKeys:nil];
}

static NSString *nameOf(NSFontDescriptor *descriptor) {
   return [descriptor objectForKey:NSFontNameAttribute];
}

-(NSArray *)matchingDescriptors {
   NSMutableArray *result=[NSMutableArray array];
   NSMutableSet   *seen=[NSMutableSet set],*excluded=[NSMutableSet set];

   for(NSFontDescriptor *exclusion in _exclusionDescriptors)
    for(NSFontDescriptor *match in descriptorsMatching(exclusion))
     if(nameOf(match)!=nil)
      [excluded addObject:nameOf(match)];
   for(NSFontDescriptor *query in _queryDescriptors)
    for(NSFontDescriptor *match in descriptorsMatching(query)){
     NSString *name=nameOf(match);

     if(name!=nil && ([seen containsObject:name] || [excluded containsObject:name]))
      continue;
     if(name!=nil)
      [seen addObject:name];
     [result addObject:match];
    }
   return result;
}

-(NSArray *)matchingDescriptorsForFamily:(NSString *)family {
   NSMutableArray *result=[NSMutableArray array];
   NSSet          *members=[NSSet setWithArray:[[[NSFontManager sharedFontManager] availableMembersOfFontFamily:family] valueForKey:@"firstObject"]];

   for(NSFontDescriptor *match in [self matchingDescriptors]){
    NSString *matchFamily=[match objectForKey:NSFontFamilyAttribute];

    if([matchFamily isEqualToString:family] || (nameOf(match)!=nil && [members containsObject:nameOf(match)]))
     [result addObject:match];
   }
   return result;
}

@end

@implementation NSMutableFontCollection

-copyWithZone:(NSZone *)zone {
   return [[NSFontCollection allocWithZone:zone] _initWithQuery:_queryDescriptors exclusion:_exclusionDescriptors];
}

-(void)setQueryDescriptors:(NSArray *)descriptors {
   descriptors=[descriptors copy];
   [_queryDescriptors release];
   _queryDescriptors=descriptors;
}

-(void)setExclusionDescriptors:(NSArray *)descriptors {
   descriptors=[descriptors copy];
   [_exclusionDescriptors release];
   _exclusionDescriptors=descriptors;
}

-(void)addQueryForDescriptors:(NSArray *)descriptors {
   [self setQueryDescriptors:(_queryDescriptors!=nil)?[_queryDescriptors arrayByAddingObjectsFromArray:descriptors]:descriptors];
}

-(void)removeQueryForDescriptors:(NSArray *)descriptors {
   NSMutableArray *query=[[_queryDescriptors mutableCopy] autorelease];

   [query removeObjectsInArray:descriptors];
   [self setQueryDescriptors:query];
}

@end
