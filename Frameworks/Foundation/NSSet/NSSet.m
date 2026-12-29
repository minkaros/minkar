/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <Foundation/NSSet.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSEnumerator.h>
#import <Foundation/NSKeyedUnarchiver.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSSet_placeholder.h>
#import <Foundation/NSSet_concrete.h>
#import <Foundation/NSAutoreleasePool-private.h>
#import <Foundation/NSPredicate.h>
#import "../NSScratchMemory.h"


@interface NSKeyedArchiver (PrivateToContainers)
- (void)encodeArray:(NSArray *)array forKey:(NSString *)key;
@end


@implementation NSSet

+allocWithZone:(NSZone *)zone {
   if(self==[NSSet class])
    return NSAllocateObject([NSSet_placeholder class],0,NULL);

   return NSAllocateObject(self,0,zone);
}

-init {
   return [self initWithObjects:NULL count:0];
}

-initWithObjects:(id *)objects count:(NSUInteger)count {
   NSInvalidAbstractInvocation();
   return nil;
}

static inline id initWithArrayObjects(NSSet *self,NSArray *array,id *objects,NSUInteger count) {
   [array getObjects:objects];

   return [self initWithObjects:objects count:count];
}

/* Minkar: the array's objects go through a small fixed buffer, or the
   heap when they are more; they were a stack array as long as the array. */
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

/* The set's objects, as many as it counts and no more: an enumerator that
   gave more wrote past the array. */
static inline NSUInteger getSetObjects(NSSet *set,id *objects,NSUInteger count) {
   NSEnumerator *state=[set objectEnumerator];
   NSUInteger    i;
   id            object;

   for(i=0;i<count && (object=[state nextObject])!=nil;i++)
    objects[i]=object;
   return i;
}

static inline id initWithSetObjects(NSSet *self,NSSet *set,id *objects,NSUInteger count) {
   count=getSetObjects(set,objects,count);

   return [self initWithObjects:objects count:count];
}

/* Minkar: the set's objects go through a small fixed buffer, or the heap
   when they are more; they were a stack array as long as the set. */
-initWithSet:(NSSet *)set {
   NSUInteger count=[set count];
   id         stackObjects[NSScratchSmallCount];
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   id         result;

   if(objects==stackObjects)
    return initWithSetObjects(self,set,objects,count);
   if(objects==NULL){
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithSetObjects(self,set,objects,count);
   }
   @finally {
    free(objects);
   }
   return result;
}

static inline id initWithSetCopies(NSSet *self,NSSet *set,BOOL copyItems,id *objects,NSUInteger count);

/* Minkar: the set's objects and their copies go through a small fixed
   buffer, or the heap when they are more; they were a stack array as long
   as the set. */
-initWithSet:(NSSet *)set copyItems:(BOOL)copyItems {
   NSUInteger count=[set count];
   id         stackObjects[NSScratchSmallCount];
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   id         result;

   if(objects==stackObjects)
    return initWithSetCopies(self,set,copyItems,objects,count);
   if(objects==NULL){
    [self release];
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=initWithSetCopies(self,set,copyItems,objects,count);
   }
   @finally {
    free(objects);
   }
   return result;
}

static inline id initWithSetCopies(NSSet *self,NSSet *set,BOOL copyItems,id *objects,NSUInteger count) {
   NSUInteger i;

   count=getSetObjects(set,objects,count);

   if(copyItems){
    for(i=0;i<count;i++)
     objects[i]=[objects[i] copyWithZone:NULL];
   }

   self=[self initWithObjects:objects count:count];

   if(copyItems){
    for(i=0;i<count;i++)
     [objects[i] release];
   }

   return self;
}

-initWithObjects:first,... {
   va_list  arguments;
   NSUInteger i,count;
   id      *objects;

   va_start(arguments,first);
   count=1;
   while(va_arg(arguments,id)!=nil)
    count++;
   va_end(arguments);

   objects=__builtin_alloca(sizeof(id)*count);

   va_start(arguments,first);
   objects[0]=first;
   for(i=1;i<count;i++)
    objects[i]=va_arg(arguments,id);
   va_end(arguments);

   return [self initWithObjects:objects count:count];
}

+set {
   return NSAutorelease(NSSet_concreteNew(NULL,NULL,0));
}

static inline NSSet *setWithArrayObjects(NSArray *array,id *objects,NSUInteger count) {
   [array getObjects:objects];

   return NSAutorelease(NSSet_concreteNew(NULL,objects,count));
}

/* Minkar: the array's objects go through a small fixed buffer, or the
   heap when they are more; they were a stack array as long as the array. */
+setWithArray:(NSArray *)array {
   NSUInteger count=[array count];
   id         stackObjects[NSScratchSmallCount];
   id        *objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   NSSet     *result;

   if(objects==stackObjects)
    return setWithArrayObjects(array,objects,count);
   if(objects==NULL)
    NSScratchRaiseNoMemory(count);
   @try {
    result=setWithArrayObjects(array,objects,count);
   }
   @finally {
    free(objects);
   }
   return result;
}

+setWithSet:(NSSet *)set {
   return [self setWithArray:[set allObjects]];
}

+setWithObject:object {
   return NSAutorelease(NSSet_concreteNew(NULL,&object,1));
}

+setWithObjects:first,... {
   va_list  arguments;
   NSUInteger i,count;
   id      *objects;

   va_start(arguments,first);
   count=1;
   while(va_arg(arguments,id)!=nil)
    count++;
   va_end(arguments);

   objects=__builtin_alloca(sizeof(id)*count);

   va_start(arguments,first);
   objects[0]=first;
   for(i=1;i<count;i++)
    objects[i]=va_arg(arguments,id);

   va_end(arguments);

   return NSAutorelease(NSSet_concreteNew(NULL,objects,count));
}

+setWithObjects:(id *)objects count:(NSUInteger)count {
   return NSAutorelease(NSSet_concreteNew(NULL,objects,count));
}

-(NSSet *)setByAddingObject:object {
   id result=[[self mutableCopy] autorelease];
   
   [result addObject:object];
   
   return result;
}

-(NSSet *)setByAddingObjectsFromSet:(NSSet*)other {
	id result=[[self mutableCopy] autorelease];
    
	[result unionSet:other];

	return result;
}

-(NSSet *)setByAddingObjectsFromArray:(NSArray *)array {
	id result=[[self mutableCopy] autorelease];
    
	[result unionSet:[NSSet setWithArray:array]];

	return result;
}

-(Class)classForCoder {
   return objc_lookUpClass("NSSet");
}

static inline id initWithDecodedObjects(NSSet *self,NSCoder *coder,id *objects,unsigned count) {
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
    id      *objects,result;

    [coder decodeValueOfObjCType:@encode(unsigned) at:&count];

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
    
     [keyed encodeArray:[self allObjects] forKey:@"NS.objects"];
   }
   else {
    // FIXME: 64-bit
    unsigned      count=(unsigned)[self count];
    NSEnumerator *state=[self objectEnumerator];
    id            object;

    [coder encodeValueOfObjCType:@encode(unsigned) at:&count];

    while((object=[state nextObject])!=nil)
     [coder encodeObject:object];
   }
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableSet allocWithZone:zone] initWithSet:self];
}

-member:object {
   NSInvalidAbstractInvocation();
   return nil;
}

-(NSUInteger)count {
   NSInvalidAbstractInvocation();
   return 0;
}

-(NSEnumerator *)objectEnumerator {
   NSInvalidAbstractInvocation();
   return nil;
}

-(NSUInteger)hash {
	return [self count];
}

-(BOOL)isEqual:other {
   if(self==other)
    return YES;

   if(![other isKindOfClass:[NSSet class]])
    return NO;

   return [self isEqualToSet:other];
}

-(BOOL)isEqualToSet:(NSSet *)other {
   NSEnumerator *state;
   id            object;

   if(self==other)
    return YES;

   if([self count]!=[other count])
    return NO;

   state=[self objectEnumerator];
   while((object=[state nextObject])!=nil)
    if([other member:object]==nil)
     return NO;

   return YES;
}

-(NSArray *)allObjects {
   return [[self objectEnumerator] allObjects];
}

-(BOOL)containsObject:object {
   return ([self member:object]!=nil);
}

-(BOOL)isSubsetOfSet:(NSSet *)other {
   NSEnumerator *state=[self objectEnumerator];
   id            object;

   while((object=[state nextObject])!=nil)
    if([other member:object]==nil)
     return NO;

   return YES;
}

-(BOOL)intersectsSet:(NSSet *)set {
   NSEnumerator *state=[self objectEnumerator];
   id            object;

   while((object=[state nextObject])!=nil)
    if([set member:object]!=nil)
     return YES;

   return NO;
}

-(void)makeObjectsPerformSelector:(SEL)selector {
   NSEnumerator *state=[self objectEnumerator];
   id            object;

   while((object=[state nextObject])!=nil)
    [object performSelector:selector];
}

-(void)makeObjectsPerformSelector:(SEL)selector withObject:argument {
   NSEnumerator *state=[self objectEnumerator];
   id            object;

   while((object=[state nextObject])!=nil)
    [object performSelector:selector withObject:argument];
}

-anyObject {
   return [[self objectEnumerator] nextObject];
}

-(NSString *)description {
   NSMutableString *result=[NSMutableString string];
   id objects=[self objectEnumerator];
   id next;
   NSInteger i,count=[self count];

   [result appendFormat:@"<%@: 0x%x> (",object_getClass(self),self];
   for(i=0;(next=[objects nextObject])!=nil;i++){
    [result appendFormat:@"%@",next];
    if(i+1<count)
     [result appendFormat:@", "];
   }

   [result appendFormat:@")"];

   return result;
}

-(NSString *)descriptionWithLocale:(NSDictionary *)locale {
   return nil;
}

-(NSSet *)filteredSetUsingPredicate:(NSPredicate *)predicate {
    NSMutableSet *result=[NSMutableSet setWithCapacity:[self count]];
    
    for (id obj in self)
    {
        if ([predicate evaluateWithObject:obj])
            [result addObject:obj];
    }
    
    return result;
}

// Minkar: the mutations pointer is a slot of the state that never changes
// (it pointed at the object, whose isa word changes whenever another thread
// retains or releases it: the retain count is in the non-pointer isa). A
// subclass whose count changes between two calls is reported mutated.
OBJC_EXPORT void objc_enumerationMutation(id collection);

-(NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)stackbuf count:(NSUInteger)length;
{
	NSInteger i;
	NSUInteger count=[self count];
	state->itemsPtr=stackbuf;
	
	if(!state->state){
		state->state=(unsigned long)[self objectEnumerator];
		state->extra[0]=count;
		state->mutationsPtr=&state->extra[1];
	}
	else if(count!=state->extra[0]){
		objc_enumerationMutation(self);
		state->extra[0]=count;
	}

	id en=(id)state->state;
	
	for(i=0; i<length; i++)
	{
		state->itemsPtr[i]=[en nextObject];
		if(!state->itemsPtr[i])
			return i;
	}

	return i;
	
}

@end

#import <Foundation/NSCFTypeID.h>

@implementation NSSet (CFTypeID)

- (unsigned) _cfTypeID
{
   return kNSCFTypeSet;
}

@end
