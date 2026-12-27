/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSFontDescriptor.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSValue.h>
#import <AppKit/NSRaise.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import "NSAppKitSecureDecoding.h"

NSString * const NSFontNameAttribute=@"NSFontNameAttribute";
NSString * const NSFontFamilyAttribute=@"NSFontFamilyAttribute";
NSString * const NSFontSizeAttribute=@"NSFontSizeAttribute";
NSString * const NSFontMatrixAttribute=@"NSFontMatrixAttribute";
NSString * const NSFontCharacterSetAttribute=@"NSFontCharacterSetAttribute";
NSString * const NSFontTraitsAttribute=@"NSFontTraitsAttribute";
NSString * const NSFontFaceAttribute=@"NSFontFaceAttribute";
NSString * const NSFontCascadeListAttribute=@"NSCTFontCascadeListAttribute";
NSString * const NSFontFixedAdvanceAttribute=@"NSFontFixedAdvanceAttribute";
NSString * const NSFontVisibleNameAttribute=@"NSFontVisibleNameAttribute";

NSString * const NSFontSymbolicTrait = @"NSFontSymbolicTrait";
NSString * const NSFontWeightTrait = @"NSFontWeightTrait";
NSString * const NSFontFeatureSettingsAttribute = @"NSCTFontFeatureSettingsAttribute";
NSString * const NSFontFeatureTypeIdentifierKey = @"CTFeatureTypeIdentifier";
NSString * const NSFontFeatureSelectorIdentifierKey = @"CTFeatureSelectorIdentifier";
NSString * const NSFontWidthTrait = @"NSFontWidthTrait";
NSString * const NSFontSlantTrait = @"NSFontSlantTrait";

@implementation NSFontDescriptor : NSObject

-initWithFontAttributes:(NSDictionary *)attributes {
   _attributes=[attributes copy];
   return self;
}

-(void)dealloc {
   [_attributes release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}


-(NSString *)description {
   return [NSString stringWithFormat:@"<%@ %@>",[self class],_attributes];
}

+fontDescriptorWithFontAttributes:(NSDictionary *)attributes {
   return [[[self allocWithZone:NULL] initWithFontAttributes:attributes] autorelease];
}

+fontDescriptorWithName:(NSString *)name matrix:(NSAffineTransform *)matrix {
   NSDictionary *attributes=[NSDictionary dictionaryWithObjectsAndKeys:
    name,NSFontNameAttribute,
    matrix,NSFontMatrixAttribute,
    nil];
   return [[[self allocWithZone:NULL] initWithFontAttributes:attributes] autorelease];
}

+fontDescriptorWithName:(NSString *)name size:(CGFloat)pointSize {
   NSDictionary *attributes=[NSDictionary dictionaryWithObjectsAndKeys:
    name,NSFontNameAttribute,
    [[NSNumber numberWithFloat:pointSize] stringValue],NSFontSizeAttribute,
    nil];

   return [[[self allocWithZone:NULL] initWithFontAttributes:attributes] autorelease];
}

-(NSDictionary *)fontAttributes {
   return _attributes;
}

-objectForKey:(NSString *)attributeKey {
   return [_attributes objectForKey:attributeKey];
}

-(CGFloat)pointSize {
   return [[_attributes objectForKey:NSFontSizeAttribute] floatValue];
}

-(NSAffineTransform *)matrix {
   return [_attributes objectForKey:NSFontMatrixAttribute];
}

-(NSFontSymbolicTraits)symbolicTraits {
   NSDictionary* fontTraits = [_attributes objectForKey:NSFontTraitsAttribute];
   return [[fontTraits objectForKey: NSFontSymbolicTrait] unsignedIntValue];
}

-(NSFontDescriptor *)fontDescriptorByAddingAttributes:(NSDictionary *)attributes {
   NSMutableDictionary *copy=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   [copy addEntriesFromDictionary:attributes];

   return [[self class] fontDescriptorWithFontAttributes:copy];
}

-(NSFontDescriptor *)fontDescriptorWithFace:(NSString *)face {
   NSMutableDictionary *copy=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   [copy setObject:face forKey:NSFontFaceAttribute];

   return [[self class] fontDescriptorWithFontAttributes:copy];
}

-(NSFontDescriptor *)fontDescriptorWithFamily:(NSString *)family {
   NSMutableDictionary *copy=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   [copy setObject:family forKey:NSFontFamilyAttribute];

   return [[self class] fontDescriptorWithFontAttributes:copy];
}

-(NSFontDescriptor *)fontDescriptorWithMatrix:(NSAffineTransform *)matrix {
   NSMutableDictionary *copy=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   [copy setObject:matrix forKey:NSFontMatrixAttribute];

   return [[self class] fontDescriptorWithFontAttributes:copy];
}

-(NSFontDescriptor *)fontDescriptorWithSize:(CGFloat)pointSize {
   NSMutableDictionary *copy=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   [copy setObject:[NSNumber numberWithFloat:pointSize] forKey:NSFontSizeAttribute];

   return [[self class] fontDescriptorWithFontAttributes:copy];
}

-(NSFontDescriptor *)fontDescriptorWithSymbolicTraits:(NSFontSymbolicTraits)traits {
   NSMutableDictionary *copy=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   NSMutableDictionary *traitsCopy = [NSMutableDictionary dictionaryWithDictionary: [_attributes objectForKey: NSFontTraitsAttribute]];
   [traitsCopy setObject: [NSNumber numberWithUnsignedInt: traits] forKey: NSFontSymbolicTrait];
   [copy setObject:traitsCopy forKey:NSFontTraitsAttribute];

   return [[self class] fontDescriptorWithFontAttributes:copy];
}

-(NSArray *)matchingFontDescriptorsWithMandatoryKeys:(NSSet *)keys {
   NSUnimplementedMethod();
   return nil;
}

-(NSFontDescriptor *)matchingFontDescriptorWithMandatoryKeys:(NSSet *)keys {
   NSUnimplementedMethod();
   return nil;
}

/* Archiving (the documentation of NSSecureCoding). The descriptor is its
   attributes; each value is of a class a descriptor's attribute can be,
   and the ones a font is made from are checked. A matrix
   (NSAffineTransform, which does not adopt NSSecureCoding) is not
   archived. */
/* MINKAR-INTERFACE-UNSOURCED: the key the attributes are archived under;
   no public source gives the reference's, so it holds its own name. */
static NSString * const NSFontDescriptorAttributesKey=@"NSFontDescriptorAttributes";

+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSMutableDictionary *attributes=[NSMutableDictionary dictionaryWithDictionary:_attributes];

   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   [attributes removeObjectForKey:NSFontMatrixAttribute];
   [coder encodeObject:attributes forKey:NSFontDescriptorAttributesKey];
}

/* The largest size read (as NSFont's). */
#define MAX_DECODED_FONT_SIZE 16384

static BOOL isStringOrNil(id value){
   return value==nil || [value isKindOfClass:[NSString class]];
}

static BOOL attributesAreValid(NSDictionary *attributes){
   id size=[attributes objectForKey:NSFontSizeAttribute];
   id traits=[attributes objectForKey:NSFontTraitsAttribute];
   id cascade=[attributes objectForKey:NSFontCascadeListAttribute];

   for(id key in attributes)
    if(![key isKindOfClass:[NSString class]])
     return NO;
   if(!isStringOrNil([attributes objectForKey:NSFontNameAttribute]) ||
      !isStringOrNil([attributes objectForKey:NSFontFamilyAttribute]) ||
      !isStringOrNil([attributes objectForKey:NSFontFaceAttribute]) ||
      !isStringOrNil([attributes objectForKey:NSFontVisibleNameAttribute]))
    return NO;
   if(size!=nil){
    if(![size isKindOfClass:[NSString class]] && ![size isKindOfClass:[NSNumber class]])
     return NO;
    if(!NSAppKitDecodedNumberIsValid([size doubleValue],0,MAX_DECODED_FONT_SIZE))
     return NO;
   }
   if(traits!=nil){
    if(![traits isKindOfClass:[NSDictionary class]])
     return NO;
    for(id key in traits)
     if(![[traits objectForKey:key] isKindOfClass:[NSNumber class]])
      return NO;
   }
   if(cascade!=nil){
    if(![cascade isKindOfClass:[NSArray class]])
     return NO;
    for(id item in cascade)
     if(![item isKindOfClass:[NSFontDescriptor class]])
      return NO;
   }
   return YES;
}

-initWithCoder:(NSCoder *)coder {
   NSSet        *classes;
   NSDictionary *attributes;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"NSFontDescriptor can not initWithCoder:%@",[coder class]];
    return nil;
   }
   classes=[NSSet setWithObjects:[NSDictionary class],[NSArray class],[NSString class],[NSNumber class],
    [NSData class],[NSCharacterSet class],[NSFontDescriptor class],nil];
   attributes=[coder decodeObjectOfClasses:classes forKey:NSFontDescriptorAttributesKey];
   if(![attributes isKindOfClass:[NSDictionary class]] || !attributesAreValid(attributes) ||
      NSAppKitDecodingHasFailed(coder)){
    NSAppKitDecodingFailed(coder,@"The font descriptor's attributes could not be read");
    [self release];
    return nil;
   }
   return [self initWithFontAttributes:attributes];
}

@end

