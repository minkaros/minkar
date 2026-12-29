/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#include <sys/param.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSData.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSAutoreleasePool-private.h>
#import <Foundation/NSPropertyListReader.h>
#import <Foundation/NSPropertyList.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSKeyedUnarchiver.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSPredicate.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSRaiseException.h>

#import "NSArray_placeholder.h"
#import "NSArray_concrete.h"
#import "NSEnumerator_array.h"
#import "NSEnumerator_arrayReverse.h"
#import "../NSPropertyList/NSPropertyListWriter_vintage.h"
#import "../NSScratchMemory.h"

@interface NSKeyedArchiver (PrivateToContainers)
- (void)encodeArray:(NSArray *)array forKey:(NSString *)key;
@end


@implementation NSArray 

+allocWithZone:(NSZone *)zone {
   if(self==objc_lookUpClass("NSArray"))
    return NSAllocateObject([NSArray_placeholder class],0,NULL);

   return NSAllocateObject(self,0,zone);
}

static inline id initWithArrayObjects(NSArray *self,NSArray *array,id *objects,NSUInteger count) {
   [array getObjects:objects];

   return [self initWithObjects:objects count:count];
}

/* Minkar: the objects go through a small fixed buffer, or the heap when
   they are more; they were a stack array as long as the array, which runs
   past a thread's stack when copying a large array. */
-initWithArray:(NSArray *)array {
   NSUInteger count=[array count];
   id         stackObjects[NSScratchSmallCount];
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   id         result;

   if(objects==stackObjects)
    return initWithArrayObjects(self,array,objects,count);
   if(objects==NULL){
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithArrayObjects(self,array,objects,count);
   }
   @finally {
    free(objects);
   }
   return result;
}

static inline id initWithArrayCopies(NSArray *self,NSArray *array,id *oldObjects,id *newObjects,NSUInteger count) {
   [array getObjects:oldObjects];

   NSUInteger i;
   for (i = 0; i < count; i++) {
      newObjects[i] = [oldObjects[i] copyWithZone:NULL];
   }

   self = [self initWithObjects:newObjects count:count];

   for (i = 0; i < count; i++) {
      [newObjects[i] release];
   }
   return self;
}

-initWithArray:(NSArray *)array copyItems:(BOOL)copyItems {
   if (copyItems == NO) {
      return [self initWithArray:array];
   }

   /* Minkar: the objects and their copies go through small fixed buffers,
      or the heap when they are more; they were two stack arrays as long as
      the array. */
   const NSUInteger count=[array count];
   id stackOld[NSScratchSmallCount],stackNew[NSScratchSmallCount];
   id *oldObjects=NSScratchAllocate(stackOld,sizeof(stackOld),count,sizeof(id));
   id *newObjects=NSScratchAllocate(stackNew,sizeof(stackNew),count,sizeof(id));
   id  result;

   if(oldObjects==stackOld)
    return initWithArrayCopies(self,array,oldObjects,newObjects,count);
   if(oldObjects==NULL || newObjects==NULL){
    NSScratchFree(oldObjects,stackOld);
    NSScratchFree(newObjects,stackNew);
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithArrayCopies(self,array,oldObjects,newObjects,count);
   }
   @finally {
    free(oldObjects);
    free(newObjects);
   }
   return result;
}

-initWithContentsOfFile:(NSString *)path {
    id contents = [NSPropertyListReader arrayWithContentsOfFile: path]; 

    if(contents==nil) { 
        [self dealloc]; 
        return nil; 
    } 

    return [self initWithArray: contents]; 
}

-initWithContentsOfURL:(NSURL *)url {
   if(![url isFileURL]){
    [self dealloc];
    return nil;
   }
   return [self initWithContentsOfFile:[url path]];
}

-initWithObjects:(id *)objects count:(NSUInteger)count {
   //NSInvalidAbstractInvocation();
   return nil;
}


-initWithObjects:object,... {
   va_list  arguments;
   NSUInteger i,count;
   id      *objects;

   va_start(arguments,object);
   count=1;
   while(va_arg(arguments,id)!=nil)
    count++;
   va_end(arguments);

   objects=__builtin_alloca(sizeof(id)*count);

   va_start(arguments,object);
   objects[0]=object;
   for(i=1;i<count;i++)
    objects[i]=va_arg(arguments,id);
   va_end(arguments);

   return [self initWithObjects:objects count:count];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}


-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableArray allocWithZone:zone] initWithArray:self];
}


-(Class)classForCoder {
   return objc_lookUpClass("NSArray");
}

static inline id initWithDecodedObjects(NSArray *self,NSCoder *coder,id *objects,unsigned count) {
   unsigned i;

   for(i=0;i<count;i++)
    objects[i]=[coder decodeObject];

   return [self initWithObjects:objects count:count];
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    NSArray           *array=[keyed decodeObjectForKey:@"NS.objects"];

    return [self initWithArray:array];
   }
   else {
    /* Minkar: the count is the archive's, so the objects go through a
       small fixed buffer, or the heap when they are more; they were a
       stack array that long. */
    unsigned count;
    id       stackObjects[NSScratchSmallCount];
    id      *objects;
    id       result;

    [coder decodeValueOfObjCType:@encode(int) at:&count];

    objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
    if(objects==stackObjects)
     return initWithDecodedObjects(self,coder,objects,count);
    if(objects==NULL){
     [self release];
     NSScratchRaiseNoMemory(count);
    }
    @try {
     result=initWithDecodedObjects(self,coder,objects,count);
    }
    @finally {
     free(objects);
    }
    return result;
   }
}


-(void)encodeWithCoder:(NSCoder *)coder {
  if([coder isKindOfClass:[NSKeyedArchiver class]]){
    NSKeyedArchiver *keyed=(NSKeyedArchiver *)coder;
    
    [keyed encodeArray:self forKey:@"NS.objects"];
  }
  else {
    int i,count=[self count];

    [coder encodeValueOfObjCType:@encode(int) at:&count];
    for(i=0;i<count;i++)
     [coder encodeObject:[self objectAtIndex:i]];
  }
}

+array {
   return [[[self allocWithZone:NULL] init] autorelease];
}


+arrayWithContentsOfFile:(NSString *)path {
   return [[[self allocWithZone:NULL] initWithContentsOfFile:path] autorelease];
}

+arrayWithContentsOfURL:(NSURL *)url {
   return [[[self allocWithZone:NULL] initWithContentsOfURL:url] autorelease];
}

+arrayWithObject:object {
   return [[[self allocWithZone:NULL]
      initWithObjects:&object count:1] autorelease];
}


+arrayWithObjects:object,... {
   NSUInteger i,count=0; 
   id        *objects=NULL;
   
   if(object!=nil){
    va_list  arguments;

    va_start(arguments,object);
    count=1; // include object
    while(va_arg(arguments,id)!=nil)
     count++;
    va_end(arguments);

    objects=__builtin_alloca(sizeof(id)*count);

    va_start(arguments,object);
    objects[0]=object;
    for(i=1;i<count;i++)
     objects[i]=va_arg(arguments,id);
    va_end(arguments);
   }
   
   return [[[self allocWithZone:NULL] initWithObjects:objects count:count] autorelease];
}


+arrayWithArray:(NSArray *)array {
   return [[[self allocWithZone:NULL] initWithArray:array] autorelease];
}


+arrayWithObjects:(id *)objects count:(NSUInteger)count {
   return [[[self allocWithZone:NULL] initWithObjects:objects count:count] autorelease];
}


-(NSUInteger)count {
   //NSInvalidAbstractInvocation();
   return 0;
}


-objectAtIndex:(NSUInteger)index {
   //NSInvalidAbstractInvocation();
   return nil;
}

-(void)getObjects:(id *)objects {
   NSUInteger i,count=[self count];

   for(i=0;i<count;i++)
    objects[i]=[self objectAtIndex:i];
}


-(void)getObjects:(id *)objects range:(NSRange)range {
   NSUInteger i,count=[self count],loc=range.location;

   if(NSMaxRange(range)>count)
    NSRaiseException(NSRangeException,self,_cmd,@"range %@ beyond count %d",
     NSStringFromRange(range),[self count]);

   for(i=0;i<range.length;i++)
    objects[i]=[self objectAtIndex:loc+i];
}

-(NSArray *)subarrayWithRange:(NSRange)range {
   if(NSMaxRange(range)>[self count])
    NSRaiseException(NSRangeException,self,_cmd,@"range %@ beyond count %d",
     NSStringFromRange(range),[self count]);

   return NSAutorelease(NSArray_concreteWithArrayRange(self,range));
}

-(NSUInteger)hash {
   return [self count];
}

-(BOOL)isEqual:array {
   if(self==array)
    return YES;

   if(![array isKindOfClass:objc_lookUpClass("NSArray")])
    return NO;

   return [self isEqualToArray:array];
}


-(BOOL)isEqualToArray:(NSArray *)array {
   NSInteger i,count;

   if(self==array)
    return YES;

   count=[self count];
   if(count!=[array count])
    return NO;

   for(i=0;i<count;i++)
    if(![[self objectAtIndex:i] isEqual:[array objectAtIndex:i]])
     return NO;

   return YES;
}

-(NSUInteger)indexOfObject:object {
   NSInteger i,count=[self count];

   for(i=0;i<count;i++)
    if([[self objectAtIndex:i] isEqual:object])
     return i;

   return NSNotFound;
}


-(NSUInteger)indexOfObject:object inRange:(NSRange)range {
	NSInteger i,count=[self count],loc=range.location;

    if(NSMaxRange(range)>count)
        NSRaiseException(NSRangeException,self,_cmd,@"range %@ beyond count %d",NSStringFromRange(range),[self count]);

    for(i=0;i<range.length;i++)
        if([[self objectAtIndex:loc+i] isEqual:object])
            return loc+i;
    
    return NSNotFound;
}


-(NSUInteger)indexOfObjectIdenticalTo:object {
   NSInteger i,count=[self count];

   for(i=0;i<count;i++)
    if([self objectAtIndex:i]==object)
     return i;

   return NSNotFound;
}


-(NSUInteger)indexOfObjectIdenticalTo:object inRange:(NSRange)range {
    NSInteger i,count=[self count],loc=range.location;
    
    if(NSMaxRange(range)>count)
        NSRaiseException(NSRangeException,self,_cmd,@"range %@ beyond count %d",NSStringFromRange(range),[self count]);
    
    for(i=0;i<range.length;i++)
        if([self objectAtIndex:loc+i]==object)
            return loc+i;
    
    return NSNotFound;
}

-(NSEnumerator *)objectEnumerator {
   return NSAutorelease(NSEnumerator_arrayNew(self));
}


-(NSEnumerator *)reverseObjectEnumerator {
   return NSAutorelease(NSEnumerator_arrayReverseNew(self));
}


-(NSArray *)arrayByAddingObject:object {
   return NSAutorelease(NSArray_concreteWithArrayAndObject(self,object));
}


-(NSArray *)arrayByAddingObjectsFromArray:(NSArray *)array {
   return NSAutorelease(NSArray_concreteWithArrayAndArray(self,array));
}

-(NSString *)componentsJoinedByString:(NSString *)separator {
   NSMutableString *string=[NSMutableString stringWithCapacity:256];
   NSInteger i,count=[self count];

   for(i=0;i<count;i++){
    [string appendString:[[self objectAtIndex:i] description]];
    if(i+1<count)
     [string appendString:separator];
   }
   return string;
}


-(BOOL)containsObject:object {
   return ([self indexOfObject:object]!=NSNotFound)?YES:NO;
}


-firstObjectCommonWithArray:(NSArray *)array {
   if ([array count]) { 
    NSInteger i,count=[self count];

    for(i=0;i<count;i++){
     id object=[self objectAtIndex:i];

     if([array indexOfObject:object]!=NSNotFound)
      return object;
    }
   }
   return nil;
}

-lastObject {
   NSInteger count=[self count];

   if(count==0)
    return nil;

   return [self objectAtIndex:count-1];
}

-firstObject {
    NSInteger count=[self count];
    
    if(count==0)
        return nil;
    
    return [self objectAtIndex:0];
}

-(NSArray *)sortedArrayUsingSelector:(SEL)selector {
   NSMutableArray *array=[NSMutableArray arrayWithArray:self];

   [array sortUsingSelector:selector];

   return array;
}

-(NSArray *)sortedArrayUsingFunction:(NSComparisonResult (*)(id, id, void *))function
   context:(void *)context {
   NSMutableArray *array=[NSMutableArray arrayWithArray:self];

   [array sortUsingFunction:function context:context];

   return array;
}

// An XML property list, as on the reference platform (readers there and
// here expect XML; the old text format keeps numbers only as strings). NO
// when the contents are not all property list objects.
-(BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically {
   NSData *data = [NSPropertyListSerialization dataWithPropertyList:self
       format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];

   return data != nil && [data writeToFile:path atomically:atomically];
}

-(BOOL)writeToURL:(NSURL *)aURL atomically:(BOOL)atomically {
	if ([aURL isFileURL]) {
		return [self writeToFile:[aURL path] atomically:atomically];
	}
	else {
		return NO;
	}
}

// The same XML property list, written atomically; the error says why not.
-(BOOL)writeToURL:(NSURL *)url error:(NSError **)error {
   NSData *data = [NSPropertyListSerialization dataWithPropertyList:self
       format:NSPropertyListXMLFormat_v1_0 options:0 error:error];

   return data != nil && [data writeToURL:url options:NSDataWritingAtomic error:error];
}


-(void)makeObjectsPerformSelector:(SEL)selector {
	NSInteger i, count = [self count];
	
	for (i = 0; i < count; i++)
		[[self objectAtIndex:i] performSelector:selector];
}


-(void)makeObjectsPerformSelector:(SEL)selector withObject:object {
	NSInteger i, count = [self count];
	
	for (i = 0; i < count; i++)
		[[self objectAtIndex:i] performSelector:selector withObject:object];
}

-(NSString *)description {
   return [NSPropertyListWriter_vintage stringWithPropertyList:self];
}

/* Minkar: as the documentation says, the array as a property list, like
   description, each element that has descriptionWithLocale: described with
   the locale (an NSLocale or a dictionary of its settings); at an indent,
   each level deeper by the description's own step. */
-(NSString *)descriptionWithLocale:(id)locale {
   return [self descriptionWithLocale:locale indent:0];
}

-(NSString *)descriptionWithLocale:(id)locale indent:(NSUInteger)indent {
   return [NSPropertyListWriter_vintage stringWithPropertyList:self locale:locale indent:indent];
}

-(NSArray *)filteredArrayUsingPredicate:(NSPredicate *)predicate {
   NSInteger             i,count=[self count];
   NSMutableArray *result=[NSMutableArray arrayWithCapacity:count];
   
   for(i=0;i<count;i++){
    id check=[self objectAtIndex:i];
    
    if([predicate evaluateWithObject:check])
     [result addObject:check];
   }
    
   return result;
}

-(NSArray *)sortedArrayUsingDescriptors:(NSArray *)descriptors {
   NSMutableArray *result=[NSMutableArray arrayWithArray:self];
   
   [result sortUsingDescriptors:descriptors];
   
   return result;
}

#if 0
// untested
-(NSArray *)objectsAtIndexes:(NSIndexSet *)indexes {
   NSUInteger i,count=[indexes count];
   NSUInteger buffer[count];
   id       objects[count];

   count=[indexes getIndexes:buffer maxCount:count inIndexRange:NULL];
//  getObjects:range: would make more sense
   for(i=0;i<count;i++)
    objects[i]=[self objectAtIndex:buffer[i]];
   
   return [NSArray arrayWithObjects:objects count:count];
}
#endif

-(NSArray *)objectsAtIndexes:(NSIndexSet*)indexes
{
	NSUInteger idx=[indexes firstIndex];
	id ret=[NSMutableArray array];
	while(idx!=NSNotFound)
	{
		[ret addObject:[self objectAtIndex:idx]];
		idx=[indexes indexGreaterThanIndex:idx];
	}
	return ret;
}

// Minkar: the mutations pointer is a slot of the state that never changes
// (it pointed at the object, whose isa word changes whenever another thread
// retains or releases it: the retain count is in the non-pointer isa). A
// subclass that changes its count between two calls is reported mutated;
// mutable subclasses with their own storage override this with a counter.
OBJC_EXPORT void objc_enumerationMutation(id collection);

-(NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)stackbuf count:(NSUInteger)length;
{
	NSUInteger count=[self count];
	NSInteger numObjects;
	NSInteger i=state->extra[0];
	NSInteger j=0;

	if(state->state==0){
		state->state=1;
		state->extra[1]=count;
		state->mutationsPtr=&state->extra[2];
	}
	else if(count!=state->extra[1]){
		objc_enumerationMutation(self);
		state->extra[1]=count;
	}

	numObjects=(count>state->extra[0]) ? MIN(count-state->extra[0], length) : 0;
	state->itemsPtr=stackbuf;

	for(j=0; j<numObjects; j++, i++)
	{
		state->itemsPtr[j]=[self objectAtIndex:i];
	}

	state->extra[0]+=numObjects;

	return numObjects;
}

/* Minkar: a property list file read with the error that kept it from
   being read, or that it was not an NSArray (API 19). */
-(instancetype)initWithContentsOfURL:(NSURL *)url error:(NSError **)error {
   NSData *data=[NSData dataWithContentsOfURL:url options:0 error:error];
   id contents;

   if(data==nil){
    [self dealloc];
    return nil;
   }
   contents=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:error];
   if(contents==nil || ![contents isKindOfClass:[NSArray class]]){
    if(contents!=nil && error!=NULL)
     *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObject:url forKey:NSURLErrorKey]];
    [self dealloc];
    return nil;
   }
   return [self initWithArray: contents];
}

+(instancetype)arrayWithContentsOfURL:(NSURL *)url error:(NSError **)error {
   return [[[self allocWithZone:NULL] initWithContentsOfURL:url error:error] autorelease];
}

@end

// A collection mutated during a for-in loop raises NSGenericException, as
// on macOS. Minkar: Foundation defined its own objc_enumerationMutation,
// which libobjc also exports, so which one a program reached depended on
// link order (libobjc's aborts); the handler is now installed in libobjc.
OBJC_EXPORT void objc_setEnumerationMutationHandler(void (*handler)(id));

static void NSEnumerationMutationHandler(id collection)
{
	[NSException raise:NSGenericException format:@"*** Collection <%@: %p> was mutated while being enumerated.", [collection class], collection];
}

__attribute__((constructor)) static void NSInstallEnumerationMutationHandler(void)
{
	objc_setEnumerationMutationHandler(NSEnumerationMutationHandler);
}

#import <Foundation/NSCFTypeID.h>

@implementation NSArray (CFTypeID)

- (unsigned) _cfTypeID
{
   return kNSCFTypeArray;
}

@end
