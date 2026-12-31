/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSData.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSMapTable.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSAutoreleasePool-private.h>
#import <Foundation/NSRaise.h>
#import <CoreFoundation/CFCharacterSet.h>
#include <dispatch/dispatch.h>

#import "NSCharacterSet_range.h"
#import "NSCharacterSet_bitmap.h"
#import "NSMutableCharacterSet_bitmap.h"
#import "NSCharacterSet_string.h"
#import "bitmapRepresentation.h"

@implementation NSCharacterSet

// Characters outside the BMP: the sets here hold BMP characters only, so
// none of those is a member yet.
-(BOOL)longCharacterIsMember:(UTF32Char)character {
   if(character<0x10000)
    return [self characterIsMember:(unichar)character];
   return NO;
}

static NSMapTable *nameToSet=NULL;

+(void)initialize {
   if(self==[NSCharacterSet class]){
    nameToSet=NSCreateMapTable(NSObjectMapKeyCallBacks,NSObjectMapValueCallBacks,0);
   }
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableCharacterSet_bitmap allocWithZone:NULL] initWithCharacterSet:self];
}

/* The archive holds the set's bitmap, in the format the documentation of
   bitmapRepresentation gives: 8192 bytes for the basic plane, then for each
   other plane with members its number, 1 to 16, and its 8192 bytes.

   MINKAR-INTERFACE-UNSOURCED: the key the bitmap is archived under; the
   tree did not archive character sets and no public source gives the
   reference's key, so it holds its own name. */
static NSString * const NSCharacterSetBitmapKey=@"NSCharacterSetBitmapRepresentation";

#define PLANE_SIZE 8192

static BOOL isBitmapRepresentation(NSData *data){
   const uint8_t *bytes=[data bytes];
   NSUInteger     length=[data length],at;
   int            last=0;

   if(length<PLANE_SIZE || (length-PLANE_SIZE)%(PLANE_SIZE+1)!=0)
    return NO;
   for(at=PLANE_SIZE;at<length;at+=PLANE_SIZE+1){
    if(bytes[at]<=last || bytes[at]>16)
     return NO;
    last=bytes[at];
   }
   return YES;
}

+(BOOL)supportsSecureCoding {
   return YES;
}

-(Class)classForCoder {
   return [self isKindOfClass:[NSMutableCharacterSet class]]?[NSMutableCharacterSet class]:[NSCharacterSet class];
}

-initWithCoder:(NSCoder *)coder {
   BOOL            mutable=[self isKindOfClass:[NSMutableCharacterSet class]];
   NSData         *bitmap;
   NSCharacterSet *set;

   [self release];
   if(![coder allowsKeyedCoding]){
    [NSException raise:NSInvalidArgumentException format:@"NSCharacterSet can not initWithCoder:%@",[coder class]];
    return nil;
   }
   bitmap=[coder decodeObjectOfClass:[NSData class] forKey:NSCharacterSetBitmapKey];
   if(![bitmap isKindOfClass:[NSData class]] || !isBitmapRepresentation(bitmap)){
    if([coder requiresSecureCoding] || [coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn)
     [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError
       userInfo:[NSDictionary dictionaryWithObject:@"The character set could not be read" forKey:NSDebugDescriptionErrorKey]]];
    return nil;
   }
   if([bitmap length]==PLANE_SIZE)
    return [[(mutable?[NSMutableCharacterSet class]:[NSCharacterSet class]) characterSetWithBitmapRepresentation:bitmap] retain];
   /* The sets here hold the basic plane only; CoreFoundation's, all. */
   set=(NSCharacterSet *)CFCharacterSetCreateWithBitmapRepresentation(NULL,(CFDataRef)bitmap);
   if(mutable){
    NSCharacterSet *copy=(NSCharacterSet *)CFCharacterSetCreateMutableCopy(NULL,(CFCharacterSetRef)set);

    CFRelease((CFTypeRef)set);
    set=copy;
   }
   return (id)set;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   [coder encodeObject:[self bitmapRepresentation] forKey:NSCharacterSetBitmapKey];
}

+characterSetWithBitmapRepresentation:(NSData *)data {
   return NSAutorelease(NSCharacterSet_bitmapNewWithBitmap(NULL,data));
}

+characterSetWithCharactersInString:(NSString *)string {
   return NSAutorelease([[NSCharacterSet_string allocWithZone:NULL] initWithString:string inverted:NO]);
}

+characterSetWithContentsOfFile:(NSString *)path {
   NSData *data=[NSData dataWithContentsOfFile:path];

   if(data==nil)
    return nil;

   return [self characterSetWithBitmapRepresentation:data];
}

+characterSetWithRange:(NSRange)range {
   return NSAutorelease([[NSCharacterSet_range allocWithZone:NULL] initWithRange:range]);
}

static NSString *pathForCharacterSet(NSString *name){
   NSBundle *bundle=[NSBundle bundleForClass:[NSCharacterSet class]];
   NSString *path=[bundle pathForResource:name ofType:@"bitmap"];

   if(path==nil)
    [NSException raise:@"NSCharacterSetFailedException" format:@"NSCharacterSet unable to find bitmap for %@",name];

   return path;
}

/* Minkar: a set with no bitmap of its own (non-base, decomposable,
   symbol, capitalized letters), from CoreFoundation's Unicode data; it
   raised NSCharacterSetFailedException. */
static NSData *coreFoundationBitmap(NSString *name){
   static const struct { const char *name; CFCharacterSetPredefinedSet set; } sets[]={
    {"nonBaseCharacterSet",kCFCharacterSetNonBase},
    {"decomposableCharacterSet",kCFCharacterSetDecomposable},
    {"symbolCharacterSet",kCFCharacterSetSymbol},
    {"capitalizedLetterCharacterSet",kCFCharacterSetCapitalizedLetter},
   };

   for(size_t i=0;i<sizeof(sets)/sizeof(sets[0]);i++)
    if([name isEqualToString:[NSString stringWithUTF8String:sets[i].name]])
    {
     NSData *bitmap=[(NSData *)CFCharacterSetCreateBitmapRepresentation(NULL,CFCharacterSetGetPredefined(sets[i].set)) autorelease];

     /* The basic plane's 8192 bytes: the bitmap sets here hold no more. */
     return ([bitmap length]>8192)?[bitmap subdataWithRange:NSMakeRange(0,8192)]:bitmap;
    }
   return nil;
}

static NSCharacterSet *setWithName(Class cls,NSString *name){
   NSData *bitmap=coreFoundationBitmap(name);

   if(bitmap!=nil)
    return [cls characterSetWithBitmapRepresentation:bitmap];
   return [cls characterSetWithContentsOfFile:pathForCharacterSet(name)];
}

static NSCharacterSet *sharedSetWithName(Class cls,NSString *name){
   NSCharacterSet *result;

   if(cls!=[NSCharacterSet class])
    result=setWithName(cls,name);
   else {
    if((result=NSMapGet(nameToSet,name))==nil){
     if((result=setWithName([NSCharacterSet class],name))!=nil)
      NSMapInsert(nameToSet,name,result);
    }
   }
   
   return result;
}

+alphanumericCharacterSet {
   return sharedSetWithName(self,@"alphanumericCharacterSet");
}

+controlCharacterSet {
   return sharedSetWithName(self,@"controlCharacterSet");
}

+decimalDigitCharacterSet {
   return sharedSetWithName(self,@"decimalDigitCharacterSet");
}

+decomposableCharacterSet {
   return sharedSetWithName(self,@"decomposableCharacterSet");
}

+illegalCharacterSet {
   return sharedSetWithName(self,@"illegalCharacterSet");
}

+letterCharacterSet {
   return sharedSetWithName(self,@"letterCharacterSet");
}

+lowercaseLetterCharacterSet {
   return sharedSetWithName(self,@"lowercaseLetterCharacterSet");
}

+nonBaseCharacterSet {
   return sharedSetWithName(self,@"nonBaseCharacterSet");
}

+punctuationCharacterSet {
   return sharedSetWithName(self,@"punctuationCharacterSet");
}

+uppercaseLetterCharacterSet {
   return sharedSetWithName(self,@"uppercaseLetterCharacterSet");
}

+symbolCharacterSet {
   return sharedSetWithName(self,@"symbolCharacterSet");
}

+capitalizedLetterCharacterSet {
   return sharedSetWithName(self,@"capitalizedLetterCharacterSet");
}

+newlineCharacterSet {
    static NSString *setName = @"newlineCharacterSet";
    id set;
    if ( !(set = NSMapGet(nameToSet,setName)) || self != [NSCharacterSet class]) {
        unichar chars[] = { 0x0A, 0x0B, 0x0C, 0x0D,  0x85, 0x2028, 0x2029 };
        set = [self characterSetWithCharactersInString:[NSString stringWithCharacters:chars length:
                                                                  sizeof(chars)/sizeof(unichar)]];
        if (self == [NSCharacterSet class]) NSMapInsert(nameToSet,setName,set);
    }
    return set;   
}

+whitespaceAndNewlineCharacterSet {
    static NSString *setName = @"whitespaceAndNewlineCharacterSet";
    id set;
    if ( !(set = NSMapGet(nameToSet,setName)) || self != [NSCharacterSet class]) {
    // Doc.s do not mention 0xA0 but it is implemented as a member
        unichar chars[] = { 0x20, 0x09,  0x0A, 0x0B, 0x0C, 0x0D,  0x85, 0xA0, 0x2028, 0x2029 };
        set = [self characterSetWithCharactersInString:[NSString stringWithCharacters:chars length:
                                                                  sizeof(chars)/sizeof(unichar)]];
        if (self == [NSCharacterSet class]) NSMapInsert(nameToSet,setName,set);
    }
    return set;
}

// The URL component sets (Minkar): the unreserved characters
// (A-Z a-z 0-9 - . _ ~), the sub-delimiters (! $ & ' ( ) * + , ; =) and
// what each component allows besides.
static NSCharacterSet *urlSet(NSString *extra) {
    NSString *base = @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~!$&'()*+,;=";
    return [NSCharacterSet characterSetWithCharactersInString:[base stringByAppendingString:extra]];
}

+(NSCharacterSet *)URLUserAllowedCharacterSet { return urlSet(@""); }
+(NSCharacterSet *)URLPasswordAllowedCharacterSet { return urlSet(@""); }
+(NSCharacterSet *)URLHostAllowedCharacterSet { return urlSet(@":[]"); }
+(NSCharacterSet *)URLPathAllowedCharacterSet {
    // No ';' in paths (it once separated path parameters).
    return [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~!$&'()*+,=:@/"];
}
+(NSCharacterSet *)URLQueryAllowedCharacterSet { return urlSet(@":@/?"); }
+(NSCharacterSet *)URLFragmentAllowedCharacterSet { return urlSet(@":@/?"); }

// The same sets for CoreFoundation's callers (Swift's CharacterSet), kept
// for the life of the process as the reference's are.
#define URL_SET_FUNCTION(component) \
CF_EXPORT CFCharacterSetRef _CFURLComponentsGetURL##component##AllowedCharacterSet(void) { \
    static NSCharacterSet *set; \
    static dispatch_once_t once; \
    dispatch_once(&once, ^{ set = [[NSCharacterSet URL##component##AllowedCharacterSet] retain]; }); \
    return (CFCharacterSetRef)set; \
}
URL_SET_FUNCTION(User)
URL_SET_FUNCTION(Password)
URL_SET_FUNCTION(Host)
URL_SET_FUNCTION(Path)
URL_SET_FUNCTION(Query)
URL_SET_FUNCTION(Fragment)

+whitespaceCharacterSet {
    static NSString *setName = @"whitespaceCharacterSet";
    id set;
    if ( !(set = NSMapGet(nameToSet,setName)) || self != [NSCharacterSet class]) {
    // Doc.s do not mention 0xA0 but it is implemented as a member
        unichar chars[3] = { 0x20, 0x09, 0xA0 };
        set = [self characterSetWithCharactersInString:[NSString stringWithCharacters:chars length:3]];
        if (self == [NSCharacterSet class]) NSMapInsert(nameToSet,setName,set);
    }
    return set;
}

-(BOOL)characterIsMember:(unichar)character {
   NSInvalidAbstractInvocation();
   return NO;
}

-(NSCharacterSet *)invertedSet {
   uint8_t *bitmap=bitmapBytes(self);
   NSUInteger       i;

   for(i=0;i<NSBitmapCharacterSetSize;i++)
    bitmap[i]=~bitmap[i];

   return NSAutorelease(NSCharacterSet_bitmapNewWithBitmap(NULL,
     [NSData dataWithBytesNoCopy:bitmap length:NSBitmapCharacterSetSize]));
}

-(NSData *)bitmapRepresentation {
   return [NSData dataWithBytesNoCopy:bitmapBytes(self)
                               length:NSBitmapCharacterSetSize];
}

// yea this is terrible
-(BOOL)isSupersetOfSet:(NSCharacterSet *)other {
   NSUInteger i;
   
   for(i=0;i<=0xFFFF;i++){
    if([other characterIsMember:i] && ![self characterIsMember:i])
     return NO;
   }
   
   return YES;
}

@end
