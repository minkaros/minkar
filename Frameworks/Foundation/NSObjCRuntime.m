/* Copyright (c) 2006-2008 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSObjCRuntime.h>
#import <objc/runtime.h>

/* The library's current version (its -current_version, Makefile). */
double NSFoundationVersionNumber = 1677.104;
#import <Foundation/NSDate.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSStringFormatter.h>
#import <Foundation/NSStringUTF8.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSPlatform.h>
#import <Foundation/NSAutoreleasePool-private.h>

#import "NSString/NSString_cString.h"
#import "NSScratchMemory.h"

typedef void (*NSLogCStringFunc)(const char *string, unsigned length, BOOL withSyslogBanner);

// These are private-yet-sort-of-documented in Cocoa.
FOUNDATION_EXPORT NSLogCStringFunc _NSLogCStringFunction(void);
FOUNDATION_EXPORT void _NSSetLogCStringFunction(NSLogCStringFunc proc);

static void NSLogDefaultCStringFunction(const char *string, unsigned length, BOOL withSyslogBanner);

static NSLogCStringFunc sNSLogCString = NSLogDefaultCStringFunction;


static void NSLogFormat(NSString *format,...) {
   NSString *string;
   va_list   arguments;

   va_start(arguments,format);
   string=NSStringNewWithFormat(format,nil,arguments,NULL);
   va_end(arguments);

   NSPlatformLogString(string);

   [string release];
}

static void NSLogDefaultCStringFunction(const char *string, unsigned length, BOOL withSyslogBanner) {
   NSString *message = [[NSString alloc] initWithBytes:string length:length encoding:[NSString defaultCStringEncoding]];
   if (withSyslogBanner)
   {
      NSString *date=[[NSDate date]
                      descriptionWithCalendarFormat:@"%Y-%m-%d %H:%M:%S.%F"
                      timeZone:[NSTimeZone systemTimeZone] locale:nil];
      NSString *process=[[NSProcessInfo processInfo] processName];

      NSLogFormat(@"%@ %@[%d:%lx] %@",date,process,NSPlatformProcessID(),NSPlatformThreadID(),message);
   }
   else
   {
      NSPlatformLogString(message);
   }
   [message release];
}

void NSLogv(NSString *format,va_list arguments) {
   NSString *string=NSStringNewWithFormat(format,nil,arguments,NULL);

   /* Minkar: the message's characters go through a fixed buffer, or the
      heap when they are more; they were a stack array as long as the
      message, which runs past a thread's stack when logging a text of
      hundreds of thousands of characters (a file's or a reply's
      contents). */
   NSUInteger length=[string length],byteLength;
   unichar  stackUnicode[NSScratchSmallCharacters*2];
   unichar *unicode=NSScratchAllocate(stackUnicode,sizeof(stackUnicode),length,sizeof(unichar));
   char    *bytes;

   if(unicode==NULL){
    [string release];
    NSScratchRaiseNoMemory(length);
   }
   if(unicode==stackUnicode){
    [string getCharacters:unicode];
    bytes=NSString_cStringFromCharacters(unicode,length,YES,&byteLength,NULL,NO);
   }
   else {
    @try {
     [string getCharacters:unicode];
     bytes=NSString_cStringFromCharacters(unicode,length,YES,&byteLength,NULL,NO);
    }
    @finally {
     free(unicode);
    }
   }
   [string release];
   if (bytes == NULL) return;

   sNSLogCString(bytes,byteLength,YES);
   NSZoneFree(NULL,bytes);
}

void NSLog(NSString *format,...) {
   va_list arguments;

   va_start(arguments,format);
   NSLogv(format,arguments);
   va_end(arguments);
}

NSLogCStringFunc _NSLogCStringFunction(void)
{
   return sNSLogCString;
}

void _NSSetLogCStringFunction(NSLogCStringFunc proc)
{
   sNSLogCString=proc?proc:NSLogDefaultCStringFunction;
}


const char *NSGetSizeAndAlignment(const char *type, NSUInteger *size, NSUInteger *alignment)
{
    NSUInteger ignore = 0;
    if (!size) {
        size = &ignore;
    }
    if (!alignment) {
        alignment = &ignore;
    }

    *size = 0;
    *alignment = 0;

    *size = objc_ext_sizeof_type(type);
    *alignment = objc_ext_alignof_type(type);
    return objc_ext_skip_type_specifier(type, NO);
}


/* Minkar: the name's C string goes through a fixed buffer, or the heap
   when it is longer; it was a stack array as long as the name, which runs
   past a thread's stack for a name of hundreds of thousands of characters
   (one read from an archive). A name that is not ASCII leaves it empty:
   it was left as it was, unset. */
static SEL selectorFromCString(NSString *selectorName,char *cString,NSUInteger length) {
   cString[0]='\0';
   [selectorName getCString:cString maxLength:length+1 encoding:NSASCIIStringEncoding];

   return sel_getUid(cString);
}

SEL NSSelectorFromString(NSString *selectorName) {
   NSUInteger length=[selectorName length];
   char       stackCString[256];
   char      *cString=NULL;
   size_t     count;
   SEL        result;

   if(NSScratchAdd(length,1,&count))
    cString=NSScratchAllocate(stackCString,sizeof(stackCString),count,1);
   if(cString==stackCString)
    return selectorFromCString(selectorName,cString,length);
   if(cString==NULL)
    NSScratchRaiseNoMemory(length);
   @try {
    result=selectorFromCString(selectorName,cString,length);
   }
   @finally {
    free(cString);
   }
   return result;
}

NSString *NSStringFromSelector(SEL selector) {
   if(selector==NULL)
    return @"";

    const char *name = sel_getName(selector);
    return NSAutorelease(NSString_anyCStringNewWithBytes(NSASCIIStringEncoding, NULL,name, strlen(name)));
}

/* Minkar: as NSSelectorFromString, for a class's name (an archive gives
   one for each class it holds). */
static Class classFromCString(NSString *className,char *cString,NSUInteger length) {
    cString[0]='\0';
    [className getCString:cString maxLength:length+1 encoding:NSASCIIStringEncoding];

    return objc_lookUpClass(cString);
}

Class NSClassFromString(NSString *className) {
   if (className != nil) {
    NSUInteger length=[className length];
    char       stackCString[256];
    char      *cString=NULL;
    size_t     count;
    Class      result;

    if(NSScratchAdd(length,1,&count))
     cString=NSScratchAllocate(stackCString,sizeof(stackCString),count,1);
    if(cString==stackCString)
     return classFromCString(className,cString,length);
    if(cString==NULL)
     NSScratchRaiseNoMemory(length);
    @try {
     result=classFromCString(className,cString,length);
    }
    @finally {
     free(cString);
    }
    return result;
   }
   else
    return nil;
}

NSString *NSStringFromClass(Class class) {
   if(class==Nil)
    return nil;

    const char *name = class_getName(class);
    return NSAutorelease(NSString_anyCStringNewWithBytes(NSASCIIStringEncoding, NULL,name, strlen(name)));
}

/* Minkar: a protocol's name and back (VLC's interface names its delegate
   protocols). */
NSString *NSStringFromProtocol(Protocol *protocol) {
   if(protocol==nil)
    return nil;

    const char *name = protocol_getName(protocol);
    return name != NULL ? [NSString stringWithUTF8String:name] : nil;
}

Protocol *NSProtocolFromString(NSString *name) {
   if(name==nil)
    return nil;

   return objc_getProtocol([name UTF8String]);
}

