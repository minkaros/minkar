/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
                 2009 Markus Hitter <mah@jump-ing.de>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

/* For maximum subclassing compatibility with Mac OS X, this class should depend on the following NSString methods only:

-initWithCharactersNoCopy:(unichar *)characters length:(NSUInteger)length freeWhenDone:(BOOL)freeWhenDone;

-initWithBytes:(const void *)bytes length:(NSUInteger)length encoding:(NSStringEncoding)encoding;

-initWithFormat:(NSString *)format locale:(id)locale arguments:(va_list)arguments;

-(unichar)characterAtIndex:(NSUInteger)location;

-(NSUInteger)length;

 All other methods should use at most the above methods, at least as a fallback. */

#include <math.h>

#import "NSStringUnicodeEncodings.h"
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/NSRegularExpression.h>
#import <Foundation/NSString.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSStringSymbol.h>
#import <Foundation/NSStringUTF8.h>
#import <Foundation/NSUnicodeCaseMapping.h>
#import <Foundation/NSPropertyListReader.h>
#import <Foundation/NSStringsFileParser.h>
#import <Foundation/NSRaise.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSLocale.h>

#import <Foundation/NSStringFormatter.h>
#import <Foundation/NSAutoreleasePool-private.h>
#import <Foundation/NSStringFileIO.h>
#import <Foundation/NSKeyedUnarchiver.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSStringHashing.h>
#import <Foundation/NSScanner.h>
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSRaiseException.h>
#import <Foundation/NSCFTypeID.h>
#import <Foundation/NSBundle.h>

#import "NSString_cString.h"
#import "NSString_nextstep.h"
#import "NSString_isoLatin1.h"
#import "NSString_win1252.h"
#import "NSString_placeholder.h"
#import "NSString_unicode.h"
#import "NSString_unicodePtr.h"
#import "NSString_defaultEncoding.h"
#import "../NSScratchMemory.h"

extern BOOL NSObjectIsKindOfClass(id object,Class kindOf);

const NSUInteger NSMaximumStringLength=INT_MAX-1;

NSString * const NSCharacterConversionException = @"NSCharacterConversionException";

extern int *__CFConstantStringClassReference;
extern int *__NSConstantStringClassReference;
extern NSString *NSCFStringNewWithBytes(NSZone *zone, const char *bytes,
        NSUInteger length, NSStringEncoding encoding);
extern unichar *NSBytesToUnicode(const char *, NSUInteger, NSStringEncoding,
        NSUInteger *, NSZone *);

@implementation NSString

+allocWithZone:(NSZone *)zone {
   if(self==objc_lookUpClass("NSString"))
    return NSAllocateObject(objc_lookUpClass("NSCFString"),0,NULL);

   return NSAllocateObject(self,0,zone);
}

-initWithCharacters:(const unichar *)characters length:(NSUInteger)length {
   unichar *copy=NSZoneMalloc(NULL,length*sizeof(unichar));
   NSInteger i;

   for(i=0;i<length;i++)
    copy[i]=characters[i];

   return [self initWithCharactersNoCopy:copy length:length freeWhenDone:YES];
}

- initWithCharactersNoCopy:(unichar *)characters length:(NSUInteger)length freeWhenDone:(BOOL)freeWhenDone
{
    NSDeallocateObject(self);
    return (NSString *)NSCFStringNewWithCharacters(NULL, characters, length, freeWhenDone);
}

-init {
   return self;
}

-initWithCStringNoCopy:(char *)cString length:(NSUInteger)length freeWhenDone:(BOOL)freeWhenDone {
   NSString *string=[self initWithBytes:cString length:length encoding:defaultEncoding()];

   if(freeWhenDone)
    NSZoneFree(NSZoneFromPointer(cString),cString);

   return string;
}

-initWithCString:(const char *)cString length:(NSUInteger)length{
   return [self initWithBytes:cString length:length encoding:defaultEncoding()];
}

-initWithCString:(const char *)cString {
   return [self initWithBytes:cString length:strlen(cString) encoding:defaultEncoding()];
}

-initWithCString:(const char *)cString encoding:(NSStringEncoding)encoding {
   return [self initWithBytes:cString length:strlen(cString) encoding:encoding];
}

-initWithString:(NSString *)string {
   NSUInteger length=[string length];
   unichar *unicode=NSZoneMalloc(NULL,sizeof(unichar)*length);

   [string getCharacters:unicode];

   return [self initWithCharactersNoCopy:unicode length:length freeWhenDone:YES];
}

-initWithFormat:(NSString *)format locale:(id)locale arguments:(va_list)arguments {
    NSDeallocateObject(self);
    return NSStringNewWithFormat(format, locale, arguments, NULL);
}

-initWithFormat:(NSString *)format locale:(id)locale,... {
   va_list arguments;

   va_start(arguments,locale);
   id result=[self initWithFormat:format locale:locale arguments:arguments];
   va_end(arguments);

   return result;
}

-initWithFormat:(NSString *)format arguments:(va_list)arguments {
   return [self initWithFormat:format locale:nil arguments:arguments];
}

-initWithFormat:(NSString *)format,... {
   va_list arguments;

   va_start(arguments,format);
   id result=[self initWithFormat:format locale:nil arguments:arguments];
   va_end(arguments);

   return result;
}

-initWithData:(NSData *)data encoding:(NSStringEncoding)encoding {
   return [self initWithBytes:[data bytes] length:[data length] encoding:encoding];
}

-initWithFileData:(NSData *)data encoding:(NSStringEncoding)encoding error:(NSError **)error {
   NSString *string=[self initWithBytes:[data bytes] length:[data length] encoding:encoding];
   if (string==nil){
    //TODO: Should fill the NSError here with something about "encoding failed".
   }

   return string;
}

-initWithFileData:(NSData *)data usedEncoding:(NSStringEncoding *)encodingp error:(NSError **)error {
   NSStringEncoding encoding=NSNEXTSTEPStringEncoding;
   NSString *string;

   const unsigned char *bytes=[data bytes];
   NSUInteger length=[data length];

   /* Minkar: a byte order mark says the encoding; without one, UTF-8
    * when the bytes are UTF-8, as on the reference platform, and NEXTSTEP
    * only when they are not (it was always NEXTSTEP: UTF-8 text with
    * characters beyond ASCII came out garbled). */
   if(length>=4 && ((bytes[0]==0x00 && bytes[1]==0x00 && bytes[2]==0xFE && bytes[3]==0xFF) ||
                    (bytes[0]==0xFF && bytes[1]==0xFE && bytes[2]==0x00 && bytes[3]==0x00)))
    encoding=NSUTF32StringEncoding;
   else if((length>=2) && ((bytes[0]==0xFE && bytes[1]==0xFF) || (bytes[0]==0xFF && bytes[1]==0xFE)))
    encoding=NSUnicodeStringEncoding;
   else if(length>=3 && bytes[0]==0xEF && bytes[1]==0xBB && bytes[2]==0xBF){
    encoding=NSUTF8StringEncoding;
    bytes+=3;
    length-=3;
   }
   else {
    CFStringRef check=CFStringCreateWithBytes(NULL, bytes, (CFIndex)length, kCFStringEncodingUTF8, false);

    if(check!=NULL){
     encoding=NSUTF8StringEncoding;
     CFRelease(check);
    }
   }

   string=[self initWithBytes:bytes length:length encoding:encoding];
   if (string==nil){
    //TODO: Should fill the NSError here with something about "no encoding found".
   }

   if (encodingp!=NULL)
    *encodingp=encoding;

   return string;
}

-initWithUTF8String:(const char *)utf8 {
   return [self initWithBytes:utf8 length:strlen(utf8) encoding:NSUTF8StringEncoding];
}

-initWithBytes:(const void *)bytes length:(NSUInteger)length encoding:(NSStringEncoding)encoding {
    NSDeallocateObject(self);

    // Every encoding fits in 32 bits; one kept in an int is sign-extended
    // on its way here (iTerm2's CharArrayToString) and names the same one.
    encoding=(uint32_t)encoding;

    // UTF-16 and UTF-32 in a stated byte order (NSStringUnicodeEncodings).
    if (NSStringIsUTF16Or32(encoding)) {
        NSUInteger decodedLength;
        unichar *decoded = NSStringDecodeUTF16Or32(bytes, length, encoding, &decodedLength);
        NSString *string;

        if (decoded == NULL)
            return nil;
        string = NSCFStringNewWithCharacters(NULL, decoded, decodedLength, NO);
        free(decoded);
        return (id)string;
    }
    // Malformed UTF-8 makes no string, as on macOS (the CF path below would
    // read it as Latin 1).
    if (encoding == NSUTF8StringEncoding && !NSUTF8IsValid(bytes, length))
        return nil;

    if (encoding == defaultEncoding()) {
        return (NSString_placeholder *)NSCFStringNewWithBytes(NULL, bytes, length, encoding);
    }

    switch(encoding) {
        NSUInteger resultLength;
        unichar *characters;

        case NSUnicodeStringEncoding:
            characters = NSUnicodeFromBytes(bytes, length, &resultLength);
            return (NSString_placeholder *)NSCFStringNewWithCharacters(NULL, characters, resultLength, YES);

        case NSNEXTSTEPStringEncoding:
            return (NSString_placeholder *)NSCFStringNewWithBytes(NULL, bytes, length, encoding);

// FIX, not nextstep
        case NSASCIIStringEncoding:
        case NSNonLossyASCIIStringEncoding:
            return (NSString_placeholder *)NSCFStringNewWithBytes(NULL, bytes, length, encoding);

        case NSISOLatin1StringEncoding:
            return (NSString_placeholder *)NSCFStringNewWithBytes(NULL, bytes, length, encoding);

        case NSSymbolStringEncoding:
            characters = NSSymbolToUnicode(bytes, length, &resultLength, NULL);
            return (NSString_placeholder *)NSCFStringNewWithCharacters(NULL, characters, resultLength, YES);

        case NSUTF8StringEncoding:
            characters = NSUTF8ToUnicode(bytes, length, &resultLength, NULL);
            return (NSString_placeholder *)NSCFStringNewWithCharacters(NULL, characters, resultLength, YES);

        case NSWindowsCP1252StringEncoding:
            return (NSString_placeholder *)NSCFStringNewWithBytes(NULL, bytes, length, encoding);

        case NSMacOSRomanStringEncoding:
            return (NSString_placeholder *)NSCFStringNewWithBytes(NULL, bytes, length, encoding);

        case NSUTF16LittleEndianStringEncoding:
            characters = NSUnicodeFromBytesUTF16LittleEndian(bytes, length, &resultLength);
            return (NSString_placeholder *)NSCFStringNewWithCharacters(NULL, characters, resultLength, YES);

        case NSUTF16BigEndianStringEncoding:
            characters = NSUnicodeFromBytesUTF16BigEndian(bytes, length, &resultLength);
            return (NSString_placeholder *)NSCFStringNewWithCharacters(NULL, characters, resultLength, YES);

        default: {
            // Let's convert the encoding to unicode and use that
            unichar *unicodePtr = NSBytesToUnicode(bytes, length, encoding, &resultLength, NULL);
            NSCLog("-[NSString_placeholder initWithBytes:] trying CoreFoundation fallback");
            int maxCharLen = length, usedCharLen = 0;
            CFStringEncodingBytesToUnicode(encoding, 0, bytes, length, &resultLength, unicodePtr, maxCharLen, &usedCharLen);
            if (unicodePtr) {
                return (NSString_placeholder *)NSCFStringNewWithCharacters(NULL, unicodePtr, resultLength, YES);
            }
        }
            break;
    }

    NSRaiseException(NSInvalidArgumentException, nil, _cmd, @"encoding %d not (yet) implemented", encoding);
    return nil;
}

-initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length encoding:(NSStringEncoding)encoding freeWhenDone:(BOOL)freeWhenDone {
   NSString *string=[self initWithBytes:bytes length:length encoding:encoding];

   if(freeWhenDone)
    NSZoneFree(NSZoneFromPointer(bytes),bytes);

   return string;
}

-initWithContentsOfFile:(NSString *)path {
   return [self initWithContentsOfFile:path usedEncoding:NULL error:NULL];
}

-initWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)encoding error:(NSError **)error {
   NSData *data=[NSData dataWithContentsOfFile:path options:0 error:error];

   if(data==nil){
    [self dealloc];
    return nil; // error should contain the reason already.
   }

   return [self initWithFileData:data encoding:encoding error:error];
}

-initWithContentsOfFile:(NSString *)path usedEncoding:(NSStringEncoding *)encoding error:(NSError **)error {
   NSData *data=[NSData dataWithContentsOfFile:path options:0 error:error];

   if(data==nil){
    [self dealloc];
    return nil;
   }

   return [self initWithFileData:data usedEncoding:encoding error:error];
}

-initWithContentsOfURL:(NSURL *)url encoding:(NSStringEncoding)encoding error:(NSError **)error {
   NSData *data=[NSData dataWithContentsOfURL:url options:0 error:error];

   if(data==nil){
    [self dealloc];
    return nil;
   }

   return [self initWithFileData:data encoding:encoding error:error];
}

-initWithContentsOfURL:(NSURL *)url usedEncoding:(NSStringEncoding *)encoding error:(NSError **)error {
   NSData *data=[NSData dataWithContentsOfURL:url options:0 error:error];

   if(data==nil){
    [self dealloc];
    return nil;
   }

   return [self initWithFileData:data usedEncoding:encoding error:error];
}

+(const NSStringEncoding *)availableStringEncodings {
    static NSStringEncoding *stringEncodings = NULL;

    if (!stringEncodings) {
        NSString *path=[[NSBundle bundleForClass:self] pathForResource:@"NSStringEncodingNames" ofType:@"plist"];
        if(path!=nil){
            NSDictionary *plist=[[NSDictionary alloc] initWithContentsOfFile:path];

            stringEncodings = malloc(sizeof(NSStringEncoding) * [plist count] + 1);

            NSEnumerator *keyEnumerator = [plist keyEnumerator];
            int index = 0;
            NSString *key = nil;

            while ((key = [keyEnumerator nextObject])) {
                stringEncodings[index++] = [key intValue];
            }

            stringEncodings[index] = 0;

            [plist release];
        } else {
            stringEncodings = malloc(sizeof(NSStringEncoding) * 1);
            stringEncodings[0] = 0;
        }
    }

    return stringEncodings;
}

// Minkar: CoreFoundation's name for it ("Unicode (UTF-8)"); the
// hexadecimal number only for an encoding neither table knows.
+(NSString *)localizedNameOfStringEncoding:(NSStringEncoding)encoding {
   CFStringEncoding cfEncoding=CFStringConvertNSStringEncodingToEncoding(encoding);
   CFStringRef      cfName=(cfEncoding!=kCFStringEncodingInvalidId)?CFStringGetNameOfEncoding(cfEncoding):NULL;

   if(cfName!=NULL)
    return [NSString stringWithString:(NSString *)cfName];

   NSString *result=[NSString stringWithFormat:@"0x%08X",(unsigned)encoding];
   NSString *path=[[NSBundle bundleForClass:self] pathForResource:@"NSStringEncodingNames" ofType:@"plist"];

   if(path!=nil){
    NSDictionary *plist=[[NSDictionary alloc] initWithContentsOfFile:path];
    NSString     *check=[plist objectForKey:result];

    if(check!=nil)
     result=[[check retain] autorelease];

    [plist release];
   }

   return result;
}

+stringWithCharacters:(const unichar *)unicode length:(NSUInteger)length {
   return [[[self allocWithZone:NULL] initWithCharacters:unicode length:length] autorelease];
}

+string {
   return [[[self allocWithZone:NULL] init] autorelease];
}

+stringWithCString:(const char *)cString length:(NSUInteger)length {
   return [[[self allocWithZone:NULL] initWithCString:cString length:length] autorelease];
}

+stringWithCString:(const char *)cString encoding:(NSStringEncoding)encoding {
   return [[[self allocWithZone:NULL] initWithCString:cString encoding:encoding] autorelease];
}

+stringWithCString:(const char *)cString {
   return [[[self allocWithZone:NULL] initWithCString:cString] autorelease];
}

+stringWithString:(NSString *)string {
   return [[[self allocWithZone:NULL] initWithString:string] autorelease];
}

+stringWithFormat:(NSString *)format,... {
   va_list arguments;

   va_start(arguments,format);
   id result;

   result=[[[self allocWithZone:NULL] initWithFormat:format arguments:arguments] autorelease];

   va_end(arguments);

   return result;
}

+stringWithContentsOfFile:(NSString *)path {
   return [[[self allocWithZone:NULL] initWithContentsOfFile:path] autorelease];
}

+stringWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)encoding error:(NSError **)error {
   return [[[self allocWithZone:NULL] initWithContentsOfFile:path encoding:encoding error:error] autorelease];
}

+stringWithContentsOfFile:(NSString *)path usedEncoding:(NSStringEncoding *)encoding error:(NSError **)error {
   return [[[self allocWithZone:NULL] initWithContentsOfFile:path usedEncoding:encoding error:error] autorelease];
}

+stringWithContentsOfURL:(NSURL *)url encoding:(NSStringEncoding)encoding error:(NSError **)error {
   return [[[self allocWithZone:NULL] initWithContentsOfURL:url encoding:encoding error:error] autorelease];
}

+stringWithContentsOfURL:(NSURL *)url usedEncoding:(NSStringEncoding *)encoding error:(NSError **)error {
   return [[[self allocWithZone:NULL] initWithContentsOfURL:url usedEncoding:encoding error:error] autorelease];
}

+stringWithUTF8String:(const char *)utf8 {
   return [[[self allocWithZone:NULL] initWithUTF8String:utf8] autorelease]; // Minkar: self, so NSMutableString gives a mutable one;
}

+localizedStringWithFormat:(NSString *)format,... {
   va_list arguments;

   va_start(arguments,format);

   id result=NSAutorelease(NSStringNewWithFormat(format,[NSLocale currentLocale],arguments,NULL));

   va_end(arguments);

   return result;
}

-copy {
   return [self retain];
}

+(BOOL)supportsSecureCoding {
   return YES;
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-mutableCopy {
   return [[NSMutableString allocWithZone:NULL] initWithString:self];
}

-mutableCopyWithZone:(NSZone *)zone {
   return [[NSMutableString allocWithZone:zone] initWithString:self];
}

-(Class)classForCoder {
   return objc_lookUpClass("NSString");
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    NSString          *string=[keyed decodeObjectForKey:@"NS.string"];

    return [self initWithString:string];
   }
   else {
    /* An NSUnarchiver: the UTF-8 bytes NSArchiver wrote, into this very
       object (which may be a CoreFoundation string: it is not to be
       freed here). */
    NSUInteger length;
    char    *bytes;

    bytes=[coder decodeBytesWithReturnedLength:&length];
    return [self initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
   }
}

-(void)encodeWithCoder:(NSCoder *)coder {
   if([coder isKindOfClass:[NSKeyedArchiver class]]){
    NSKeyedArchiver *keyed=(NSKeyedArchiver *)coder;

    [keyed encodeObject:[NSString stringWithString:self] forKey:@"NS.string"];
   }
   else {
       NSUInteger length=[self length],utf8Length;
       unichar  *buffer = NSZoneMalloc(NULL,sizeof(unichar)*length);
       char    *utf8;
       
       [self getCharacters:buffer];
       utf8=NSUnicodeToUTF8(buffer,length,NO,&utf8Length,NULL,NO);
       [coder encodeBytes:utf8 length:utf8Length];
       NSZoneFree(NSZoneFromPointer(utf8),utf8);
       
       NSZoneFree(NULL,buffer);
   }
}

-(unichar)characterAtIndex:(NSUInteger)location {
   NSInvalidAbstractInvocation();
   return 0;
}

-(NSUInteger)length {
    printf("NSString length stub\n");
   return 0;
}

-(void)getCharacters:(unichar *)unicode range:(NSRange)range {
   NSInteger i,loc=range.location,len=range.length;

   for(i=0;i<len;i++)
    unicode[i]=[self characterAtIndex:loc+i];
}

-(void)getCharacters:(unichar *)unicode {
   NSRange range={0,[self length]};
   [self getCharacters:unicode range:range];
}

static inline BOOL isNumChar(unichar c)
{
   return ('0' <= c && c <= '9');
}


/* Minkar: the digits' value as atoi gave it for their copy, which was a
   stack array as long as the rest of the string: strtol's, LONG_MAX when
   it does not fit, then as an int. */
static inline unsigned uctoi(unichar *c, NSUInteger *len)
{
    NSUInteger i = 0;
    NSUInteger n = *len;
    unsigned long value = 0;

    while (i < n && isNumChar(c[i])) {
        unsigned long digit = c[i] - '0';

        if (value > (LONG_MAX - digit) / 10)
            value = LONG_MAX;
        else
            value = value * 10 + digit;
        i++;
    }
    *len = i;
    return (int)(long)value;
}


static inline NSComparisonResult compareCharacters(NSString *self,NSString *other,NSStringCompareOptions options,NSRange range,unichar *selfBuf,unichar *otherBuf,NSUInteger otherLength){
   NSUInteger i,j,il,jl;
   int      numResult;

   [self getCharacters:selfBuf range:range];
   [other getCharacters:otherBuf];

   if(options&NSCaseInsensitiveSearch){
    NSUnicodeToUppercase(selfBuf,range.length);
    NSUnicodeToUppercase(otherBuf,otherLength);
   }

   if(options&NSNumericSearch) {
    for(i=0,j=0;i<range.length && j<otherLength;i++,j++) {
     if(isNumChar(selfBuf[i]) && isNumChar(otherBuf[j])) {
      /* Minkar: what is left of each string, not its whole length: the
         digits were read on past the end of the buffer. */
      il=range.length-i;
      jl=otherLength-j;
      numResult=uctoi(&selfBuf[i],&il)-uctoi(&otherBuf[j],&jl);
      if(numResult<0)
       return NSOrderedAscending;
      else if(numResult>0)
       return NSOrderedDescending;
      i+=il;
      j+=jl;
      /* Minkar: a number that ends either string leaves nothing to read
         after it; what is left decides, below. It read the character past
         the end, outside the buffer. */
      if(i>=range.length || j>=otherLength)
       break;
     }
     if(selfBuf[i]<otherBuf[j])
      return NSOrderedAscending;
     else if(selfBuf[i]>otherBuf[j])
      return NSOrderedDescending;
    }
    /* Minkar: the string with something left is the greater one. The same
       number can take more characters in one string than in the other
       ("a07" and "a7x"), so the whole lengths do not tell. */
    if((i<range.length)!=(j<otherLength))
     return (i<range.length)?NSOrderedDescending:NSOrderedAscending;
   }
   else {
   for(i=0;i<range.length && i<otherLength;i++)
    if(selfBuf[i]<otherBuf[i])
     return NSOrderedAscending;
    else if(selfBuf[i]>otherBuf[i])
     return NSOrderedDescending;
   }

   if(range.length==otherLength)
    return NSOrderedSame;

   return (i<otherLength)?NSOrderedAscending:NSOrderedDescending;
}

/* Minkar: both strings' characters go through small fixed buffers, or the
   heap when they are more; they were stack arrays as long as them. */
static NSComparisonResult compareWithOptions(NSString *self,NSString *other,NSStringCompareOptions options,NSRange range){
   NSUInteger otherLength=[other length];
   unichar    stackSelf[NSScratchSmallCharacters],stackOther[NSScratchSmallCharacters];
   unichar   *selfBuf=NSScratchAllocate(stackSelf,sizeof(stackSelf),range.length,sizeof(unichar));
   unichar   *otherBuf=NSScratchAllocate(stackOther,sizeof(stackOther),otherLength,sizeof(unichar));
   NSComparisonResult result;

   if(selfBuf==stackSelf && otherBuf==stackOther)
    return compareCharacters(self,other,options,range,selfBuf,otherBuf,otherLength);
   if(selfBuf==NULL || otherBuf==NULL){
    NSScratchFree(selfBuf,stackSelf);
    NSScratchFree(otherBuf,stackOther);
    NSScratchRaiseNoMemory(MAX(range.length,otherLength));
   }
   @try {
    result=compareCharacters(self,other,options,range,selfBuf,otherBuf,otherLength);
   }
   @finally {
    NSScratchFree(selfBuf,stackSelf);
    NSScratchFree(otherBuf,stackOther);
   }
   return result;
}

// Several methods below are CoreFoundation's string functions on a copy of
// self's characters (self may be any NSString subclass). Minkar: they
// were unimplemented before.
static CFStringRef NSStringCopyCF(NSString *self) {
   NSUInteger length=[self length];
   unichar   *buffer=NSZoneMalloc(NULL,(length+1)*sizeof(unichar));
   CFStringRef result;

   [self getCharacters:buffer];
   result=CFStringCreateWithCharacters(NULL,buffer,length);
   NSZoneFree(NULL,buffer);
   return result;
}

// NSStringCompareOptions as CFStringCompareFlags: the same bits, except
// that CF searches literally unless told kCFCompareNonliteral, and
// Foundation the other way round.
static CFStringCompareFlags NSStringCFCompareFlags(NSStringCompareOptions options) {
   CFStringCompareFlags flags=options&(NSCaseInsensitiveSearch|NSBackwardsSearch|NSAnchoredSearch|
      NSNumericSearch|NSDiacriticInsensitiveSearch|NSWidthInsensitiveSearch|NSForcedOrderingSearch);

   if(!(options&NSLiteralSearch))
    flags|=kCFCompareNonliteral;
   return flags;
}

static CFLocaleRef NSStringCopyCFLocale(NSLocale *locale) {
   if(locale==nil)
    return NULL;
   return CFLocaleCreate(NULL,(CFStringRef)[locale localeIdentifier]);
}

static NSString *NSStringFromCF(CFStringRef string) {
   return [(NSString *)string autorelease];
}

-(NSComparisonResult)compare:(NSString *)other options:(NSStringCompareOptions)options range:(NSRange)range locale:(NSLocale *)locale {
   if(locale==nil)
    return compareWithOptions(self,other,options,range);

   CFStringRef  me=NSStringCopyCF(self),them=NSStringCopyCF(other);
   CFLocaleRef  cfLocale=NSStringCopyCFLocale(locale);
   CFComparisonResult result=CFStringCompareWithOptionsAndLocale(me,them,
      CFRangeMake(range.location,range.length),
      NSStringCFCompareFlags(options)|kCFCompareLocalized,cfLocale);

   CFRelease(me);
   CFRelease(them);
   if(cfLocale!=NULL)
    CFRelease(cfLocale);
   return (NSComparisonResult)result;
}

-(NSComparisonResult)compare:(NSString *)other options:(NSStringCompareOptions)options range:(NSRange)range {
   return compareWithOptions(self,other,options,range);
}

// but improve the case conversion
-(NSComparisonResult)compare:(NSString *)other options:(NSStringCompareOptions)options {
   return compareWithOptions(self,other,options,NSMakeRange(0,[self length]));
}

-(NSComparisonResult)compare:(NSString *)other {
   return compareWithOptions(self,other,0,NSMakeRange(0,[self length]));
}

-(NSComparisonResult)caseInsensitiveCompare:(NSString *)other {
   return compareWithOptions(self,other,NSCaseInsensitiveSearch,NSMakeRange(0,[self length]));
}

-(NSComparisonResult)localizedCompare:(NSString *)other {
   return [self compare:other options:0 range:NSMakeRange(0,[self length])
                 locale:[NSLocale currentLocale]];
}
-(NSComparisonResult)localizedCaseInsensitiveCompare:(NSString *)other {
   return [self compare:other options:NSCaseInsensitiveSearch range:NSMakeRange(0,[self length])
                 locale:[NSLocale currentLocale]];
}

// The same hash as CoreFoundation gives a CFString with these characters,
// so equal strings hash alike whatever their class. Minkar: this used
// another function than NSCFString, so @"a" and an NSMutableString "a"
// were equal but hashed differently.
extern CFHashCode CFStringHashCharacters(const UniChar *characters, CFIndex len);

-(NSUInteger)hash {
   NSUInteger length=[self length];
   unichar    small[128];
   unichar   *unicode=(length<=128)?small:NSZoneMalloc(NULL,length*sizeof(unichar));
   NSUInteger result;

   [self getCharacters:unicode range:NSMakeRange(0,length)];
   result=CFStringHashCharacters(unicode,(CFIndex)length);
   if(unicode!=small)
    NSZoneFree(NULL,unicode);
   return result;
}

static inline BOOL isEqualString(NSString *str1,NSString *str2){
   if(str2==nil)
    return NO;
   if(str1==str2)
    return YES;
   else {
    NSUInteger length1=[str1 length],length2=[str2 length];

    if(length1!=length2)
     return NO;
    if(length1==0)
     return YES;
    else {
    unichar  *buffer1 = NSZoneMalloc(NULL, sizeof(unichar) * length1);
    unichar  *buffer2 = NSZoneMalloc(NULL, sizeof(unichar) * length2);

     int      i;

     [str1 getCharacters:buffer1];
     [str2 getCharacters:buffer2];

     for(i=0;i<length1;i++) {
         if(buffer1[i]!=buffer2[i]) {
             NSZoneFree(NULL, buffer1);
             NSZoneFree(NULL, buffer2);
           return NO;
         }
      }
     NSZoneFree(NULL, buffer1);
     NSZoneFree(NULL, buffer2);
     return YES;
    }
   }
}


-(BOOL)isEqual:other {
   if(self==other)
    return YES;

   if(other==nil)
    return NO;

#if 1
   if([other _cfTypeID]!=kNSCFTypeString)
    return NO;
#else
   if(!NSObjectIsKindOfClass(other,objc_lookUpClass("NSString")))
    return NO;
#endif

   return isEqualString(self,other);
}


-(BOOL)isEqualToString:(NSString *)other {
   return isEqualString(self,other);
}

-(BOOL)hasPrefix:(NSString *)prefix {
    NSUInteger i,selfLength=[self length], prefixLength=[prefix length];
    unichar  *selfBuf = NSZoneMalloc(NULL, sizeof(unichar) * selfLength);
    unichar  *prefixBuf = NSZoneMalloc(NULL, sizeof(unichar) * prefixLength);
    
    if(prefixLength>selfLength) {
        NSZoneFree(NULL, selfBuf);
        NSZoneFree(NULL, prefixBuf);
        return NO;
    }
    
    [self getCharacters:selfBuf];
    [prefix getCharacters:prefixBuf];
    
    for(i=0;i<prefixLength;i++) {
        if(selfBuf[i]!=prefixBuf[i]) {
            NSZoneFree(NULL, selfBuf);
            NSZoneFree(NULL, prefixBuf);
            
            return NO;
        }
    }
    NSZoneFree(NULL, selfBuf);
    NSZoneFree(NULL, prefixBuf);
    return YES;
}


-(BOOL)hasSuffix:(NSString *)suffix {
    NSUInteger i,selfLength=[self length],suffixLength=[suffix length];
    NSUInteger offset=selfLength-suffixLength;
    unichar  *selfBuf = NSZoneMalloc(NULL, sizeof(unichar) * selfLength);
    unichar  *suffixBuf = NSZoneMalloc(NULL, sizeof(unichar) * suffixLength);
    
    
    [self getCharacters:selfBuf];
    [suffix getCharacters:suffixBuf];
    
    if(suffixLength>selfLength) {
        NSZoneFree(NULL, selfBuf);
        NSZoneFree(NULL, suffixBuf);
        return NO;
    }
    
    for(i=0;i<suffixLength;i++) {
        if(selfBuf[offset+i]!=suffixBuf[i]) {
            NSZoneFree(NULL, selfBuf);
            NSZoneFree(NULL, suffixBuf);
            return NO;
        }
    }
    
    NSZoneFree(NULL, selfBuf);
    NSZoneFree(NULL, suffixBuf);
    return YES;
}

// Knuth-Morris-Pratt string search
static inline void computeNext(NSInteger next[],unichar patbuffer[],NSInteger patlength){
    NSInteger i=0,j=-1;
    
    next[i]=j;
    while(i<patlength){
        while(j>=0 && patbuffer[j]!=patbuffer[i]) {
            j = next[j];
        }
        
        i++;
        j++;
        next[i]=j;
    }
}

static inline NSRange rangeOfPatternNext(unichar *buffer,unichar *patbuffer,NSInteger *next,NSUInteger patlength,NSRange range){
    NSInteger i=range.location,j=0;
    NSInteger end = range.location + range.length;
    
    while (i < end) {
        while (j >= 0 && buffer[i] != patbuffer[j]) {
            j = next[j];
        }
        
        i++;
        j++;
        
        if (j == patlength) {
            return NSMakeRange(i - patlength, patlength);
        }
    }
    
    return NSMakeRange(NSNotFound,0);
}

static inline void reverseString(unichar *buf, NSUInteger len) {
    NSUInteger i;
    NSUInteger half = len / 2;
    for (i = 0; i < half; i++) {
        unichar t = buf[len-1-i];
        buf[len-1-i] = buf[i];
        buf[i] = t;
    }
}

-(NSRange)rangeOfString:(NSString *)string options:(NSStringCompareOptions)options range:(NSRange)range locale:(NSLocale *)locale {
   NSRange result=NSMakeRange(NSNotFound,0);

   if(range.location>[self length] || range.length>[self length]-range.location)
    [NSException raise:NSRangeException format:@"-[%@ %s] range {%lu, %lu} out of bounds; string length %lu",
       [self class],sel_getName(_cmd),(unsigned long)range.location,(unsigned long)range.length,
       (unsigned long)[self length]];
   if([string length]==0)
    return result;

   if(options&NSRegularExpressionSearch){
    NSRegularExpressionOptions reOptions=(options&NSCaseInsensitiveSearch)?NSRegularExpressionCaseInsensitive:0;
    NSRegularExpression *re=[NSRegularExpression regularExpressionWithPattern:string options:reOptions error:NULL];
    NSMatchingOptions matching=(options&NSAnchoredSearch)?NSMatchingAnchored:0;

    if(re==nil)
     return result;
    return [re rangeOfFirstMatchInString:self options:matching range:range];
   }

   CFStringRef me=NSStringCopyCF(self),them=NSStringCopyCF(string);
   CFLocaleRef cfLocale=NSStringCopyCFLocale(locale);
   CFRange     found;

   if(CFStringFindWithOptionsAndLocale(me,them,CFRangeMake(range.location,range.length),
        NSStringCFCompareFlags(options)|(locale!=nil?kCFCompareLocalized:0),cfLocale,&found))
    result=NSMakeRange(found.location,found.length);
   CFRelease(me);
   CFRelease(them);
   if(cfLocale!=NULL)
    CFRelease(cfLocale);
   return result;
}

-(NSRange)rangeOfString:(NSString *)pattern options:(NSStringCompareOptions)options range:(NSRange)range {
    // This search knows literal, case-insensitive and backwards matching;
    // CF does the rest. Minkar: the other options were ignored, and an
    // anchored search matched only at index 0, not at the range's start.
    if(options&~(NSStringCompareOptions)(NSLiteralSearch|NSCaseInsensitiveSearch|NSBackwardsSearch))
     return [self rangeOfString:pattern options:options range:range locale:nil];

    NSUInteger length=[self length];
    NSUInteger patlength=[pattern length];
    // Minkar: the pattern's table, small on the stack, on the heap when the
    // pattern is long; it was a stack array as long as the pattern. Nothing
    // that can raise runs while it is held.
    NSInteger  stackNext[32],*next;
    
    if(patlength==0) {
        return NSMakeRange(NSNotFound,0);
    }
    
    if(range.location+range.length>[self length]) {
        [NSException raise:NSRangeException format:@"-[%@ %s] range %d,%d beyond length %d",object_getClass(self),sel_getName(_cmd),range.location,range.length,[self length]];
    }
    
    unichar  *buffer = NSZoneMalloc(NULL, sizeof(unichar) * length);
    unichar  *patbuffer = NSZoneMalloc(NULL, sizeof(unichar) * patlength+1);

    [self getCharacters:buffer];
    [pattern getCharacters:patbuffer];
    
    // it seems that this search is always literal anyway, so the NSLiteralSearch option can be ignored...?
    options &= ~((unsigned)NSLiteralSearch);
    
    if(options & NSCaseInsensitiveSearch) {
        NSUnicodeToUppercase(buffer,length);
        NSUnicodeToUppercase(patbuffer,patlength);
    }
    
    if(options & NSBackwardsSearch) {
        reverseString(buffer, length);
        reverseString(patbuffer, patlength);
        range.location = length - (range.location + range.length);
    }
    
    next = NSScratchAllocate(stackNext, sizeof(stackNext), patlength + 1, sizeof(NSInteger));
    if(next == NULL) {
        NSZoneFree(NULL, buffer);
        NSZoneFree(NULL, patbuffer);
        NSScratchRaiseNoMemory(patlength + 1);
    }
    computeNext(next,patbuffer,patlength);
    
    NSRange foundRange = rangeOfPatternNext(buffer,patbuffer,next,patlength,range);
    NSScratchFree(next, stackNext);
    if(options & NSAnchoredSearch && foundRange.location != 0) {
        NSZoneFree(NULL, buffer);
        NSZoneFree(NULL, patbuffer);
        return NSMakeRange(NSNotFound,0);
    }
    
    if((options & NSBackwardsSearch) && foundRange.location != NSNotFound) {
        foundRange.location = length - foundRange.location - foundRange.length;
    }
    NSZoneFree(NULL, buffer);
    NSZoneFree(NULL, patbuffer);
    return foundRange;
}

-(NSRange)rangeOfString:(NSString *)string options:(NSStringCompareOptions)options {
   NSRange range=NSMakeRange(0,[self length]);

   return [self rangeOfString:string options:options range:range];
}

-(NSRange)rangeOfString:(NSString *)string {
   return [self rangeOfString:string options:0];
}

-(NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set
                          options:(NSStringCompareOptions)options range:(NSRange)range {
   // One character (two units for a surrogate pair), as on macOS. Minkar:
   // a forward search returned the whole run of matching characters, and
   // NSAnchoredSearch was unimplemented.
   const BOOL backwards=(options&NSBackwardsSearch)?YES:NO;
   const BOOL anchored=(options&NSAnchoredSearch)?YES:NO;
   unichar   *buffer;
   NSUInteger i;
   NSRange    result=NSMakeRange(NSNotFound,0);

   if(range.length<1)
    return result;
   buffer=NSZoneMalloc(NULL,sizeof(unichar)*range.length);
   [self getCharacters:buffer range:range];

   for(i=0;i<range.length;i++){
    NSUInteger at=backwards?range.length-1-i:i,start=at,units=1;
    UTF32Char  c=buffer[at];

    // A surrogate pair is one character, whichever end is reached first.
    if(c>=0xD800 && c<=0xDBFF && at+1<range.length && buffer[at+1]>=0xDC00 && buffer[at+1]<=0xDFFF){
     c=0x10000+((c-0xD800)<<10)+(buffer[at+1]-0xDC00);
     units=2;
    }
    else if(c>=0xDC00 && c<=0xDFFF && at>0 && buffer[at-1]>=0xD800 && buffer[at-1]<=0xDBFF){
     c=0x10000+((buffer[at-1]-0xD800)<<10)+(c-0xDC00);
     start=at-1;
     units=2;
    }
    if(units==2 ? [set longCharacterIsMember:c] : [set characterIsMember:(unichar)c]){
     result=NSMakeRange(range.location+start,units);
     break;
    }
    if(anchored)
     break;
    if(units==2)
     i++;           // both units of the pair are done
   }
   NSZoneFree(NULL,buffer);
   return result;
}

// FIX
-(NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set
   options:(NSStringCompareOptions)options {
   return [self rangeOfCharacterFromSet:set options:options range:NSMakeRange(0,[self length])];
}

-(NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set {
   return [self rangeOfCharacterFromSet:set options:0];
}

-(void)getLineStart:(NSUInteger *)startp end:(NSUInteger *)endp contentsEnd:(NSUInteger *)contentsEndp forRange:(NSRange)range {
    NSUInteger start=range.location;
    /* Minkar: the line that holds the range's last character, or for an
     * empty range the one that holds its location (it was the line before
     * it, so code walking lines with empty ranges never moved on). */
    NSUInteger end=(range.length>0)?NSMaxRange(range)-1:range.location;
    NSUInteger contentsEnd=end;
    NSUInteger length=[self length];
    unichar  *buffer = NSZoneMalloc(NULL, sizeof(unichar) * length);
    
    enum {
        scanning,gotR,done
    } state=scanning;
    
    [self getCharacters:buffer];
    
    /*
     U+000D (\r or CR), U+2028 (Unicode line separator), U+000A (\n or LF)
     U+2029 (Unicode paragraph separator), \r\n, in that order (also known as CRLF)
     */
    
    for(;start!=0;start--) {
        unichar check=buffer[start-1];
        
        if(check==0x2028 || check==0x000A || check==0x2029 || check==0x0085)
            break;
        
        if(check==0x000D && (start>=length || buffer[start]!=0x000A))
            break;
    }
    
    for(;end<length && state!=done;end++){
        unichar check=buffer[end];
        
        if(state==scanning){
            if(check==0x000D){
                contentsEnd=end;
                state=gotR;
            }
            // 0x0085 is undocumented, unicode next line
            else if(check==0x2028 || check==0x000A || check==0x2029 || check==0x0085){
                contentsEnd=end;
                state=done;
            }
        }
        else if(state==gotR){
            if(check!=0x000A){
                end--;
            }
            state=done;
        }
    }
    
    if((end >= length) && (state!=done))
    {
        contentsEnd = end;
    }
    
    if(startp!=NULL)
        *startp=start;
    if(endp!=NULL)
        *endp=end;
    if(contentsEndp!=NULL)
        *contentsEndp=contentsEnd;
    
    NSZoneFree(NULL, buffer);
}

-(NSRange)lineRangeForRange:(NSRange)range {
   NSRange  result;
   NSUInteger start,end;

   [self getLineStart:&start end:&end contentsEnd:NULL forRange:range];
   result.location=start;
   result.length=end-start;

   return result;
}

-(void)getParagraphStart:(NSUInteger *)startp end:(NSUInteger *)endp contentsEnd:(NSUInteger *)contentsEndp forRange:(NSRange)range {
/*
 Documentation does not specify exact getParagraphStart: behavior, only mentioning it is similar to getLineStart:
 The difference is that getParagraphStart: does not delimit on line terminators 0x0085 and 0x2028
 */
    NSUInteger start=range.location;
    // As in getLineStart: an empty range's paragraph holds its location.
    NSUInteger end=(range.length>0)?NSMaxRange(range)-1:range.location;
    NSUInteger contentsEnd=end;
    NSUInteger length=[self length];
    unichar  *buffer = NSZoneMalloc(NULL, sizeof(unichar) * length);
    
    enum {
        scanning,gotR,done
    } state=scanning;
    
    [self getCharacters:buffer];
    
    for(;start!=0;start--) {
        unichar check=buffer[start-1];
        
        if(check==0x2028 || check==0x000A || check==0x2029)
            break;
        
        if(check==0x000D && (start>=length || buffer[start]!=0x000A))
            break;
    }
    
    for(;end<length && state!=done;end++){
        unichar check=buffer[end];
        
        if(state==scanning){
            if(check==0x000D){
                contentsEnd=end;
                state=gotR;
            }
            else if(check==0x000A || check==0x2029){
                contentsEnd=end;
                state=done;
            }
        }
        else if(state==gotR){
            if(check!=0x000A){
                end--;
            }
            state=done;
        }
    }
    
    if((end >= length) && (state!=done))
    {
        contentsEnd = end;
    }
    
    if(startp!=NULL)
        *startp=start;
    if(endp!=NULL)
        *endp=end;
    if(contentsEndp!=NULL)
        *contentsEndp=contentsEnd;
    
    NSZoneFree(NULL, buffer);
}

-(NSRange)paragraphRangeForRange:(NSRange)range {
   NSRange  result;
   NSUInteger start,end;

   [self getParagraphStart:&start end:&end contentsEnd:NULL forRange:range];
   result.location=start;
   result.length=end-start;

   return result;
}

-(NSString *)substringWithRange:(NSRange)range {
   unichar *unicode;

   if(NSMaxRange(range)>[self length])
    [NSException raise:NSRangeException format:@"-[%@ %s] range %d,%d beyond length %d",object_getClass(self),sel_getName(_cmd),range.location,range.length,[self length]];

   if(range.length==0)
    return @"";

   unicode=NSZoneMalloc(NULL, sizeof(unichar)*range.length);

   [self getCharacters:unicode range:range];

   return [[[NSString alloc] initWithCharactersNoCopy:unicode length:range.length freeWhenDone:YES] autorelease];
}

-(NSString *)substringFromIndex:(NSUInteger)location {
   NSRange range={location,[self length]-location};

   if(location>[self length])
    [NSException raise:NSRangeException format:@"-[%@ %s] index %d beyond length %d",object_getClass(self),sel_getName(_cmd),location,[self length]];

   return [self substringWithRange:range];
}

-(NSString *)substringToIndex:(NSUInteger)location {
   NSRange range={0,location};

   if(location==[self length])
    return [[self copy] autorelease];

   if(location>[self length])
    [NSException raise:NSRangeException format:@"-[%@ %s] index %d beyond length %d",object_getClass(self),sel_getName(_cmd),location,[self length]];

   return [self substringWithRange:range];
}

-(BOOL)boolValue {
    NSUInteger i,length=[self length];
    
    if(length==0) {
        return NO;
    }
    unichar  *buffer = NSZoneMalloc(NULL, sizeof(unichar) * length);
    
    [self getCharacters:buffer];
    NSCharacterSet *set=[NSCharacterSet whitespaceCharacterSet];
    
    for(i=0;i<length;i++)
        if(![set characterIsMember:buffer[i]])
            break;
    
    if(i==length) {
        NSZoneFree(NULL, buffer);
        return NO;
    }
    
    if(buffer[i]=='Y' || buffer[i]=='y' || buffer[i]=='T' || buffer[i]=='t') {
        NSZoneFree(NULL, buffer);
        return YES;
    }
    
    if(buffer[i]=='-' || buffer[i]=='+')
        i++;
    
    for(;i<length;i++)
        if(buffer[i]!='0')
            break;
    
    if(i==length) {
        NSZoneFree(NULL, buffer);
        return NO;
    }
    
    if(buffer[i]>='1' && buffer[i]<='9') {
        NSZoneFree(NULL, buffer);
        return YES;
    }
    
    NSZoneFree(NULL, buffer);
    return NO;
}

-(int)intValue {
   long long llvalue=[self longLongValue];

   if(llvalue>INT_MAX)
    llvalue=INT_MAX;
   if(llvalue<INT_MIN)
    llvalue=INT_MIN;

   return llvalue;
}

-(NSInteger)integerValue {
   return [self intValue];
}

-(long long)longLongValue {
    NSUInteger pos,length=[self length];
    int        sign=1;
    long long  value=0;
    
    if(length==0)
        return 0;
    
    unichar  *unicode = NSZoneMalloc(NULL, sizeof(unichar) * length);
    [self getCharacters:unicode];
    
    for(pos=0;pos<length;pos++)
        if(unicode[pos]>' ')
            break;
    
    
    if(unicode[0]=='-'){
        sign=-1;
        pos++;
    }
    else if(unicode[0]=='+'){
        sign=1;
        pos++;
    }
    
    for(;pos<length;pos++){
        if(unicode[pos]<'0' || unicode[pos]>'9')
            break;
        
        value*=10;
        value+=unicode[pos]-'0';
    }
    
    NSZoneFree(NULL, unicode);
    return sign*value;
}

-(float)floatValue {
    return (float)[self doubleValue];
}

-(double)doubleValue {
    NSUInteger pos,length=[self length];
    double   sign=1,value=0;
    
    if(length==0)
        return 0.0;
    
    unichar  *unicode = NSZoneMalloc(NULL, sizeof(unichar) * length);
    
    [self getCharacters:unicode];
    
    // skip any leading whitespaces
    for(pos=0;pos<length;pos++)
        if(unicode[pos]>' ')
            break;
    
    
    if(unicode[pos]=='-'){
        sign=-1;
        pos++;
    }
    else if(unicode[pos]=='+'){
        sign=1;
        pos++;
    }
    
    for(;pos<length;pos++){
        if(unicode[pos]<'0' || unicode[pos]>'9')
            break;
        
        value*=10;
        value+=unicode[pos]-'0';
    }
    
    if(pos<length && unicode[pos]=='.'){
        double multiplier=1;
        
        pos++;
        for(;pos<length;pos++){
            if(unicode[pos]<'0' || unicode[pos]>'9')
                break;
            
            multiplier/=10.0;
            value+=(unicode[pos]-'0')*multiplier;
        }
    }
    // Optional exponent part ([eE]{[+-]}nnnn)
    if (pos<length && (unicode[pos]=='e' || unicode[pos]=='E')) {
        pos++;
        
        double multiplier=1;
        int exponent = 0;
        int exponentSign = 1;
        if (unicode[pos]=='-') {
            exponentSign=-1;
            pos++;
        } else if(unicode[pos]=='+') {
            exponentSign=1;
            pos++;
        }
        
        for (;pos<length;pos++){
            if(unicode[pos]<'0' || unicode[pos]>'9') {
                break;
            }
            exponent *= 10;
            exponent += (unicode[pos]-'0');
        }
        value *= pow(10., exponent*exponentSign);
    }
    
    NSZoneFree(NULL, unicode);
    
    return sign*value;
}

/* Minkar: CoreFoundation's case mapping, with the whole Unicode table
 * (only ASCII changed before) and changes of length (ß gives SS). */
static NSString *NSStringMapCase(NSString *self, int mapping) {
   CFMutableStringRef copy=CFStringCreateMutableCopy(NULL,0,(CFStringRef)self);
   NSString          *result;

   if(copy==NULL)
    return [[self copy] autorelease];
   switch(mapping){
    case 0: CFStringLowercase(copy,NULL); break;
    case 1: CFStringUppercase(copy,NULL); break;
    default: CFStringCapitalize(copy,NULL); break;
   }
   result=[(NSString *)copy copy];
   CFRelease(copy);
   return [result autorelease];
}

-(NSString *)lowercaseString {
   return NSStringMapCase(self,0);
}

-(NSString *)uppercaseString {
   return NSStringMapCase(self,1);
}

-(NSString *)capitalizedString {
   return NSStringMapCase(self,2);
}

-(NSString *)stringByAppendingFormat:(NSString *)format,... {
   NSString *append,*result;
   va_list   list;

   va_start(list,format);

   append=[[NSString allocWithZone:NULL] initWithFormat:format arguments:list];
   result=[self stringByAppendingString:append];
   [append release];
   va_end(list);

   return result;
}

-(NSString *)stringByAppendingString:(NSString *)other {
   NSUInteger selfLength=[self length];
   NSUInteger otherLength=[other length];
   NSUInteger totalLength=selfLength+otherLength;
   unichar    *unicode=NSZoneMalloc(NULL,sizeof(unichar)*totalLength);

   [self getCharacters:unicode];
   [other getCharacters:unicode+selfLength];

   return [[[NSString alloc] initWithCharactersNoCopy:unicode length:totalLength freeWhenDone:YES] autorelease];
}

static inline NSRange separateComponents(NSString *self,NSMutableArray *result,unichar *buffer,unichar *patbuffer,NSInteger *next,NSUInteger patlength,NSUInteger length) {
    NSRange search=NSMakeRange(0,length),where;
    
    computeNext(next,patbuffer,patlength);
    
    do {
        where=rangeOfPatternNext(buffer,patbuffer,next,patlength,search);
        
        if(where.length>0){
            NSString *piece=[self substringWithRange:NSMakeRange(search.location,where.location-search.location)];
            
            [result addObject:piece];
            search.location=where.location+where.length;
            search.length=length-search.location;
        }
    }while(where.length>0);
    return search;
}

-(NSArray *)componentsSeparatedByString:(NSString *)pattern {
    NSMutableArray *result=[NSMutableArray array];
    NSUInteger        length=[self length];
    unichar        *buffer;
    unichar        *patbuffer;
    NSUInteger        patlength=[pattern length];
    // Minkar: the pattern's table, small on the stack, on the heap when the
    // pattern is long; it was a stack array as long as the pattern.
    NSInteger         stackNext[32],*next;
    NSRange         search=NSMakeRange(0,length);
    
    if (length == 0) {
        [result addObject:self];
        return result;
    }
    
    buffer=NSZoneMalloc(NULL,sizeof(unichar)*length);
    patbuffer=NSZoneMalloc(NULL,sizeof(unichar)*patlength+1);
    
    [self getCharacters:buffer];
    [pattern getCharacters:patbuffer];
    
    next=NSScratchAllocate(stackNext,sizeof(stackNext),patlength+1,sizeof(NSInteger));
    if(next==stackNext)
     search=separateComponents(self,result,buffer,patbuffer,next,patlength,length);
    else if(next==NULL){
     NSZoneFree(NULL,buffer);
     NSZoneFree(NULL,patbuffer);
     NSScratchRaiseNoMemory(patlength+1);
    }
    else {
     @try {
      search=separateComponents(self,result,buffer,patbuffer,next,patlength,length);
     }
     @finally {
      free(next);
     }
    }
    
    NSZoneFree(NULL,buffer);
    NSZoneFree(NULL,patbuffer);
    
    [result addObject:[self substringWithRange:search]];
    
    return result;
}

- (NSArray *) componentsSeparatedByCharactersInSet:(NSCharacterSet *)set
{
       NSAutoreleasePool * pool = [NSAutoreleasePool new];
       NSMutableArray * result = [NSMutableArray array];
       NSScanner * scanner = [NSScanner scannerWithString:self];
       NSString * chunk = nil;
       NSString * sepScan;
       BOOL found, sepFound;
       [scanner setCharactersToBeSkipped: nil];
       sepFound = [scanner scanCharactersFromSet: set intoString:&sepScan]; // skip any preceding separators
       if(sepFound)
               { // if initial separator(s), start with empty component(s)
               NSInteger sepCount = [sepScan length];
               while(sepCount--)
                       {
                       [result addObject:@""];
                       }
               }

       while((found = [scanner scanUpToCharactersFromSet: set intoString:&chunk]))
               {
               [result addObject:chunk];
               sepFound = [scanner scanCharactersFromSet: set intoString:&sepScan];
               if(sepFound)
                       {
                       NSInteger sepCount = [sepScan length]-1;
                       while(sepCount--)
                               {
                               [result addObject:@""];
                               }
                       }
               }
       if(sepFound)
               { // if final separator, end with empty component
               [result addObject: @""];
               }
       result = [result copy];
       [pool release];
       result = [result autorelease];
       return result;
}

-(NSString *)commonPrefixWithString:(NSString *)other options:(NSStringCompareOptions)options {
   // Whole composed characters at a time, compared with the options.
   NSUInteger mine=0,theirs=0,length=[self length],otherLength=[other length];

   while(mine<length && theirs<otherLength){
    NSRange a=[self rangeOfComposedCharacterSequenceAtIndex:mine];
    NSRange b=[other rangeOfComposedCharacterSequenceAtIndex:theirs];

    if([[self substringWithRange:a] compare:[other substringWithRange:b] options:options&~NSAnchoredSearch]!=NSOrderedSame)
     break;
    mine=NSMaxRange(a);
    theirs=NSMaxRange(b);
   }
   return [self substringToIndex:mine];
}

-(NSString *)stringByPaddingToLength:(NSUInteger)length withString:(NSString *)padding startingAtIndex:(NSUInteger)index {
   NSUInteger       mine=[self length],padLength=[padding length];
   NSMutableString *result;

   if(length<=mine)
    return [self substringToIndex:length];
   if(index>=padLength)
    [NSException raise:NSRangeException format:@"-[%@ %s] index %lu out of bounds; padding length %lu",
       [self class],sel_getName(_cmd),(unsigned long)index,(unsigned long)padLength];

   result=[NSMutableString stringWithCapacity:length];
   [result appendString:self];
   while(mine<length){
    NSUInteger take=(padLength-index<length-mine)?padLength-index:length-mine;

    [result appendString:[padding substringWithRange:NSMakeRange(index,take)]];
    mine+=take;
    index=0;
   }
   return [[result copy] autorelease];
}

-(NSString *)stringByReplacingCharactersInRange:(NSRange)range withString:(NSString *)substitute {
   NSString *first=[self substringToIndex:range.location];
   NSString *last=[self substringFromIndex:NSMaxRange(range)];

   return [[first stringByAppendingString:substitute] stringByAppendingString:last];
}

-(NSString *)stringByReplacingOccurrencesOfString:(NSString *)original withString:(NSString *)substitute {
	NSMutableString* s=[self mutableCopy];
	[s replaceOccurrencesOfString:original withString:substitute options:0 range:NSMakeRange(0, [s length])];

   NSMutableString *ret=[[s copy] autorelease];
   [s release];
	return ret;
}

-(NSString *)stringByReplacingOccurrencesOfString:(NSString *)original withString:(NSString *)substitute options:(NSStringCompareOptions)options range:(NSRange)range {
	NSMutableString* s=[self mutableCopy];
	[s replaceOccurrencesOfString:original withString:substitute options:options range:range];

   NSMutableString *ret=[[s copy] autorelease];
   [s release];
	return ret;
}

-(NSString *)stringByFoldingWithOptions:(NSStringCompareOptions)options locale:(NSLocale *)locale {
   CFStringRef        me=NSStringCopyCF(self);
   CFMutableStringRef folded=CFStringCreateMutableCopy(NULL,0,me);
   CFLocaleRef        cfLocale=NSStringCopyCFLocale(locale);

   CFStringFold(folded,options&(NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch|NSWidthInsensitiveSearch),cfLocale);
   CFRelease(me);
   if(cfLocale!=NULL)
    CFRelease(cfLocale);
   return NSStringFromCF(folded);
}

-(NSRange)rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)index {
   CFStringRef me;
   CFRange     r;

   if(index>=[self length])
    [NSException raise:NSRangeException format:@"-[%@ %s] index %lu beyond length %lu",
       [self class],sel_getName(_cmd),(unsigned long)index,(unsigned long)[self length]];
   me=NSStringCopyCF(self);
   r=CFStringGetRangeOfComposedCharactersAtIndex(me,index);
   CFRelease(me);
   return NSMakeRange(r.location,r.length);
}

-(NSRange)rangeOfComposedCharacterSequencesForRange:(NSRange)range {
   NSRange first,last;

   if(range.length==0){
    if(range.location>=[self length])
     return range;
    first=[self rangeOfComposedCharacterSequenceAtIndex:range.location];
    return NSMakeRange(first.location,0);
   }
   first=[self rangeOfComposedCharacterSequenceAtIndex:range.location];
   last=[self rangeOfComposedCharacterSequenceAtIndex:NSMaxRange(range)-1];
   return NSMakeRange(first.location,NSMaxRange(last)-first.location);
}

-(NSString *)precomposedStringWithCanonicalMapping {
   CFStringRef        me=NSStringCopyCF(self);
   CFMutableStringRef normal=CFStringCreateMutableCopy(NULL,0,me);

   CFStringNormalize(normal,kCFStringNormalizationFormC);
   CFRelease(me);
   return NSStringFromCF(normal);
}

-(NSString *)decomposedStringWithCanonicalMapping {
   CFStringRef        me=NSStringCopyCF(self);
   CFMutableStringRef normal=CFStringCreateMutableCopy(NULL,0,me);

   CFStringNormalize(normal,kCFStringNormalizationFormD);
   CFRelease(me);
   return NSStringFromCF(normal);
}

-(NSString *)precomposedStringWithCompatibilityMapping {
   CFStringRef        me=NSStringCopyCF(self);
   CFMutableStringRef normal=CFStringCreateMutableCopy(NULL,0,me);

   CFStringNormalize(normal,kCFStringNormalizationFormKC);
   CFRelease(me);
   return NSStringFromCF(normal);
}

-(NSString *)decomposedStringWithCompatibilityMapping {
   CFStringRef        me=NSStringCopyCF(self);
   CFMutableStringRef normal=CFStringCreateMutableCopy(NULL,0,me);

   CFStringNormalize(normal,kCFStringNormalizationFormKD);
   CFRelease(me);
   return NSStringFromCF(normal);
}

-(NSString *)description {
   return self;
}

-propertyList {
   return [NSPropertyListReader propertyListFromString:self];
}

-(NSDictionary *)propertyListFromStringsFileFormat {
   return NSDictionaryFromStringsFormatString(self);
}

-(BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically {
   NSData *data=[self dataUsingEncoding:[NSString defaultCStringEncoding]];
   return [data writeToFile:path atomically:atomically];
}

-(BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically encoding:(NSStringEncoding)encoding error:(NSError **)error {
   NSData *data=[self dataUsingEncoding:encoding];
   NSUInteger options=0;
   if (atomically) options=NSAtomicWrite;
   return [data writeToFile:path options:options error:error];
}

-(BOOL)writeToURL:(NSURL *)url atomically:(BOOL)atomically encoding:(NSStringEncoding)encoding error:(NSError **)error {
   NSData *data=[self dataUsingEncoding:encoding];
   NSUInteger options=0;
   if (atomically) options=NSAtomicWrite;
   return [data writeToURL:url options:options error:error];
}

-(NSStringEncoding)fastestEncoding {
   CFStringRef      me=NSStringCopyCF(self);
   CFStringEncoding e=CFStringGetFastestEncoding(me);

   CFRelease(me);
   return CFStringConvertEncodingToNSStringEncoding(e);
}

-(NSStringEncoding)smallestEncoding {
   CFStringRef      me=NSStringCopyCF(self);
   CFStringEncoding e=CFStringGetSmallestEncoding(me);

   CFRelease(me);
   return CFStringConvertEncodingToNSStringEncoding(e);
}

-(BOOL)canBeConvertedToEncoding:(NSStringEncoding)encoding {
   return ([self dataUsingEncoding:encoding]!=nil)?YES:NO;
}

-(NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)encoding {
    return [[self dataUsingEncoding:encoding] length];
}

-(NSUInteger)maximumLengthOfBytesUsingEncoding:(NSStringEncoding)encoding {
   CFStringEncoding e=CFStringConvertNSStringEncodingToEncoding(encoding);
   CFIndex          max;

   if(e==kCFStringEncodingInvalidId)
    return 0;
   max=CFStringGetMaximumSizeForEncoding((CFIndex)[self length],e);
   return max==kCFNotFound?0:(NSUInteger)max;
}

// FIX, not complete
-(NSData *)dataUsingEncoding:(NSStringEncoding)encoding allowLossyConversion:(BOOL)lossy {
   NSZone  *zone=[self zone];
   NSUInteger length=[self length];
   unichar  *buffer = NSZoneMalloc(NULL, (1+length)*sizeof(unichar));
   unichar  *unicode=buffer+1;
   NSUInteger byteLength=0;
   char    *bytes=NULL;

   [self getCharacters:unicode];
    if(NSStringIsUTF16Or32(encoding))
    {
        NSData *result = nil;
        uint8_t *encoded = NSStringEncodeUTF16Or32(unicode, length, encoding, lossy, &byteLength);
        if (encoded != NULL) {
            result = [NSData dataWithBytes:encoded length:byteLength];
            free(encoded);
        }
        NSZoneFree(NULL, buffer);
        return result;
    }
    if(encoding == NSUnicodeStringEncoding)
    {
        buffer[0]=0xFEFF;
        NSData* result = [NSData dataWithBytes:buffer length:(1+length)*sizeof(unichar)];
        NSZoneFree(NULL, buffer);
        return result;
    }
    else {
        bytes=NSString_unicodeToAnyCString(encoding,unicode,length,lossy,&byteLength,zone,NO);
    }
    if(bytes==NULL) {
       NSZoneFree(NULL, buffer);
      return nil;
    }

    NSData* result =  [NSData dataWithBytesNoCopy:bytes length:byteLength];
    NSZoneFree(NULL, buffer);
    return result;
}

-(NSData *)dataUsingEncoding:(NSStringEncoding)encoding {
   return [self dataUsingEncoding:encoding allowLossyConversion:NO];
}


- (BOOL)getBytes:(void *)buffer maxLength:(NSUInteger)maxLength usedLength:(NSUInteger *)usedLength encoding:(NSStringEncoding)encoding options:(NSStringEncodingConversionOptions)options range:(NSRange)range remainingRange:(NSRange *)remainingRange
{
    unichar *unibuffer = NSZoneMalloc(NULL, (1 + range.length) * sizeof(unichar));
    char *bytes = NULL;
    NSUInteger byteLength = 0;

    [self getCharacters:unibuffer range:range];

    bytes = NSString_unicodeToAnyCString(encoding, unibuffer, range.length, options & NSStringEncodingConversionAllowLossy ? YES : NO, &byteLength, [self zone], NO);
    if (bytes == NULL) {
        NSZoneFree(NULL, unibuffer);
        return NO;
    }

    if (usedLength != NULL) {
        *usedLength = maxLength < byteLength ? maxLength : byteLength;
    }
    if (remainingRange != NULL) {
        remainingRange->length = 0;
        if (maxLength < byteLength) {
            remainingRange->length = byteLength - maxLength;
        }
        remainingRange->location = range.location + range.length - remainingRange->length;
    }

    memcpy(buffer, bytes, maxLength < byteLength ? maxLength : byteLength);
    NSZoneFree(NULL, unibuffer);
    NSZoneFree(NULL, bytes);

    return YES;
}


- (const char *)UTF8String
{
    NSZone *zone = [self zone];
    NSUInteger length = [self length];
    unichar *buffer = NSZoneMalloc(NULL, (1 + length) * sizeof(unichar));
    NSUInteger byteLength = 0;
    char *bytes = NULL;

    [self getCharacters:buffer];
    bytes = NSString_unicodeToAnyCString(NSUTF8StringEncoding, buffer, length, NO, &byteLength, zone, YES);
    if (bytes == NULL) {
        NSZoneFree(NULL, buffer);
        return NULL;
    }

    // FIXME obviously the char* shall be handled by the autorelease pool or garbage collector
    //       that's bad design
    NSData* result = [NSData dataWithBytesNoCopy:bytes length:byteLength];
    NSZoneFree(NULL, buffer);
    return [result bytes];
}

-(NSString *)stringByReplacingPercentEscapesUsingEncoding:(NSStringEncoding)encoding {
	// Note : this is supposed to return nil if the escaped char don't make a valid string
	// for the encoding - this is not checked
	enum {
		STATE_NORMAL,
		STATE_PERCENT,
		STATE_HEX1,
	} state=STATE_NORMAL;
	
    // TODO : this is only really working for 8-bits encoding, but we usually want UTF-8 here
	NSString *string = nil;
	NSData  *data = [self dataUsingEncoding: encoding];
	if (data) {
		NSUInteger length = [data length], resultLength = 0;
		const unsigned char* buffer = [data bytes];
		unsigned char firstCharacter=0,firstNibble=0;
		unsigned char *result = NSZoneMalloc(NULL,sizeof(unsigned char)*length); // We can't grow
        if (result == NULL) {
            NSLog(@"%@: failed to allocate buffer of size %d", NSStringFromSelector(_cmd), length);
        } else {
            
            for(NSUInteger i=0;i<length;i++){
                unsigned char check=buffer[i];
                switch(state){
                    case STATE_NORMAL:
                        if(check=='%')
                            state=STATE_PERCENT;
                        else
                            result[resultLength++]=check;
                        break;
                        
                    case STATE_PERCENT:
                        state=STATE_HEX1;
                        if(check>='0' && check<='9'){
                            firstCharacter=check;
                            firstNibble=(firstCharacter-'0');
                        }
                        else if(check>='a' && check<='f'){
                            firstCharacter=check;
                            firstNibble=(firstCharacter-'a')+10;
                        }
                        else if(check>='A' && check<='F'){
                            firstCharacter=check;
                            firstNibble=(firstCharacter-'A')+10;
                        }
                        else {
                            result[resultLength++]='%';
                            result[resultLength++]=check;
                            state=STATE_NORMAL;
                        }
                        break;
                        
                    case STATE_HEX1:
                        if(check>='0' && check<='9')
                            result[resultLength++]=firstNibble*16+check-'0';
                        else if(check>='a' && check<='f')
                            result[resultLength++]=firstNibble*16+(check-'a')+10;
                        else if(check>='A' && check<='F')
                            result[resultLength++]=firstNibble*16+(check-'A')+10;
                        else {
                            result[resultLength++]='%';
                            result[resultLength++]=firstCharacter;
                            result[resultLength++]=check;
                        }
                        state=STATE_NORMAL;
                        break;
                }
            }
            string = [[[NSString alloc] initWithBytes:result length:resultLength encoding:encoding] autorelease];
            NSZoneFree(NULL,result);
        }
	}
	return string;
}

-(NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)encoding {
    const char *hex="0123456789ABCDEF";
    
    // TODO : this is only really working for 8-bits encoding, but we usually want UTF-8 here
    NSString *string = nil;
    NSData  *data = [self dataUsingEncoding: encoding];
    if (data) {
        NSUInteger length = [data length], resultLength = 0;
        const unsigned char* buffer = [data bytes];
        // Minkar: the escaped bytes, in a small fixed buffer, or the heap
        // when there are more; they were a stack array three times as long
        // as the text.
        unsigned char stackResult[NSScratchSmallCharacters * 3];
        unsigned char *result = NSScratchAllocate(stackResult, sizeof(stackResult), length, 3);
        
        if (result == NULL)
            NSScratchRaiseNoMemory(length);
        for(NSUInteger i=0;i<length;i++){
            char code=buffer[i];
            
            if((code<=0x20) || (code==0x22) || (code==0x23) || (code==0x25) || (code==0x3C) ||
               (code==0x3E) || (code==0x5B) || (code==0x5C) || (code==0x5D) || (code==0x5E) ||
               (code==0x60) || (code==0x7B) || (code==0x7C) || (code==0x7D) || (code&0x80)) {
                result[resultLength++]='%';
                result[resultLength++]=hex[(code>>4)&0xF];
                result[resultLength++]=hex[code&0xF];
            }
            else {
                result[resultLength++]=code;
            }
        }
        if (result == stackResult)
            string = [[[NSString alloc] initWithBytes:result length:resultLength encoding:NSASCIIStringEncoding] autorelease];
        else {
            @try {
                string = [[[NSString alloc] initWithBytes:result length:resultLength encoding:NSASCIIStringEncoding] autorelease];
            }
            @finally {
                free(result);
            }
        }
    }
    return string;
}

-(NSString *)stringByTrimmingCharactersInSet:(NSCharacterSet *)set {
   NSUInteger length=[self length];
   NSUInteger location=0;
   unichar  *buffer = NSZoneMalloc(NULL,length*sizeof(unichar));

   [self getCharacters:buffer];
   for(;location<length;location++)
    if(![set characterIsMember:buffer[location]])
     break;

   while(length>location) {
    if(![set characterIsMember:buffer[length-1]])
     break;

    length--;
   }
   NSZoneFree(NULL, buffer);

   return [self substringWithRange:NSMakeRange(location,length-location)];
}


- (const char *)cStringUsingEncoding:(NSStringEncoding)encoding
{
    NSUInteger length = [self length];
    unichar *buffer = NSZoneMalloc(NULL, length * sizeof(unichar));
    NSUInteger resultLength;

    [self getCharacters:buffer];
    char *cstr = NSString_unicodeToAnyCString(encoding, buffer, length, NO, &resultLength, NULL, YES);

    NSZoneFree(NULL, buffer);
    
    if (cstr) {
        // FIXME obviously the char* should be handled by the autorelease pool or garbage collector
        //       that's bad design
        //NSData *data=
        NSData *data= [NSData dataWithBytesNoCopy:cstr length:resultLength freeWhenDone:YES];
        return cstr;
    }
    else {
        return NULL;
    }
}

-(BOOL)getCString:(char *)cString maxLength:(NSUInteger)maxLength encoding:(NSStringEncoding)encoding {
    NSRange range={0,[self length]};    
    unichar  *unicode = NSZoneMalloc(NULL,range.length*sizeof(unichar));
    NSUInteger location;
    [self getCharacters:unicode range:range];
    if (NSGetAnyCStringWithMaxLength(encoding, unicode,range.length,&range.location,cString,maxLength, NO) == NSNotFound) {
        NSZoneFree(NULL, unicode);
        return NO;
    }
    NSZoneFree(NULL, unicode);
    return YES;
}


+(NSStringEncoding)defaultCStringEncoding {
   return defaultEncoding();
}

-(void)getCString:(char *)cString maxLength:(NSUInteger)maxLength range:(NSRange)range remainingRange:(NSRange *)leftoverRange {
   unichar  *unicode = NSZoneMalloc(NULL,range.length*sizeof(unichar));
   NSUInteger location;

   [self getCharacters:unicode range:range];

   if (NSGetCStringWithMaxLength(unicode,range.length,&location,cString,maxLength+1, NO) == NSNotFound) {
       NSZoneFree(NULL, unicode);
       
       [NSException raise:NSCharacterConversionException format:@"Can't get cString from Unicode string"];
   }
    
   NSZoneFree(NULL, unicode);

   if(leftoverRange!=NULL){
    leftoverRange->location=range.location+location;
    leftoverRange->length=range.length-location;
   }
}

-(void)getCString:(char *)cString maxLength:(NSUInteger)maxLength {
   NSRange range={0,[self length]};
   [self getCString:cString maxLength:maxLength+1 range:range remainingRange:NULL];
}

-(void)getCString:(char *)cString {
   NSInteger  length=[self length];
   NSUInteger location;
   unichar  *unicode = NSZoneMalloc(NULL,length*sizeof(unichar));

   [self getCharacters:unicode];

   if (NSGetCStringWithMaxLength(unicode,length,&location,cString,NSMaximumStringLength+1, NO) == NSNotFound) {
       NSZoneFree(NULL, unicode);
       
       [NSException raise:NSCharacterConversionException format:@"Can't get cString from Unicode string"];
   }
   NSZoneFree(NULL, unicode);
}

-(NSUInteger)cStringLength {
    NSUInteger length=[self length];
    unichar  *unicode = NSZoneMalloc(NULL,length*sizeof(unichar));
    if (unicode == NULL) {
        NSLog(@"%@: failed to allocate buffer of size %d", NSStringFromSelector(_cmd), length);
        return 0;
     }

    NSUInteger cStringLength;
    char    *cString;
    
    [self getCharacters:unicode];
    
    cString=NSString_cStringFromCharacters(unicode,length,YES,&cStringLength,NULL,NO);
    
    NSZoneFree(NULL, unicode);
    
    if (cString) {
        NSZoneFree(NULL,cString);
    }
    else {
        [NSException raise:NSCharacterConversionException format:@"Can't get cString from Unicode string"];
    }
    
    return cStringLength;
}

-(const char *)cString {
    return [self cStringUsingEncoding:defaultEncoding()];
}


- (const char *)lossyCString
{
    NSUInteger length = [self length];
    unichar *buffer = NSZoneMalloc(NULL, length * sizeof(unichar));
    NSUInteger resultLength;

    [self getCharacters:buffer];
    char *cstr=NSString_unicodeToAnyCString(defaultEncoding(), buffer,length,YES,&resultLength,NULL,YES);
    NSZoneFree(NULL, buffer);

    if (cstr) {
        NSData *data=[NSData dataWithBytesNoCopy:cstr length:resultLength freeWhenDone:YES];
        return cstr;
    }
    else {
        [NSException raise:NSCharacterConversionException format:@"Can't get cString from Unicode string"];
        return NULL;
    }
}


@end

#import <Foundation/NSCFTypeID.h>

@implementation NSString (CFTypeID)

- (unsigned) _cfTypeID
{
   return kNSCFTypeString;
}

@end

/* A nib's localizable string (newer nib compilers archive text with its
   localization key, NSKey, and a comment, NSDev): decoded, the string
   itself. */
@interface NSLocalizableString : NSString
@end

@implementation NSLocalizableString

-initWithCoder:(NSCoder *)coder {
   NSString *string=nil;

   if([coder allowsKeyedCoding])
    string=[coder decodeObjectForKey:@"NS.string"];
   [self release];
   return [[NSString alloc] initWithString:(string!=nil)?string:@""];
}

@end

/* The encoding of data whose encoding is not known (API 10.10): a byte
   order mark's, else UTF-8 when the bytes are valid UTF-8 (ASCII when they
   are all 7-bit), else the suggested encodings in order, else Windows
   Latin 1 (as the reference picks for Latin text), else Latin 1. Lossy
   conversion, allowed by default, replaces what does not convert. */
NSString *const NSStringEncodingDetectionSuggestedEncodingsKey=@"NSStringEncodingDetectionSuggestedEncodingsKey";
NSString *const NSStringEncodingDetectionDisallowedEncodingsKey=@"NSStringEncodingDetectionDisallowedEncodingsKey";
NSString *const NSStringEncodingDetectionUseOnlySuggestedEncodingsKey=@"NSStringEncodingDetectionUseOnlySuggestedEncodingsKey";
NSString *const NSStringEncodingDetectionAllowLossyKey=@"NSStringEncodingDetectionAllowLossyKey";
NSString *const NSStringEncodingDetectionFromWindowsKey=@"NSStringEncodingDetectionFromWindowsKey";
NSString *const NSStringEncodingDetectionLossySubstitutionKey=@"NSStringEncodingDetectionLossySubstitutionKey";
NSString *const NSStringEncodingDetectionLikelyLanguageKey=@"NSStringEncodingDetectionLikelyLanguageKey";

@implementation NSString (NSStringEncodingDetection)

static BOOL validUTF8(const uint8_t *b,NSUInteger n,BOOL *ascii) {
   NSUInteger i=0;

   *ascii=YES;
   while(i<n){
    uint8_t c=b[i];
    NSUInteger more;

    if(c<0x80){ i++; continue; }
    *ascii=NO;
    if(c>=0xC2 && c<=0xDF) more=1;
    else if(c>=0xE0 && c<=0xEF) more=2;
    else if(c>=0xF0 && c<=0xF4) more=3;
    else return NO;
    if(i+more>=n)
     return NO;
    for(NSUInteger k=1;k<=more;k++)
     if((b[i+k]&0xC0)!=0x80)
      return NO;
    i+=more+1;
   }
   return YES;
}

+(NSStringEncoding)stringEncodingForData:(NSData *)data encodingOptions:(NSDictionary *)options convertedString:(NSString **)string usedLossyConversion:(BOOL *)usedLossy {
   const uint8_t *b=[data bytes];
   NSUInteger     n=[data length];
   NSArray       *suggested=[options objectForKey:NSStringEncodingDetectionSuggestedEncodingsKey];
   NSArray       *disallowed=[options objectForKey:NSStringEncodingDetectionDisallowedEncodingsKey];
   BOOL           onlySuggested=[[options objectForKey:NSStringEncodingDetectionUseOnlySuggestedEncodingsKey] boolValue];
   NSNumber      *lossyValue=[options objectForKey:NSStringEncodingDetectionAllowLossyKey];
   BOOL           allowLossy=(lossyValue==nil)?YES:[lossyValue boolValue];
   NSMutableArray *candidates=[NSMutableArray array];
   BOOL           ascii=NO;

   if(usedLossy!=NULL)
    *usedLossy=NO;
   if(n>=4 && b[0]==0xFF && b[1]==0xFE && b[2]==0 && b[3]==0)
    [candidates addObject:[NSNumber numberWithUnsignedInteger:NSUTF32StringEncoding]];
   else if(n>=4 && b[0]==0 && b[1]==0 && b[2]==0xFE && b[3]==0xFF)
    [candidates addObject:[NSNumber numberWithUnsignedInteger:NSUTF32StringEncoding]];
   else if(n>=2 && ((b[0]==0xFF && b[1]==0xFE) || (b[0]==0xFE && b[1]==0xFF)))
    [candidates addObject:[NSNumber numberWithUnsignedInteger:NSUnicodeStringEncoding]];
   else if(n>=3 && b[0]==0xEF && b[1]==0xBB && b[2]==0xBF)
    [candidates addObject:[NSNumber numberWithUnsignedInteger:NSUTF8StringEncoding]];
   if(!onlySuggested && [candidates count]==0 && validUTF8(b,n,&ascii))
    [candidates addObject:[NSNumber numberWithUnsignedInteger:ascii?NSASCIIStringEncoding:NSUTF8StringEncoding]];
   if([suggested isKindOfClass:[NSArray class]])
    [candidates addObjectsFromArray:suggested];
   if(!onlySuggested){
    [candidates addObject:[NSNumber numberWithUnsignedInteger:NSWindowsCP1252StringEncoding]];
    [candidates addObject:[NSNumber numberWithUnsignedInteger:NSISOLatin1StringEncoding]];
   }

   for(NSNumber *candidate in candidates){
    NSStringEncoding encoding=[candidate unsignedIntegerValue];
    NSString        *converted;

    if([disallowed containsObject:candidate])
     continue;
    converted=[[[NSString alloc] initWithData:data encoding:encoding] autorelease];
    if(converted!=nil){
     if(string!=NULL)
      *string=converted;
     return encoding;
    }
   }

   /* Nothing converts it whole: lossy, in the first allowed candidate. */
   if(allowLossy){
    NSString *substitution=[options objectForKey:NSStringEncodingDetectionLossySubstitutionKey];

    for(NSNumber *candidate in candidates){
     NSStringEncoding encoding=[candidate unsignedIntegerValue];
     NSMutableString *result=[NSMutableString string];

     if([disallowed containsObject:candidate] || encoding!=NSUTF8StringEncoding)
      continue;
     for(NSUInteger i=0;i<n;){
      NSUInteger len=1;
      NSString  *piece=nil;

      for(len=4;len>=1;len--)
       if(i+len<=n && (piece=[[[NSString alloc] initWithBytes:b+i length:len encoding:NSUTF8StringEncoding] autorelease])!=nil)
        break;
      if(piece!=nil){
       [result appendString:piece];
       i+=len;
      }
      else {
       [result appendString:(substitution!=nil)?substitution:@"�"];
       i++;
      }
     }
     if(string!=NULL)
      *string=result;
     if(usedLossy!=NULL)
      *usedLossy=YES;
     return encoding;
    }
   }
   return 0;
}

@end
