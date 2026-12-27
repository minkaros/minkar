/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSMutableIndexSet.h>
#import <Foundation/NSString.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSCoder.h> 
#import <Foundation/NSKeyedUnarchiver.h> 
#import <Foundation/NSException.h>
#import <Foundation/NSNumber.h>

#include <string.h>

@implementation NSIndexSet

+indexSetWithIndexesInRange:(NSRange)range {
   return [[[self allocWithZone:NULL] initWithIndexesInRange:range] autorelease];
}

+indexSetWithIndex:(NSUInteger)index {
   return [[[self allocWithZone:NULL] initWithIndex:index] autorelease];
}

+indexSet {
   return [[[self allocWithZone:NULL] init] autorelease];
}

-initWithIndexSet:(NSIndexSet *)other {
   NSInteger i;
   
   _length=other->_length;
   _ranges=NSZoneMalloc([self zone],sizeof(NSRange)*((_length==0)?1:_length));
   for(i=0;i<_length;i++)
    _ranges[i]=other->_ranges[i];
   
   return self;
}

-initWithIndexesInRange:(NSRange)range {
   _length=(range.length==0)?0:1;
   _ranges=NSZoneMalloc([self zone],sizeof(NSRange));
   _ranges[0]=range;
   return self;
}

-initWithIndex:(NSUInteger)index {
   return [self initWithIndexesInRange:NSMakeRange(index,1)];
}

-init {
   return [self initWithIndexesInRange:NSMakeRange(0,0)];
}

-(void)dealloc {
   NSZoneFree([self zone],_ranges);
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableIndexSet allocWithZone:zone] initWithIndexSet:self];
}

-(BOOL)isEqualToIndexSet:(NSIndexSet *)other {
   NSInteger i;
   
   if(_length!=other->_length)
    return NO;
    
   for(i=0;i<_length;i++)
    if(!NSEqualRanges(_ranges[i],other->_ranges[i]))
     return NO;

   return YES;
}

/* Minkar: as NSObject's documentation says for value classes, two index
   sets are equal when they hold the same indexes, whatever their class;
   equal sets have the same hash (their count and first index). */
-(BOOL)isEqual:other {
   if(other==self)
    return YES;
   if(![other isKindOfClass:[NSIndexSet class]])
    return NO;
   return [self isEqualToIndexSet:other];
}

-(NSUInteger)hash {
   return [self count]^(_length>0?_ranges[0].location:0);
}

-(NSUInteger)count {
   NSUInteger result=0;
   NSInteger i;
   
   for(i=0;i<_length;i++)
    result+=_ranges[i].length;
   
   return result;
}

-(NSUInteger)firstIndex {
   if(_length>0)
    return _ranges[0].location;
    
   return NSNotFound; 
}

-(NSUInteger)lastIndex {
   if(_length>0)
    return NSMaxRange(_ranges[_length-1])-1;
    
   return NSNotFound; 
}

// these two functions are the lynchpin of performance, should be improved for large sets
static NSUInteger positionOfRangeGreaterThanOrEqualToLocation(NSRange *ranges,NSUInteger length,NSUInteger location){
   NSUInteger i;
   
   for(i=0;i<length;i++)
    if(location<NSMaxRange(ranges[i]))
     return i;
     
   return NSNotFound;
}

static NSUInteger positionOfRangeLessThanOrEqualToLocation(NSRange *ranges,NSUInteger length,NSUInteger location){
   NSInteger i=length;
   
   while(--i>=0)
    if(ranges[i].location<=location)
     return i;
         
   return NSNotFound;
}

/* The indexes in the range (all of them without one), as many as fit; the
   range is then what is left of it after the last one given. */
-(NSUInteger)getIndexes:(NSUInteger *)buffer maxCount:(NSUInteger)capacity inIndexRange:(NSRange *)rangePtr {
   NSUInteger start=0,end=NSNotFound,result=0,i;

   if(rangePtr!=NULL){
    start=rangePtr->location;
    end=NSMaxRange(*rangePtr);
   }

   for(i=0;i<_length && _ranges[i].location<end && result<capacity;i++){
    NSUInteger index=MAX(start,_ranges[i].location),max=MIN(end,NSMaxRange(_ranges[i]));

    for(;index<max && result<capacity;index++)
     buffer[result++]=index;
   }

   if(rangePtr!=NULL){
    NSUInteger next=(result==capacity && result>0)?buffer[result-1]+1:end;

    rangePtr->location=next;
    rangePtr->length=end-next;
   }

   return result;
}

-(BOOL)containsIndexesInRange:(NSRange)range {
   NSInteger first=positionOfRangeLessThanOrEqualToLocation(_ranges,_length,range.location);

   if(first==NSNotFound)
    return NO;
   
   for(;first<_length && _ranges[first].location<NSMaxRange(range);first++)
    if(NSMaxRange(range)<=NSMaxRange(_ranges[first]))
     return YES;
   
   return NO;
}

-(BOOL)containsIndexes:(NSIndexSet *)other {
   NSInteger i;
   
   for(i=0;i<other->_length;i++)
    if(![self containsIndexesInRange:other->_ranges[i]])
     return NO;
     
   return YES;
}

-(BOOL)containsIndex:(NSUInteger)index {
   return [self containsIndexesInRange:NSMakeRange(index,1)];
}

-(NSUInteger)indexGreaterThanIndex:(NSUInteger)index {
   NSUInteger first=positionOfRangeGreaterThanOrEqualToLocation(_ranges,_length,index);

   if(first==NSNotFound)
    return NSNotFound;
   
   if(index<_ranges[first].location)
    return _ranges[first].location;
    
   if(index+1<NSMaxRange(_ranges[first]))
    return index+1;
    
   first++;
   if(first<_length)
    return _ranges[first].location;
    
   return NSNotFound;
}

-(NSUInteger)indexGreaterThanOrEqualToIndex:(NSUInteger)index {
   NSUInteger first=positionOfRangeGreaterThanOrEqualToLocation(_ranges,_length,index);
   
   if(first==NSNotFound)
    return NSNotFound;
   
   if(index<_ranges[first].location)
    return _ranges[first].location;

   if(index<NSMaxRange(_ranges[first]))
    return index;
    
   first++;
   if(first<_length)
    return _ranges[first].location;
    
   return NSNotFound;
}

-(NSUInteger)indexLessThanIndex:(NSUInteger)index {
   NSInteger first=positionOfRangeLessThanOrEqualToLocation(_ranges,_length,index);
   
   if(index==0)
    return NSNotFound;
    
   if(first==NSNotFound)
    return NSNotFound;
   
   if(NSLocationInRange(index-1,_ranges[first]))
    return index-1;

   if(index==_ranges[first].location)
    first--;
   
   if(first>=0)
    return NSMaxRange(_ranges[first])-1;
   
   return NSNotFound;
}

-(NSUInteger)indexLessThanOrEqualToIndex:(NSUInteger)index {
   NSInteger first=positionOfRangeLessThanOrEqualToLocation(_ranges,_length,index);
       
   if(first==NSNotFound)
    return NSNotFound;

   if(NSLocationInRange(index,_ranges[first]))
    return index;

   return NSMaxRange(_ranges[first])-1;
}

-(BOOL)intersectsIndexesInRange:(NSRange)range {
   NSUInteger first=positionOfRangeGreaterThanOrEqualToLocation(_ranges,_length,range.location);
   
   if(first==NSNotFound)
    return NO;
   
   return (_ranges[first].location<NSMaxRange(range))?YES:NO;
}

-(NSString *)description {
   NSMutableString *result=[NSMutableString string];
   NSInteger i;
   
   [result appendString:[super description]];
   [result appendFormat:@"[number of indexes: %d (in %d ranges), indexes: (",[self count],_length];
   for(i=0;i<_length;i++)
    [result appendFormat:@"%d-%d%@",_ranges[i].location,NSMaxRange(_ranges[i])-1,(i+1<_length)?@" ":@""];
   [result appendString:@")]"];
   return result;
}

-(void)encodeWithCoder:(NSCoder *)coder {
	//Structure of this method is based on what I saw in NSSortDescriptor r662
	if ([coder allowsKeyedCoding]) {
		[coder encodeObject:[NSNumber numberWithInt:_length] forKey:@"length"];
		[coder encodeBytes:(uint8_t *)_ranges length:_length * sizeof(NSRange) forKey:@"ranges"];
	}
	else {
		[coder encodeValueOfObjCType:@encode(NSUInteger) at:&_length];
		[coder encodeBytes:(uint8_t *)_ranges length:_length * sizeof(NSRange)];
	}
}

/* The archive's ranges, as many as it says and has: in order, none empty,
   none over the next, none past the last index. Anything else is no
   index set. */
static BOOL takeRanges(NSIndexSet *self,const void *bytes,NSUInteger size,NSUInteger count) {
   NSUInteger i,next=0;

   if(count>size/sizeof(NSRange) || (count>0 && bytes==NULL))
    return NO;
   self->_ranges=NSZoneMalloc([self zone],sizeof(NSRange)*((count==0)?1:count));
   if(self->_ranges==NULL)
    return NO;
   if(count>0)
    memcpy(self->_ranges,bytes,sizeof(NSRange)*count);
   for(i=0;i<count;i++){
    NSRange range=self->_ranges[i];

    if(range.length==0 || range.location<next || range.location>=NSNotFound || range.length>NSNotFound-range.location)
     return NO;
    next=NSMaxRange(range);
   }
   self->_length=count;
   return YES;
}

-(id)initWithCoder:(NSCoder *)coder {
   const void *bytes;
   NSUInteger  size=0,count=0;

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    NSNumber          *length=[keyed decodeObjectForKey:@"length"];

    if([length isKindOfClass:[NSNumber class]] && [length longLongValue]>0)
     count=[length unsignedLongLongValue];
    bytes=[keyed decodeBytesForKey:@"ranges" returnedLength:&size];
   }
   else {
    [coder decodeValueOfObjCType:@encode(NSUInteger) at:&count];
    bytes=[coder decodeBytesWithReturnedLength:&size];
   }
   if(!takeRanges(self,bytes,size,count)){
    NSLog(@"-[%@ initWithCoder:]: the archive's ranges are not an index set's",[self class]);
    [self release];
    return nil;
   }
   return self;
}

/* The ranges one by one, as Swift's Foundation overlay reads an
   IndexSet's (its NSIndexSetShims.h, Apache-2.0, declares these three in
   NSIndexSet (NSRanges) and calls them for rangeView and the ranges of a
   set). */
-(NSUInteger)rangeCount {
   return _length;
}

-(NSRange)rangeAtIndex:(NSUInteger)rangeIndex {
   if(rangeIndex>=_length)
    [NSException raise:NSRangeException format:@"-[%@ rangeAtIndex:]: range %lu beyond count %lu",[self class],(unsigned long)rangeIndex,(unsigned long)_length];
   return _ranges[rangeIndex];
}

/* The position of the range holding value, or NSNotFound. */
-(NSUInteger)_indexOfRangeContainingIndex:(NSUInteger)value {
   NSUInteger position=positionOfRangeGreaterThanOrEqualToLocation(_ranges,_length,value);

   if(position==NSNotFound || !NSLocationInRange(value,_ranges[position]))
    return NSNotFound;
   return position;
}

@end
