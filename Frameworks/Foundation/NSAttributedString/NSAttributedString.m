/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#include <sys/param.h>
#import <objc/runtime.h>
#import <Foundation/NSAttributedString.h>

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string, and no source in the tree has it. It holds its
   own name (decided 16 Dec 2026). Searched for in group cr/unsourced-9 (20
   Dec 2026) without a source; not searched again (Docs/Licensing.md). */
NSString *const NSPresentationIntentAttributeName=@"NSPresentationIntentAttributeName";
#import <Foundation/NSMutableAttributedString.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSRaise.h>

#import "NSAttributedString_placeholder.h"
#import "NSAttributedString_coding.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSCoder.h>
#import <Foundation/FoundationErrors.h>

@implementation NSAttributedString

+allocWithZone:(NSZone *)zone {
   if(self==[NSAttributedString class])
    return [NSAttributedString_placeholder sharedPlaceholder];

   return NSAllocateObject(self,0,zone);
}

/* Minkar: an empty string, through initWithString: when the class has
   one; a subclass with only the primitive methods (string and
   attributesAtIndex:effectiveRange:, as TextMate's menu titles) is
   initialised as an object, as on the reference platform, where calling
   the abstract initWithString: raised. */
-init {
   if(class_getMethodImplementation(object_getClass(self),@selector(initWithString:))==
      class_getMethodImplementation([NSAttributedString class],@selector(initWithString:)))
    return [super init];
   return [self initWithString:@""];
}

-initWithString:(NSString *)string {
   NSInvalidAbstractInvocation();
   return nil;
}

-initWithString:(NSString *)string attributes:(NSDictionary *)attributes {
   NSInvalidAbstractInvocation();
   return nil;
}

-initWithAttributedString:(NSAttributedString *)other {
   NSInvalidAbstractInvocation();
   return nil;
}

/* ---- Archiving (Minkar) -------------------------------------------------

   The format is the one the tree's classes read and wrote (Cocotron's): the
   string under NSString; one dictionary under NSAttributes when one set of
   attributes covers the whole string; otherwise an array of dictionaries
   under NSAttributes and, under NSAttributeInfo, the runs, each its length
   and the index of its dictionary. A number is one byte below 127; a larger
   one is two, the first its remainder by 127 with the top bit set and the
   second its quotient. A run longer than two bytes can hold is written as
   several runs of the same dictionary.

   Reading it (the documentation of NSSecureCoding): the string with its
   class, the attributes with the classes an attribute can be, and every
   run checked against the string and the array: no run goes past the end
   of the string or names a dictionary the array does not have; anything
   else is nil and the coder's error. */

#define MAX_RUN_NUMBER (127*127+126)

static void encodeRunNumber(NSMutableData *data,NSUInteger value){
   unsigned char bytes[2];

   if(value<127){
    bytes[0]=value;
    [data appendBytes:bytes length:1];
   }
   else {
    bytes[0]=(value%127)|0x80;
    bytes[1]=value/127;
    [data appendBytes:bytes length:2];
   }
}

/* NO when the data ends before the number does. */
static BOOL decodeRunNumber(const unsigned char *bytes,NSUInteger length,NSUInteger *offset,NSUInteger *value){
   unsigned char first;

   if(*offset>=length)
    return NO;
   first=bytes[(*offset)++];
   if(!(first&0x80)){
    *value=first;
    return YES;
   }
   if(*offset>=length || bytes[*offset]>127)
    return NO;
   *value=(NSUInteger)bytes[(*offset)++]*127+(first&0x7F);
   return YES;
}

+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSString        *string=[[[self string] copy] autorelease];
   NSUInteger       length=[string length],location=0;
   NSMutableArray  *dictionaries=[NSMutableArray array];
   NSMutableData   *runs=[NSMutableData data];
   NSRange          range;
   NSDictionary    *attributes;

   if(![coder allowsKeyedCoding]){
    NSUnimplementedMethod();
    return;
   }
   [coder encodeObject:string forKey:@"NSString"];
   if(length==0)
    return;
   attributes=[self attributesAtIndex:0 effectiveRange:&range];
   if(range.length>=length){
    if([attributes count]>0)
     [coder encodeObject:attributes forKey:@"NSAttributes"];
    return;
   }
   while(location<length){
    NSUInteger index,remaining;

    attributes=[self attributesAtIndex:location effectiveRange:&range];
    if(attributes==nil)
     attributes=[NSDictionary dictionary];
    if((index=[dictionaries indexOfObject:attributes])==NSNotFound){
     index=[dictionaries count];
     if(index>MAX_RUN_NUMBER)
      [NSException raise:NSInvalidArgumentException format:@"-[%@ %s]: too many sets of attributes to archive",[self class],sel_getName(_cmd)];
     [dictionaries addObject:attributes];
    }
    remaining=NSMaxRange(range)-location;
    while(remaining>0){
     NSUInteger part=MIN(remaining,(NSUInteger)MAX_RUN_NUMBER);

     encodeRunNumber(runs,part);
     encodeRunNumber(runs,index);
     remaining-=part;
    }
    location=NSMaxRange(range);
   }
   [coder encodeObject:dictionaries forKey:@"NSAttributes"];
   [coder encodeObject:runs forKey:@"NSAttributeInfo"];
}

/* The classes an attribute's value can be: Foundation's property list
   classes and the values of the text system's attributes, when AppKit is
   loaded. */
static NSSet *attributeValueClasses(void){
   static NSSet *classes;

   @synchronized([NSAttributedString class]){
    if(classes==nil){
     NSMutableSet *set=[NSMutableSet setWithObjects:[NSDictionary class],[NSArray class],[NSString class],
      [NSNumber class],[NSData class],[NSDate class],[NSURL class],nil];
     const char *names[]={ "NSColor","NSFont","NSFontDescriptor","NSParagraphStyle","NSShadow",
      "NSTextAttachment","NSTextList","NSTextBlock","NSTextTable","NSTextTableBlock","NSTextTab",NULL };
     int i;

     for(i=0;names[i]!=NULL;i++){
      Class cls=objc_lookUpClass(names[i]);

      if(cls!=Nil)
       [set addObject:cls];
     }
     classes=[set copy];
    }
   }
   return classes;
}

static BOOL attributesAreValid(id attributes){
   if(![attributes isKindOfClass:[NSDictionary class]])
    return NO;
   for(id key in attributes)
    if(![key isKindOfClass:[NSString class]])
     return NO;
   return YES;
}

static NSAttributedString *decodingFailed(NSCoder *coder,NSString *reason){
   if([coder requiresSecureCoding] || [coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn)
    [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError
      userInfo:[NSDictionary dictionaryWithObject:reason forKey:NSDebugDescriptionErrorKey]]];
   return nil;
}

static BOOL decodingHasFailed(NSCoder *coder){
   return [coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn && [coder error]!=nil;
}

NSAttributedString *NSAttributedStringDecodeFromCoder(NSCoder *coder) {
   NSString                  *string=[coder decodeObjectOfClass:[NSString class] forKey:@"NSString"];
   NSMutableSet              *classes;
   id                         attributes;
   NSMutableAttributedString *result;
   NSData                    *info;
   const unsigned char       *bytes;
   NSUInteger                 length,count,offset=0,location=0;

   if(string==nil || decodingHasFailed(coder))
    return decodingFailed(coder,@"The attributed string has no string");
   length=[string length];
   if(![coder containsValueForKey:@"NSAttributes"])
    return [[[NSAttributedString alloc] initWithString:string] autorelease];

   classes=[NSMutableSet setWithSet:attributeValueClasses()];
   attributes=[coder decodeObjectOfClasses:classes forKey:@"NSAttributes"];
   if(attributes==nil || decodingHasFailed(coder))
    return decodingFailed(coder,@"The attributes could not be read");

   if([attributes isKindOfClass:[NSDictionary class]]){
    if(!attributesAreValid(attributes))
     return decodingFailed(coder,@"The attributes are not a dictionary of strings");
    return [[[NSAttributedString alloc] initWithString:string attributes:attributes] autorelease];
   }

   if(![attributes isKindOfClass:[NSArray class]] || (count=[attributes count])==0)
    return decodingFailed(coder,@"The attributes are neither a dictionary nor an array of them");
   for(id item in attributes)
    if(!attributesAreValid(item))
     return decodingFailed(coder,@"The attributes are not dictionaries of strings");
   info=[coder decodeObjectOfClass:[NSData class] forKey:@"NSAttributeInfo"];
   if(info==nil || decodingHasFailed(coder))
    return decodingFailed(coder,@"The attribute runs could not be read");

   bytes=[info bytes];
   result=[[[NSMutableAttributedString alloc] initWithString:string] autorelease];
   while(offset<[info length]){
    NSUInteger runLength,index;

    if(!decodeRunNumber(bytes,[info length],&offset,&runLength) ||
       !decodeRunNumber(bytes,[info length],&offset,&index))
     return decodingFailed(coder,@"An attribute run is cut short");
    if(index>=count)
     return decodingFailed(coder,@"An attribute run names no set of attributes");
    if(runLength>length-location)
     return decodingFailed(coder,@"An attribute run goes past the end of the string");
    if(runLength>0)
     [result setAttributes:[attributes objectAtIndex:index] range:NSMakeRange(location,runLength)];
    location+=runLength;
   }
   /* Runs that stop before the end leave the rest without attributes:
      the encoder before this one lost the high byte of runs of 16256
      characters or more, and its archives are read as its reader did. */
   return result;
}

-initWithCoder:(NSCoder *)coder {
   NSAttributedString *decoded;

   if(![coder allowsKeyedCoding]){
    NSUnimplementedMethod();
    return self;
   }
   decoded=NSAttributedStringDecodeFromCoder(coder);
   if(decoded==nil){
    [self release];
    return nil;
   }
   return [self initWithAttributedString:decoded];
}

-copy {
   return [self retain];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-mutableCopy {
   return [[NSMutableAttributedString allocWithZone:NULL] initWithAttributedString:self];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableAttributedString allocWithZone:zone] initWithAttributedString:self];
}

-(BOOL)isEqualToAttributedString:(NSAttributedString *)other {
	if ([self length] != [other length]) {
		return NO;
	}
	unsigned i = 0;
	NSString* string = [self string];
	NSString* otherString = [other string];
	if (![string isEqualToString:otherString]) {
		return NO;
	}
	unsigned length = [self length];
	NSRange range;
	while(i<length) {
		NSDictionary* attributes = [self attributesAtIndex: i effectiveRange: &range];
		NSRange otherRange;
		NSDictionary* otherAttributes = [other attributesAtIndex: i effectiveRange: &otherRange];
		if (![attributes isEqualToDictionary:otherAttributes]) {
			return NO;
		}
		i = MIN(NSMaxRange(range), NSMaxRange(otherRange));
	}
	return YES;
}

- (NSUInteger)hash
{
	return [[self string] hash];
}

- (BOOL)isEqual:(id)other
{
	if (self == other) {
		return YES;
	}
	if ([other isKindOfClass: [NSAttributedString class]]) {
		return [self isEqualToAttributedString: other];
	}
	return NO;
}

-(NSUInteger)length {
   return [[self string] length];
}

-(NSString *)string {
   NSInvalidAbstractInvocation();
   return nil;
}

-(NSDictionary *)attributesAtIndex:(NSUInteger)location effectiveRange:(NSRange *)range {
   NSInvalidAbstractInvocation();
   return nil;
}

/* The attributes at the location, and the longest range around it inside
   inRange where they are the same. */
-(NSDictionary *)attributesAtIndex:(NSUInteger)location
   longestEffectiveRange:(NSRange *)range inRange:(NSRange)inRange {
   NSRange       effective;
   NSDictionary *attributes=[self attributesAtIndex:location effectiveRange:&effective];

   if(range!=NULL){
    NSUInteger start=effective.location,end=NSMaxRange(effective);

    while(start>inRange.location){
     NSRange before;
     if(![[self attributesAtIndex:start-1 effectiveRange:&before] isEqualToDictionary:attributes])
      break;
     start=before.location;
    }
    while(end<NSMaxRange(inRange)){
     NSRange after;
     if(![[self attributesAtIndex:end effectiveRange:&after] isEqualToDictionary:attributes])
      break;
     end=NSMaxRange(after);
    }
    start=MAX(start,inRange.location);
    end=MIN(end,NSMaxRange(inRange));
    *range=NSMakeRange(start,end-start);
   }
   return attributes;
}

-attribute:(NSString *)name atIndex:(NSUInteger)location effectiveRange:(NSRange *)range {
   return [[self attributesAtIndex:location effectiveRange:range] objectForKey:name];
}

/* The attribute at the location, and the longest range around it inside
   inRange where it is the same. */
-attribute:(NSString *)name atIndex:(NSUInteger)location longestEffectiveRange:(NSRange *)range inRange:(NSRange)inRange {
   NSRange effective;
   id      value=[self attribute:name atIndex:location effectiveRange:&effective];

   if(range!=NULL){
    NSUInteger start=effective.location,end=NSMaxRange(effective);

    while(start>inRange.location){
     NSRange before;
     id      other=[self attribute:name atIndex:start-1 effectiveRange:&before];
     if(!(other==value || [other isEqual:value]))
      break;
     start=before.location;
    }
    while(end<NSMaxRange(inRange)){
     NSRange after;
     id      other=[self attribute:name atIndex:end effectiveRange:&after];
     if(!(other==value || [other isEqual:value]))
      break;
     end=NSMaxRange(after);
    }
    start=MAX(start,inRange.location);
    end=MIN(end,NSMaxRange(inRange));
    *range=NSMakeRange(start,end-start);
   }
   return value;
}

/* The runs of attributes in the range, front to back (or back to front),
   each the longest unless that is not required. */
-(void)enumerateAttributesInRange:(NSRange)enumerationRange options:(NSAttributedStringEnumerationOptions)opts
   usingBlock:(void (^)(NSDictionary *attrs, NSRange range, BOOL *stop))block {
   NSUInteger limit=MIN(NSMaxRange(enumerationRange),[self length]);
   BOOL       longest=!(opts&NSAttributedStringEnumerationLongestEffectiveRangeNotRequired);
   BOOL       stop=NO;

   if(enumerationRange.location>=limit)
    return;
   enumerationRange=NSMakeRange(enumerationRange.location,limit-enumerationRange.location);
   if(opts&NSAttributedStringEnumerationReverse){
    NSUInteger end=limit;
    while(end>enumerationRange.location && !stop){
     NSRange       range;
     NSDictionary *attributes=longest?[self attributesAtIndex:end-1 longestEffectiveRange:&range inRange:enumerationRange]:
                                      [self attributesAtIndex:end-1 effectiveRange:&range];
     range=NSIntersectionRange(range,NSMakeRange(enumerationRange.location,end-enumerationRange.location));
     block(attributes,range,&stop);
     end=range.location;
    }
    return;
   }
   NSUInteger location=enumerationRange.location;
   while(location<limit && !stop){
    NSRange       range;
    NSDictionary *attributes=longest?[self attributesAtIndex:location longestEffectiveRange:&range inRange:enumerationRange]:
                                     [self attributesAtIndex:location effectiveRange:&range];
    range=NSIntersectionRange(range,NSMakeRange(location,limit-location));
    block(attributes,range,&stop);
    location=NSMaxRange(range);
   }
}

-(void)enumerateAttribute:(NSString *)attrName inRange:(NSRange)enumerationRange options:(NSAttributedStringEnumerationOptions)opts
   usingBlock:(void (^)(id value, NSRange range, BOOL *stop))block {
   NSUInteger limit=MIN(NSMaxRange(enumerationRange),[self length]);
   BOOL       longest=!(opts&NSAttributedStringEnumerationLongestEffectiveRangeNotRequired);
   BOOL       stop=NO;

   if(enumerationRange.location>=limit)
    return;
   enumerationRange=NSMakeRange(enumerationRange.location,limit-enumerationRange.location);
   if(opts&NSAttributedStringEnumerationReverse){
    NSUInteger end=limit;
    while(end>enumerationRange.location && !stop){
     NSRange range;
     id      value=longest?[self attribute:attrName atIndex:end-1 longestEffectiveRange:&range inRange:enumerationRange]:
                           [self attribute:attrName atIndex:end-1 effectiveRange:&range];
     range=NSIntersectionRange(range,NSMakeRange(enumerationRange.location,end-enumerationRange.location));
     block(value,range,&stop);
     end=range.location;
    }
    return;
   }
   NSUInteger location=enumerationRange.location;
   while(location<limit && !stop){
    NSRange range;
    id      value=longest?[self attribute:attrName atIndex:location longestEffectiveRange:&range inRange:enumerationRange]:
                          [self attribute:attrName atIndex:location effectiveRange:&range];
    range=NSIntersectionRange(range,NSMakeRange(location,limit-location));
    block(value,range,&stop);
    location=NSMaxRange(range);
   }
}

-(NSAttributedString *)attributedSubstringFromRange:(NSRange)range {
   NSMutableAttributedString *result=[[[NSMutableAttributedString allocWithZone:NULL] init] autorelease];
   NSUInteger  location=range.location;
   NSUInteger  limit=MIN(NSMaxRange(range), [self length]);

   while(location<limit){
    NSRange         effectiveRange,appendedRange;
    NSDictionary   *attributes=[self attributesAtIndex:location effectiveRange:&effectiveRange];

    if(effectiveRange.location<location){
     effectiveRange.length=NSMaxRange(effectiveRange)-location;
     effectiveRange.location=location;
    }
    if(NSMaxRange(effectiveRange)>limit)
     effectiveRange.length=limit-effectiveRange.location;

    appendedRange.location=[result length];
    appendedRange.length=effectiveRange.length;
    [[result mutableString] appendString:[[self string] substringWithRange:effectiveRange]];
    [result setAttributes:attributes range:appendedRange];

    location=NSMaxRange(effectiveRange);
   }
   return result;
}

- (NSString*)description
{
	if ([self length] > 0) {
		NSMutableString *result = [NSMutableString string];
		unsigned length = [self length];
		int i = 0;
		while(i<length) {
			NSRange range;
			NSDictionary* attributes = [self attributesAtIndex: i effectiveRange: &range];
			NSString *string = [[self string] substringWithRange:range];
			[result appendFormat:@"%@ {\n%@\n}\n", string, attributes];
			i = NSMaxRange(range);
		}
		return result;
	} else {
		return [NSString stringWithFormat: @"%@ {}", [self string]];
	}
}

@end
