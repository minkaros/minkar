/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <stdlib.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSMutableDictionary_mapTable.h>
#import <Foundation/NSDictionary_mapTable.h>
#import <Foundation/NSEnumerator_dictionaryObjects.h>
#import <Foundation/NSPropertyListReader.h>
#import <Foundation/NSPropertyList.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSKeyedUnarchiver.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSAutoreleasePool.h>

#import "../NSPropertyList/NSPropertyListWriter_vintage.h"
#import "../NSScratchMemory.h"

@interface NSKeyedArchiver (PrivateToContainers)
- (void)encodeArray:(NSArray *)array forKey:(NSString *)key;
@end


@implementation NSDictionary

+allocWithZone:(NSZone *)zone {
   if(self==objc_lookUpClass("NSDictionary"))
    return NSAllocateObject([NSDictionary_mapTable class],0,zone);

   return NSAllocateObject(self,0,zone);
}


-initWithObjects:(id *)objects forKeys:(id *)keys count:(NSUInteger)count {
   NSInvalidAbstractInvocation();
   return nil;
}

static inline id initWithArrays(NSDictionary *self,NSArray *objectArray,NSArray *keyArray,id *objects,id *keys,NSUInteger count) {
   [objectArray getObjects:objects];
   [keyArray getObjects:keys];

   return [self initWithObjects:objects forKeys:keys count:count];
}

/* Minkar: the objects and keys go through small fixed buffers, or the
   heap when they are more; they were two stack arrays as long as the
   objects. Arrays of different counts raise NSInvalidArgumentException,
   as the documentation says: more keys than objects were written past
   the keys' array. */
-initWithObjects:(NSArray *)objectArray forKeys:(NSArray *)keyArray {
   NSUInteger count=[objectArray count];
   id         stackObjects[NSScratchSmallCount],stackKeys[NSScratchSmallCount];
   id        *objects,*keys,result;

   if([keyArray count]!=count){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"-[NSDictionary initWithObjects:forKeys:]: count of objects (%lu) differs from count of keys (%lu)",(unsigned long)count,(unsigned long)[keyArray count]];
   }
   objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   keys=NSScratchAllocate(stackKeys,sizeof(stackKeys),count,sizeof(id));
   if(objects==stackObjects)
    return initWithArrays(self,objectArray,keyArray,objects,keys,count);
   if(objects==NULL || keys==NULL){
    NSScratchFree(objects,stackObjects);
    NSScratchFree(keys,stackKeys);
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithArrays(self,objectArray,keyArray,objects,keys,count);
   }
   @finally {
    free(objects);
    free(keys);
   }
   return result;
}

static inline id initWithEntries(NSDictionary *self,NSDictionary *dictionary,id *objects,id *keys,NSUInteger count) {
   [dictionary getObjects:objects andKeys:keys];

   return [self initWithObjects:objects forKeys:keys count:count];
}

/* Minkar: the entries go through small fixed buffers, or the heap when
   they are more; they were two stack arrays as long as the dictionary,
   which runs past a thread's stack when copying a large one. */
-initWithDictionary:(NSDictionary *)dictionary {
   NSUInteger count=[dictionary count];
   id         stackKeys[NSScratchSmallCount],stackObjects[NSScratchSmallCount];
   id        *keys=NSScratchAllocate(stackKeys,sizeof(stackKeys),count,sizeof(id));
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   id         result;

   if(keys==stackKeys)
    return initWithEntries(self,dictionary,objects,keys,count);
   if(keys==NULL || objects==NULL){
    NSScratchFree(keys,stackKeys);
    NSScratchFree(objects,stackObjects);
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithEntries(self,dictionary,objects,keys,count);
   }
   @finally {
    free(keys);
    free(objects);
   }
   return result;
}

static inline id initWithEntryCopies(NSDictionary *self,NSDictionary *dictionary,BOOL copyItems,id *objects,id *keys,NSUInteger count);

/* Minkar: the entries and their copies go through small fixed buffers, or
   the heap when they are more; they were two stack arrays as long as the
   dictionary. */
-initWithDictionary:(NSDictionary *)dictionary copyItems:(BOOL)copyItems {
   NSUInteger count=[dictionary count];
   id         stackKeys[NSScratchSmallCount],stackObjects[NSScratchSmallCount];
   id        *keys=NSScratchAllocate(stackKeys,sizeof(stackKeys),count,sizeof(id));
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   id         result;

   if(keys==stackKeys)
    return initWithEntryCopies(self,dictionary,copyItems,objects,keys,count);
   if(keys==NULL || objects==NULL){
    NSScratchFree(keys,stackKeys);
    NSScratchFree(objects,stackObjects);
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithEntryCopies(self,dictionary,copyItems,objects,keys,count);
   }
   @finally {
    free(keys);
    free(objects);
   }
   return result;
}

static inline id initWithEntryCopies(NSDictionary *self,NSDictionary *dictionary,BOOL copyItems,id *objects,id *keys,NSUInteger count) {
   NSUInteger i;

   [dictionary getObjects:objects andKeys:keys];

   if(copyItems){
    for(i=0;i<count;i++){
     keys[i]=[keys[i] copyWithZone:NULL];
     objects[i]=[objects[i] copyWithZone:NULL];
    }
   }

   [self initWithObjects:objects forKeys:keys count:count];

   if(copyItems){
    for(i=0;i<count;i++){
     [keys[i] release];
     [objects[i] release];
    }
   }

   return self;
}

-initWithObjectsAndKeys:first,... {
   va_list    arguments;
   NSUInteger count=0,capacity=8;
   id        *objects=malloc(sizeof(id)*capacity),*keys=malloc(sizeof(id)*capacity);
   id         object=first,result;

   /* Minkar: value and key pairs up to the first nil value (a nil first
      value is an empty dictionary), as on the reference platform; the
      count included a nil first value and read past the list's end. */
   va_start(arguments,first);
   while(object!=nil){
    id key=va_arg(arguments,id);

    if(key==nil)
     break;
    if(count==capacity){
     capacity*=2;
     objects=realloc(objects,sizeof(id)*capacity);
     keys=realloc(keys,sizeof(id)*capacity);
    }
    objects[count]=object;
    keys[count]=key;
    count++;
    object=va_arg(arguments,id);
   }
   va_end(arguments);

   result=[self initWithObjects:objects forKeys:keys count:count];
   free(objects);
   free(keys);
   return result;
}

-initWithContentsOfFile:(NSString *)path {
   NSDictionary *contents=[NSPropertyListReader dictionaryWithContentsOfFile:path];

   if(contents==nil){
    [self dealloc];
    return nil;
   }

   return [self initWithDictionary:contents];
}

-initWithContentsOfURL:(NSURL *)url {
	if ([url isFileURL]) { 
		return [self initWithContentsOfFile:[url path]];
	} else {
		NSError* error = nil;
		NSData* data = [NSData dataWithContentsOfURL:url options:0 error: &error];
		NSDictionary* dict = nil;
		if (data && [data length] > 0) {
			dict = [NSPropertyListReader propertyListFromData: data];
		}
		if (dict) {
			return [self initWithDictionary: dict];
		} else {
			[self dealloc];
			return nil;
		}
	}
}

+dictionary {
   return [[[self allocWithZone:NULL] init] autorelease];
}

+dictionaryWithObjects:(NSArray *)objects forKeys:(NSArray *)keys {
   return [[[self allocWithZone:NULL] initWithObjects:objects forKeys:keys] autorelease];
}


+dictionaryWithObjects:(id *)objects forKeys:(id *)keys count:(NSUInteger)count {
   return [[[self allocWithZone:NULL] initWithObjects:objects forKeys:keys count:count] autorelease];
}


+dictionaryWithDictionary:(NSDictionary *)other {
   return [[[self allocWithZone:NULL] initWithDictionary:other] autorelease];
}

+dictionaryWithObjectsAndKeys:first,... {
   va_list    arguments;
   NSUInteger count=0,capacity=8;
   id        *objects=malloc(sizeof(id)*capacity),*keys=malloc(sizeof(id)*capacity);
   id         object=first,result;

   /* Minkar: value and key pairs up to the first nil value (a nil first
      value is an empty dictionary), as on the reference platform; the
      count included a nil first value and read past the list's end. */
   va_start(arguments,first);
   while(object!=nil){
    id key=va_arg(arguments,id);

    if(key==nil)
     break;
    if(count==capacity){
     capacity*=2;
     objects=realloc(objects,sizeof(id)*capacity);
     keys=realloc(keys,sizeof(id)*capacity);
    }
    objects[count]=object;
    keys[count]=key;
    count++;
    object=va_arg(arguments,id);
   }
   va_end(arguments);

   result=[[[self allocWithZone:NULL] initWithObjects:objects forKeys:keys count:count] autorelease];
   free(objects);
   free(keys);
   return result;
}

+dictionaryWithObject:object forKey:key {
   return [[[self allocWithZone:NULL] initWithObjects:&object forKeys:&key count:1] autorelease];
}

+dictionaryWithContentsOfFile:(NSString *)path {
   return [[[self allocWithZone:NULL] initWithContentsOfFile:path] autorelease];
}

+dictionaryWithContentsOfURL:(NSURL *)url {
   return [[[self allocWithZone:NULL] initWithContentsOfURL:url] autorelease];
}


-copy {
   return [self retain];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-mutableCopy {
   return [[NSMutableDictionary allocWithZone:NULL] initWithDictionary:self];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableDictionary allocWithZone:zone] initWithDictionary:self];
}

-(Class)classForCoder {
   return objc_lookUpClass("NSDictionary");
}

static inline id initWithDecodedEntries(NSDictionary *self,NSCoder *coder,id *keys,id *values,unsigned count) {
   unsigned i;

   for(i=0;i<count;i++){
    keys[i]=[coder decodeObject];
    values[i]=[coder decodeObject];
   }

   return [self initWithObjects:values forKeys:keys count:count];
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    NSArray           *keys=[keyed decodeObjectForKey:@"NS.keys"];
    NSArray           *objects=[keyed decodeObjectForKey:@"NS.objects"];

    return [self initWithObjects:objects forKeys:keys];
   }
   else {
    /* Minkar: the count is the archive's, so the entries go through small
       fixed buffers, or the heap when they are more; they were two stack
       arrays that long. */
    unsigned count;
    id       stackKeys[NSScratchSmallCount],stackValues[NSScratchSmallCount];
    id      *keys,*values,result;

    [coder decodeValueOfObjCType:@encode(int) at:&count];
    keys=NSScratchAllocate(stackKeys,sizeof(stackKeys),count,sizeof(id));
    values=NSScratchAllocate(stackValues,sizeof(stackValues),count,sizeof(id));
    if(keys==stackKeys)
     return initWithDecodedEntries(self,coder,keys,values,count);
    if(keys==NULL || values==NULL){
     NSScratchFree(keys,stackKeys);
     NSScratchFree(values,stackValues);
     [self release];
     NSScratchRaiseNoMemory(count);
    }
    @try {
     result=initWithDecodedEntries(self,coder,keys,values,count);
    }
    @finally {
     free(keys);
     free(values);
    }
    return result;
   }
}

-(void)encodeWithCoder:(NSCoder *)coder {
  if([coder isKindOfClass:[NSKeyedArchiver class]]){
    NSKeyedArchiver *keyed=(NSKeyedArchiver *)coder;

    [keyed encodeArray:[self allKeys] forKey:@"NS.keys"];
    [keyed encodeArray:[self allValues] forKey:@"NS.objects"];
  }
  else {
   NSEnumerator *state=[self keyEnumerator];
   int      count=[self count];
   id            key;

   [coder encodeValueOfObjCType:@encode(int) at:&count];

   while((key=[state nextObject])!=nil){
    id value=[self objectForKey:key];

    [coder encodeObject:key];
    [coder encodeObject:value];
   }
  }
}

-objectForKey:key {
   //NSInvalidAbstractInvocation();
   return nil;
}

-(NSUInteger)count {
   //NSInvalidAbstractInvocation();
   return 0;
}

-(NSEnumerator *)keyEnumerator {
   //NSInvalidAbstractInvocation();
   return nil;
}

-(NSEnumerator *)objectEnumerator {
   return [[[NSEnumerator_dictionaryObjects allocWithZone:NULL]
                             initWithDictionary:self] autorelease];
}

-(void)getObjects:(id *)objects andKeys:(id *)keys {
   [self getObjects:objects andKeys:keys count:[self count]];
}

-(void)getObjects:(id *)objects andKeys:(id *)keys count:(NSUInteger)count {
   NSEnumerator *state=[self keyEnumerator];
   id            key;
   NSUInteger    i;

   for(i=0;i<count && (key=[state nextObject])!=nil;i++){
    if(objects!=NULL)
     objects[i]=[self objectForKey:key];
    if(keys!=NULL)
     keys[i]=key;
   }
}

-(NSUInteger)hash {
   return [self count];
}

-(BOOL)isEqual:other {
   if(self==other)
    return YES;

   if(![other isKindOfClass:objc_lookUpClass("NSDictionary")])
    return NO;

   return [self isEqualToDictionary:other];
}

-(BOOL)isEqualToDictionary:(NSDictionary *)dictionary {
   NSEnumerator *keys;
   id            key;

   if(self==dictionary)
    return YES;

   if([self count]!=[dictionary count])
    return NO;

   keys=[self keyEnumerator];
   while((key=[keys nextObject])!=nil){
    id value=[self objectForKey:key];
    id otherValue=[dictionary objectForKey:key];

    if(otherValue==nil)
     return NO;
    if(![value isEqual:otherValue])
     return NO;
   }

   return YES;
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)stackbuf count:(NSUInteger)len
{
	return [[self allKeys]countByEnumeratingWithState:state objects:stackbuf count:len];
}

static inline NSArray *arrayOfEntries(NSDictionary *self,BOOL wantKeys,id *objects,id *keys,NSUInteger count) {
   [self getObjects:objects andKeys:keys];

   return [[[NSArray allocWithZone:NULL] initWithObjects:wantKeys?keys:objects count:count] autorelease];
}

/* Minkar: the keys or the objects, through small fixed buffers, or the
   heap when they are more; they were two stack arrays as long as the
   dictionary. */
static inline NSArray *allEntries(NSDictionary *self,BOOL wantKeys) {
   NSUInteger count=[self count];
   id         stackKeys[NSScratchSmallCount],stackObjects[NSScratchSmallCount];
   id        *keys=NSScratchAllocate(stackKeys,sizeof(stackKeys),count,sizeof(id));
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   NSArray   *result;

   if(keys==stackKeys)
    return arrayOfEntries(self,wantKeys,objects,keys,count);
   if(keys==NULL || objects==NULL){
    NSScratchFree(keys,stackKeys);
    NSScratchFree(objects,stackObjects);
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=arrayOfEntries(self,wantKeys,objects,keys,count);
   }
   @finally {
    free(keys);
    free(objects);
   }
   return result;
}

-(NSArray *)allKeys {
   return allEntries(self,YES);
}

-(NSArray *)allKeysForObject:object {
   NSMutableArray *result=[NSMutableArray array];
   NSEnumerator   *state=[self keyEnumerator];
   id              key;

   while((key=[state nextObject])!=nil){
    id check=[self objectForKey:key];

    /* Equal objects, as the API documents (isEqual:), not the same one. */
    if(check==object || [check isEqual:object])
     [result addObject:key];
   }

   return result;
}

- (NSArray *) keysSortedByValueUsingSelector: (SEL)selector
        { // there is probably a faster implementation, but at least this is easy to understand.
        NSMutableArray * result = nil;
        NSAutoreleasePool * pool = [NSAutoreleasePool new];
        NSArray * values = [[self allValues] sortedArrayUsingSelector: selector];
        id value;
        NSEnumerator * de = [values objectEnumerator];
        result = [NSMutableArray array];
        while((value = [de nextObject]))
                {
                [result addObjectsFromArray: [self allKeysForObject: value]];
                }
        result = [result copy];
        [pool release];
        return [result autorelease];
        }

-(NSArray *)allValues {
   return allEntries(self,NO);
}

-(NSArray *)objectsForKeys:(NSArray *)keys notFoundMarker:marker {
   NSMutableArray *result=[NSMutableArray arrayWithCapacity:[keys count]];
   NSInteger             i,count=[keys count];

   for(i=0;i<count;i++){
    id object=[self objectForKey:[keys objectAtIndex:i]];

    if(object==nil)
     object=marker;

    [result addObject:object];
   }

   return result;
}

// An XML property list, as on the reference platform (readers there and
// here expect XML; the old text format keeps numbers only as strings). NO
// when the contents are not all property list objects.
-(BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically {
   NSData *data = [NSPropertyListSerialization dataWithPropertyList:self
       format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];

   return data != nil && [data writeToFile:path atomically:atomically];
}

-(BOOL)writeToURL:(NSURL *)url atomically:(BOOL)atomically {
   if([url isFileURL])
    return [self writeToFile:[url path] atomically:atomically];

   return NO;
}

// The same XML property list, written atomically; the error says why not.
-(BOOL)writeToURL:(NSURL *)url error:(NSError **)error {
   NSData *data = [NSPropertyListSerialization dataWithPropertyList:self
       format:NSPropertyListXMLFormat_v1_0 options:0 error:error];

   return data != nil && [data writeToURL:url options:NSDataWritingAtomic error:error];
}

-(NSString *)description {
   return [NSPropertyListWriter_vintage stringWithPropertyList:self];
}

-(NSString *)descriptionInStringsFileFormat {
   NSUnimplementedMethod();
   return nil;
}

/* Minkar: as the documentation says, the dictionary as a property list,
   like description (its keys in order), each value that has
   descriptionWithLocale: described with the locale (an NSLocale or a
   dictionary of its settings); at an indent, each level deeper by the
   description's own step. Every kind of dictionary (the map table one
   too) inherits it. */
-(NSString *)descriptionWithLocale:locale {
   return [self descriptionWithLocale:locale indent:0];
}

-(NSString *)descriptionWithLocale:locale indent:(NSUInteger)indent {
   return [NSPropertyListWriter_vintage stringWithPropertyList:self locale:locale indent:indent];
}


/* Minkar: a property list file read with the error that kept it from
   being read, or that it was not a NSDictionary (API 19). */
-(instancetype)initWithContentsOfURL:(NSURL *)url error:(NSError **)error {
   NSData *data=[NSData dataWithContentsOfURL:url options:0 error:error];
   id contents;

   if(data==nil){
    [self dealloc];
    return nil;
   }
   contents=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:error];
   if(contents==nil || ![contents isKindOfClass:[NSDictionary class]]){
    if(contents!=nil && error!=NULL)
     *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObject:url forKey:NSURLErrorKey]];
    [self dealloc];
    return nil;
   }
   return [self initWithDictionary: contents];
}

+(instancetype)dictionaryWithContentsOfURL:(NSURL *)url error:(NSError **)error {
   return [[[self allocWithZone:NULL] initWithContentsOfURL:url error:error] autorelease];
}

@end

#import <Foundation/NSCFTypeID.h>

@implementation NSDictionary (CFTypeID)

- (unsigned) _cfTypeID
{
   return kNSCFTypeDictionary;
}

@end
