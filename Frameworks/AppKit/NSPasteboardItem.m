/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <AppKit/NSPasteboardItem.h>
#include <objc/runtime.h>

@implementation NSPasteboardItem

-init {
   _values=[[NSMutableDictionary alloc] init];
   _types=[[NSMutableArray alloc] init];
   _providers=[[NSMutableDictionary alloc] init];
   return self;
}

-(void)dealloc {
   [_values release];
   [_types release];
   [_providers release];
   [super dealloc];
}

-(NSArray *)types {
   return [[_types copy] autorelease];
}

-(NSPasteboardType)availableTypeFromArray:(NSArray *)types {
   for(NSPasteboardType type in types)
    if([_types containsObject:type])
     return type;
   return nil;
}

-(void)_addType:(NSPasteboardType)type {
   if(![_types containsObject:type])
    [_types addObject:type];
}

-(BOOL)setDataProvider:(id<NSPasteboardItemDataProvider>)dataProvider forTypes:(NSArray *)types {
   if(dataProvider==nil)
    return NO;
   for(NSPasteboardType type in types){
    [self _addType:type];
    [_providers setObject:dataProvider forKey:type];
   }
   return YES;
}

-(BOOL)_setValue:(id)value forType:(NSPasteboardType)type {
   if(value==nil || type==nil)
    return NO;
   [self _addType:type];
   [_values setObject:value forKey:type];
   [_providers removeObjectForKey:type];
   return YES;
}

-(BOOL)setData:(NSData *)data forType:(NSPasteboardType)type { return [self _setValue:data forType:type]; }
-(BOOL)setString:(NSString *)string forType:(NSPasteboardType)type { return [self _setValue:[[string copy] autorelease] forType:type]; }
-(BOOL)setPropertyList:(id)propertyList forType:(NSPasteboardType)type { return [self _setValue:propertyList forType:type]; }

/* For NSPasteboard: a type's data provider and its value, as they are. */
-(id)_dataProviderForType:(NSPasteboardType)type {
   return [_providers objectForKey:type];
}

-(id)_storedValueForType:(NSPasteboardType)type {
   return [_values objectForKey:type];
}

/* A provided type asks its provider once, when first read. */
-(id)_valueForType:(NSPasteboardType)type {
   id value=[_values objectForKey:type];
   id provider=[_providers objectForKey:type];

   if(value==nil && provider!=nil){
    [provider pasteboard:nil item:self provideDataForType:type];
    value=[_values objectForKey:type];
   }
   return value;
}

-(NSData *)dataForType:(NSPasteboardType)type {
   id value=[self _valueForType:type];

   if([value isKindOfClass:[NSData class]])
    return value;
   if([value isKindOfClass:[NSString class]])
    return [value dataUsingEncoding:NSUTF8StringEncoding];
   return (value!=nil)?[NSPropertyListSerialization dataWithPropertyList:value format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL]:nil;
}

-(NSString *)stringForType:(NSPasteboardType)type {
   id value=[self _valueForType:type];

   if([value isKindOfClass:[NSString class]])
    return value;
   if([value isKindOfClass:[NSData class]])
    return [[[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding] autorelease];
   return nil;
}

-(id)propertyListForType:(NSPasteboardType)type {
   id value=[self _valueForType:type];

   if([value isKindOfClass:[NSData class]])
    return [NSPropertyListSerialization propertyListWithData:value options:0 format:NULL error:NULL];
   return value;
}

#pragma mark NSPasteboardWriting

-(NSArray *)writableTypesForPasteboard:(NSPasteboard *)pasteboard {
   return [self types];
}

-(id)pasteboardPropertyListForType:(NSPasteboardType)type {
   return [self _valueForType:type];
}

#pragma mark NSPasteboardReading

+(NSArray *)readableTypesForPasteboard:(NSPasteboard *)pasteboard {
   return [pasteboard types];
}

-(id)initWithPasteboardPropertyList:(id)propertyList ofType:(NSPasteboardType)type {
   self=[self init];
   [self _setValue:propertyList forType:type];
   return self;
}

@end

@interface NSPasteboard (NSPasteboardItemsPrivate)
-(NSData *)_dataForType:(NSString *)type item:(NSInteger)item;
@end

/* Where an item is on a pasteboard: its index there, for the change count
   it was written or read at. Kept beside the item (an associated object),
   as NSPasteboardItem's instance variables stay as they are. */
@interface NSPasteboardItemPlace : NSObject {
@public
   NSPasteboard *_pasteboard;
   NSInteger     _index;
   NSInteger     _changeCount;
}
@end

@implementation NSPasteboardItemPlace

-(void)dealloc {
   [_pasteboard release];
   [super dealloc];
}

@end

static char placeKey;

void _NSPasteboardItemSetPlace(NSPasteboardItem *item, NSPasteboard *pasteboard, NSInteger index,
   NSInteger changeCount);
void _NSPasteboardItemSetPlace(NSPasteboardItem *item, NSPasteboard *pasteboard, NSInteger index,
   NSInteger changeCount) {
   NSPasteboardItemPlace *place=[[[NSPasteboardItemPlace alloc] init] autorelease];

   place->_pasteboard=[pasteboard retain];
   place->_index=index;
   place->_changeCount=changeCount;
   objc_setAssociatedObject(item,&placeKey,place,OBJC_ASSOCIATION_RETAIN);
}

/* The item's index on the pasteboard, -1 when it is not one of the
   pasteboard's items now (another pasteboard's, or written over since). */
NSInteger _NSPasteboardItemIndexOn(NSPasteboardItem *item, NSPasteboard *pasteboard);
NSInteger _NSPasteboardItemIndexOn(NSPasteboardItem *item, NSPasteboard *pasteboard) {
   NSPasteboardItemPlace *place=(item!=nil)?objc_getAssociatedObject(item,&placeKey):nil;

   if(place==nil || place->_pasteboard!=pasteboard || place->_changeCount!=[pasteboard changeCount])
    return -1;
   return place->_index;
}

/* The data of a pasteboard's item, read from that item when the item is
   asked for it: reading an item does not make every other application
   give what it promised. */
@interface NSPasteboardItemReader : NSObject <NSPasteboardItemDataProvider> {
   NSPasteboard *_pasteboard;
   NSInteger     _index;
}
@end

@implementation NSPasteboardItemReader

-initWithPasteboard:(NSPasteboard *)pasteboard index:(NSInteger)index {
   _pasteboard=[pasteboard retain];
   _index=index;
   return self;
}

-(void)dealloc {
   [_pasteboard release];
   [super dealloc];
}

-(void)pasteboard:(NSPasteboard *)pasteboard item:(NSPasteboardItem *)item provideDataForType:(NSPasteboardType)type {
   NSData *data=[_pasteboard _dataForType:type item:_index];

   if(data!=nil)
    [item setData:data forType:type];
}

@end

/* The pasteboard's item index, with these types (as written), its data
   read when asked. */
NSPasteboardItem *_NSPasteboardItemReadFrom(NSPasteboard *pasteboard, NSInteger index, NSArray *types,
   NSInteger changeCount);
NSPasteboardItem *_NSPasteboardItemReadFrom(NSPasteboard *pasteboard, NSInteger index, NSArray *types,
   NSInteger changeCount) {
   NSPasteboardItem       *item=[[[NSPasteboardItem alloc] init] autorelease];
   NSPasteboardItemReader *reader=[[[NSPasteboardItemReader alloc] initWithPasteboard:pasteboard index:index] autorelease];

   if([types count]>0)
    [item setDataProvider:reader forTypes:types];
   _NSPasteboardItemSetPlace(item,pasteboard,index,changeCount);
   return item;
}
