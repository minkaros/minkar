/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <unicode/ucal.h>
#import <Foundation/NSTimeZone.h>
#import <CoreFoundation/CFTimeZone.h>
#import <Foundation/NSTimeZone_absolute.h>
#import <Foundation/NSString.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSPlatform.h>
#include <stdio.h>
#include <notify.h>
#include <dispatch/dispatch.h>
#import <Foundation/NSNotificationCenter.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSDate.h>
#import <CoreFoundation/CFLocale.h>
#include <stdlib.h>

NSString * const NSSystemTimeZoneDidChangeNotification=@"NSSystemTimeZoneDidChangeNotification";

static NSTimeZone *_systemTimeZone=nil;
static NSTimeZone *_defaultTimeZone=nil;
/* Minkar: the default zone is the system's until an app sets one. */
static BOOL _defaultTimeZoneSet=NO;

@implementation NSTimeZone

+allocWithZone:(NSZone *)zone {
    if(self==[NSTimeZone class])
        return NSAllocateObject([[NSPlatform currentPlatform] timeZoneClass],0,zone);
    else
        return NSAllocateObject(self,0,zone);
}

/* The default zone as it is now (on the reference, a zone that follows it). */
+(NSTimeZone *)localTimeZone {
    return [self defaultTimeZone];
}

/* Minkar: as on the reference platform, when the system's time zone
   changes (the notify(3) name com.apple.system.timezone, which System
   Preferences posts), the cached zones are reset and
   NSSystemTimeZoneDidChangeNotification is posted, on the main queue. */
static void watchSystemTimeZone(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        int token;
        notify_register_dispatch("com.apple.system.timezone", &token, dispatch_get_main_queue(), ^(int t) {
            [NSTimeZone resetSystemTimeZone];
            [[NSNotificationCenter defaultCenter] postNotificationName:NSSystemTimeZoneDidChangeNotification
                                                                object:nil];
        });
    });
}

+(NSTimeZone *)systemTimeZone {
    watchSystemTimeZone();
    if (_systemTimeZone == nil) { 
        _systemTimeZone = [[[[NSPlatform currentPlatform] timeZoneClass] systemTimeZone] retain];        
    }

    return _systemTimeZone;
}

+(NSTimeZone *)defaultTimeZone {
    if (_defaultTimeZone == nil)
        _defaultTimeZone = [[self systemTimeZone] retain];
    
    return _defaultTimeZone;
}

/* The system's zone read again; the default too, unless an app set it
   (it was the system's), and CoreFoundation's. */
+(void)resetSystemTimeZone {
    @synchronized(self) {
        [_systemTimeZone release];
        _systemTimeZone=nil;
        if (!_defaultTimeZoneSet) {
            [_defaultTimeZone release];
            _defaultTimeZone=nil;
        }
    }
    CFTimeZoneResetSystem();
}

+(void)setDefaultTimeZone:(NSTimeZone *)timeZone {
    [_defaultTimeZone autorelease];
    _defaultTimeZone = [timeZone retain];
    _defaultTimeZoneSet = timeZone != nil;
}

// The names of the time zone data's zones, from CoreFoundation.
+(NSArray *)knownTimeZoneNames {
    CFArrayRef names=CFTimeZoneCopyKnownNames();

    if(names==NULL)
        return [NSArray array];
    return [(NSArray *)names autorelease];
}

static NSDictionary *_abbreviationDictionary = nil;

+(void)setAbbreviationDictionary:(NSDictionary *)dictionary {
   dictionary=[dictionary copy];
   [_abbreviationDictionary release];
   _abbreviationDictionary=dictionary;
}

/* The time zone data's version, as ICU has it (2019c and the like). */
+(NSString *)timeZoneDataVersion {
   UErrorCode status=U_ZERO_ERROR;
   const char *version=ucal_getTZDataVersion(&status);
   return (U_SUCCESS(status) && version!=NULL) ? [NSString stringWithUTF8String:version] : @"";
}

+(NSDictionary *)abbreviationDictionary {
    if (_abbreviationDictionary == nil) {
        NSString *pathToPlist = [[NSBundle bundleForClass:self] pathForResource:@"NSTimeZoneAbbreviations"
                                                                         ofType:@"plist"];
        _abbreviationDictionary = [[NSDictionary allocWithZone:NULL] initWithContentsOfFile:pathToPlist];
        // Without the resource, CoreFoundation's (the same defaults).
        if (_abbreviationDictionary == nil)
            _abbreviationDictionary = (NSDictionary *)CFTimeZoneCopyAbbreviationDictionary();
        if (_abbreviationDictionary == nil)
            _abbreviationDictionary = [[NSDictionary alloc] init];
    }

    return _abbreviationDictionary;
}

-initWithName:(NSString *)name data:(NSData *)data {
    NSInvalidAbstractInvocation();
    return nil;
}

-initWithName:(NSString *)name {
    return [self initWithName:name data:nil];
}

+(NSTimeZone *)timeZoneWithName:(NSString *)name data:(NSData *)data {
    return [[[self allocWithZone:NULL] initWithName:name data:data] autorelease];
}

+(NSTimeZone *)timeZoneWithName:(NSString *)name {
    return [[[self allocWithZone:NULL] initWithName:name] autorelease];
}

+(NSTimeZone *)timeZoneForSecondsFromGMT:(NSInteger)seconds {
    return [[[NSTimeZone_absolute allocWithZone:NULL] initWithSecondsFromGMT:seconds] autorelease];
}

+(NSTimeZone *)timeZoneWithAbbreviation:(NSString *)abbreviation {
    NSString *fullName = [[self abbreviationDictionary] objectForKey:abbreviation];

    if (fullName != nil)
        return [self timeZoneWithName:fullName];

    return nil;
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    _name=[[coder decodeObjectForKey:@"NS.name"] copy];
    _data=[[coder decodeObjectForKey:@"NS.data"] copy];
   }
   else {
    NSInvalidAbstractInvocation();
    return nil;
}
   return self;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    [coder encodeObject:[self name] forKey:@"NS.name"];
    [coder encodeObject:[self data] forKey:@"NS.data"];
   }
   else {
    NSInvalidAbstractInvocation();
}
}

-copyWithZone:(NSZone *)zone {
    NSInvalidAbstractInvocation();
    return nil;
}

-(NSString *)name {
    return _name;
}

-(NSData *)data {
    return _data;
}

-(BOOL)isEqual:other {
   if(self==other)
    return YES;

    if ([other isKindOfClass:[NSTimeZone class]])
        return [self isEqualToTimeZone:other];

    return NO;
}

-(BOOL)isEqualToTimeZone:(NSTimeZone *)timeZone {
   if(self==timeZone)
    return YES;

    if ([[timeZone name] isEqualToString:[self name]])
        return YES;
    
    return NO;
}

-(NSInteger)secondsFromGMT {
    return [self secondsFromGMTForDate:[NSDate date]];
}

-(NSString *)abbreviation {
    return [self abbreviationForDate:[NSDate date]];
}

-(BOOL)isDaylightSavingTime {
    return [self isDaylightSavingTimeForDate:[NSDate date]];
}

-(NSTimeInterval)daylightSavingTimeOffset {
    return [self daylightSavingTimeOffsetForDate:[NSDate date]];
}

-(NSDate *)nextDaylightSavingTimeTransition {
    return [self nextDaylightSavingTimeTransitionAfterDate:[NSDate date]];
}

-(NSInteger)secondsFromGMTForDate:(NSDate *)date {
    NSInvalidAbstractInvocation();
    return -1;
}

-(NSString *)abbreviationForDate:(NSDate *)date {
    NSInvalidAbstractInvocation();
    return nil;
}

-(BOOL)isDaylightSavingTimeForDate:(NSDate *)date {
    NSInvalidAbstractInvocation();
    return NO;
}

/* Minkar: the three below are CoreFoundation's (CFTimeZone.c, the same
   object as NSTimeZone on the reference platform): this zone as a
   CFTimeZone, from its name and its time zone data (TZif) when it has
   them, by name otherwise, or a fixed offset from GMT for a zone with
   neither (timeZoneForSecondsFromGMT:). CFTimeZoneCreate keeps zones by
   name, so this is cheap after the first time. */
static CFStringRef copyCFString(NSString *string) {
   if(string==nil)
    return NULL;
   return CFStringCreateWithCString(NULL,[string UTF8String],kCFStringEncodingUTF8);
}

static NSString *stringFromCFString(CFStringRef string) {
   CFIndex  length;
   UniChar *buffer;
   NSString *result;

   if(string==NULL)
    return nil;
   length=CFStringGetLength(string);
   buffer=malloc(sizeof(UniChar)*(length+1));
   CFStringGetCharacters(string,CFRangeMake(0,length),buffer);
   result=[NSString stringWithCharacters:buffer length:(NSUInteger)length];
   free(buffer);
   return result;
}

-(CFTimeZoneRef)_copyCFTimeZone {
   CFStringRef   name=copyCFString([self name]);
   NSData       *data=[self data];
   CFTimeZoneRef result=NULL;

   if(name!=NULL && CFStringGetLength(name)>0){
    if([data length]>0){
     CFDataRef cfData=CFDataCreate(NULL,[data bytes],[data length]);

     result=CFTimeZoneCreate(NULL,name,cfData);
     CFRelease(cfData);
    }
    if(result==NULL)
     result=CFTimeZoneCreateWithName(NULL,name,true);
   }
   if(name!=NULL)
    CFRelease(name);
   if(result==NULL)
    result=CFTimeZoneCreateWithTimeIntervalFromGMT(NULL,[self secondsFromGMTForDate:[NSDate date]]);
   return result;
}

/* How far daylight saving time moves the clock at date: 0 outside it. */
-(NSTimeInterval)daylightSavingTimeOffsetForDate:(NSDate *)date {
   CFTimeZoneRef  zone;
   NSTimeInterval result;

   if(date==nil || ![self isDaylightSavingTimeForDate:date])
    return 0;
   zone=[self _copyCFTimeZone];
   if(zone==NULL)
    return 0;
   result=CFTimeZoneGetDaylightSavingTimeOffset(zone,[date timeIntervalSinceReferenceDate]);
   CFRelease(zone);
   return result;
}

/* The zone's next change after date (its data's next period), or nil when
   it has none (a zone of a fixed offset, or past its data's end). */
-(NSDate *)nextDaylightSavingTimeTransitionAfterDate:(NSDate *)date {
   CFTimeZoneRef  zone;
   CFAbsoluteTime next;

   if(date==nil)
    return nil;
   zone=[self _copyCFTimeZone];
   if(zone==NULL)
    return nil;
   next=CFTimeZoneGetNextDaylightSavingTimeTransition(zone,[date timeIntervalSinceReferenceDate]);
   CFRelease(zone);
   if(next==0.0 || !(next>[date timeIntervalSinceReferenceDate]))
    return nil;
   return [NSDate dateWithTimeIntervalSinceReferenceDate:next];
}

/* The zone's name in that style, in the locale's language (ICU's names,
   through CoreFoundation); the current locale for nil. */
-(NSString *)localizedName:(NSTimeZoneNameStyle)style locale:(NSLocale *)locale {
   CFTimeZoneNameStyle cfStyle;
   CFTimeZoneRef       zone;
   CFLocaleRef         cfLocale;
   CFStringRef         identifier,name;
   NSString           *result;

   switch(style){
    case NSTimeZoneNameStyleStandard:            cfStyle=kCFTimeZoneNameStyleStandard; break;
    case NSTimeZoneNameStyleShortStandard:       cfStyle=kCFTimeZoneNameStyleShortStandard; break;
    case NSTimeZoneNameStyleDaylightSaving:      cfStyle=kCFTimeZoneNameStyleDaylightSaving; break;
    case NSTimeZoneNameStyleShortDaylightSaving: cfStyle=kCFTimeZoneNameStyleShortDaylightSaving; break;
    case NSTimeZoneNameStyleGeneric:             cfStyle=kCFTimeZoneNameStyleGeneric; break;
    case NSTimeZoneNameStyleShortGeneric:        cfStyle=kCFTimeZoneNameStyleShortGeneric; break;
    default: return nil;
   }
   if(locale==nil)
    locale=[NSLocale currentLocale];
   identifier=copyCFString([locale localeIdentifier]);
   cfLocale=CFLocaleCreate(NULL,(identifier!=NULL)?identifier:CFSTR(""));
   if(identifier!=NULL)
    CFRelease(identifier);
   zone=[self _copyCFTimeZone];
   name=(zone!=NULL && cfLocale!=NULL)?CFTimeZoneCopyLocalizedName(zone,cfStyle,cfLocale):NULL;
   result=stringFromCFString(name);
   if(name!=NULL)
    CFRelease(name);
   if(zone!=NULL)
    CFRelease(zone);
   if(cfLocale!=NULL)
    CFRelease(cfLocale);
   return result;
}

-(NSString *)description {
    return [NSString stringWithFormat:@"<%@[0x%lx] name: %@>", [self class], self, [self name]];
}

@end
