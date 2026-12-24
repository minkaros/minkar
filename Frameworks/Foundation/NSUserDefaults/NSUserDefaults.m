/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <xlocale.h>
#import <objc/runtime.h>
#import <Foundation/NSUserDefaults.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSThread-Private.h>
#import <Foundation/NSPlatform.h>
#import <Foundation/NSPersistantDomain.h>
#import <Foundation/NSRaiseException.h>
#import <langinfo.h>

@interface NSUserDefaults (MinkarGlobalDomain)
-(void)_reloadGlobalDomain;
@end

/* The global domain without the user's file (_reloadGlobalDomain). */
static char globalBaseKey;

NSString * const NSGlobalDomain=@"NSGlobalDomain";
NSString * const NSArgumentDomain=@"NSArgumentDomain";
NSString * const NSRegistrationDomain=@"NSRegistrationDomain";

NSString * const NSMonthNameArray=@"NSMonthNameArray";
NSString * const NSWeekDayNameArray=@"NSWeekDayNameArray";
NSString * const NSTimeFormatString=@"NSTimeFormatString";
NSString * const NSDateFormatString=@"NSDateFormatString";
NSString * const NSAMPMDesignation=@"NSAMPMDesignation";
NSString * const NSTimeDateFormatString=@"NSTimeDateFormatString";

NSString * const NSShortWeekDayNameArray=@"NSShortWeekDayNameArray";
NSString * const NSShortMonthNameArray=@"NSShortMonthNameArray";

NSString * const NSUserDefaultsDidChangeNotification=@"NSUserDefaultsDidChangeNotification";

@implementation NSUserDefaults

-(void)registerArgumentDefaults {
   NSMutableDictionary *reg=[NSMutableDictionary dictionary];
   NSArray             *args=[[NSProcessInfo processInfo] arguments];
   NSInteger                  i,count=[args count];

   /* Each "-name value" pair, wherever it is among the arguments, as on
      the reference platform (it stopped at the first other argument). */
   for(i=1;i<count-1;i++){
    NSString *key=[args objectAtIndex:i];
    NSString *val=[args objectAtIndex:i+1];
    NSString *pval;

    if([key length]<2 || [key characterAtIndex:0]!='-')
     continue;
    i++;

    key=[key substringFromIndex:1];

    NS_DURING
     if((pval=[val propertyList])==nil)
      pval=val;
      
    NS_HANDLER
     pval=val;
    NS_ENDHANDLER

    [reg setObject:pval forKey:key];
   }

   [_domains setObject:reg forKey:NSArgumentDomain];
}

-(void)registerFoundationDefaults {
   NSString     *path=[[NSBundle bundleForClass:[self class]] 
                  pathForResource:@"NSUserDefaults" ofType:@"plist"];
   NSDictionary *plist=[NSDictionary dictionaryWithContentsOfFile:path];

   if(plist==nil)
    NSCLog("internal error, unable to locate NSUserDefaults.plist, path=%s, bundle at %s",path == nil ? "" : [path UTF8String],[[[NSBundle bundleForClass:[self class]]  resourcePath] UTF8String]);
   else
    [_domains setObject:plist forKey:@"Foundation"];
}

-(void)registerProcessNameDefaults {
#if 0
   NSString *directory=[[_domains objectForKey:@"Foundation"] objectForKey:@"NSUserDefaultsUserDirectory"];
   NSString *path=[[[directory stringByAppendingPathComponent:[[NSProcessInfo processInfo] processName]] stringByAppendingPathExtension:@"plist"] stringByExpandingTildeInPath];

   if(path!=nil){
    NSDictionary *plist=[NSDictionary dictionaryWithContentsOfFile:path];

    [_domains setObject:plist forKey:[[NSProcessInfo processInfo] processName]];
   }
#else
  NSString           *name=[[NSBundle mainBundle] bundleIdentifier];
  NSPersistantDomain *domain;
  
  if(name==nil)
   name=[NSString stringWithFormat:@"noid.%@",[[NSProcessInfo processInfo] processName]];
   
  domain=[[[NSPlatform currentPlatform] persistantDomainClass] persistantDomainWithName:name];

  [_domains setObject:domain forKey:[[NSProcessInfo processInfo] processName]];
#endif

}

-init {
   _domains=[NSMutableDictionary new];
   _searchList=[[NSArray allocWithZone:NULL] initWithObjects:
      NSArgumentDomain,
      [[NSProcessInfo processInfo] processName],
      NSGlobalDomain,
      NSRegistrationDomain,
     @"Foundation",
      nil];

   [[NSProcessInfo processInfo] environment];
   
   [self registerFoundationDefaults];

   [self registerArgumentDefaults];
   [self registerProcessNameDefaults];

    /* The global domain's own values and the locale's names below; the
       user's global preferences are read over them (_reloadGlobalDomain). */
    NSMutableDictionary *dict = [NSMutableDictionary new];
    // Minkar: was addEntriesWithDictionary:, which does not exist.
    [dict addEntriesFromDictionary:[_domains objectForKey:NSGlobalDomain]];
    
    // Minkar: the names come from the user's locale through nl_langinfo_l,
    // without touching the process's locale. This switched it with
    // setlocale(LC_ALL) and "restored" it from setlocale's own buffer,
    // which the switch had overwritten: the process kept the new locale.
    const char *lstr = [[[[NSLocale currentLocale] localeIdentifier]
        stringByAppendingString:@".UTF-8"] UTF8String];
    locale_t names = newlocale(LC_ALL_MASK, lstr, NULL);
    if (names == NULL)
        names = newlocale(LC_ALL_MASK, "C", NULL);
    
    // long day names
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:7];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_1, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_2, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_3, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_4, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_5, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_6, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(DAY_7, names)]];
    [dict setObject:arr forKey:NSWeekDayNameArray];

    // short day names
    arr = [NSMutableArray arrayWithCapacity:7];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_1, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_2, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_3, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_4, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_5, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_6, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABDAY_7, names)]];
    [dict setObject:arr forKey:NSShortWeekDayNameArray];

    // long month names
    arr = [NSMutableArray arrayWithCapacity:12];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_1, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_2, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_3, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_4, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_5, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_6, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_7, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_8, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_9, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_10, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_11, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(MON_12, names)]];
    [dict setObject:arr forKey:NSMonthNameArray];

    // short month names
    arr = [NSMutableArray arrayWithCapacity:12];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_1, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_2, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_3, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_4, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_5, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_6, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_7, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_8, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_9, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_10, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_11, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(ABMON_12, names)]];
    [dict setObject:arr forKey:NSShortMonthNameArray];

    [dict setObject:[NSString stringWithUTF8String:nl_langinfo_l(T_FMT, names)]
        forKey:NSTimeFormatString];
    [dict setObject:[NSString stringWithUTF8String:nl_langinfo_l(D_FMT, names)]
        forKey:NSDateFormatString];
    [dict setObject:[NSString stringWithUTF8String:nl_langinfo_l(D_T_FMT, names)]
        forKey:NSTimeDateFormatString];

    arr = [NSMutableArray arrayWithCapacity:2];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(AM_STR, names)]];
    [arr addObject:[NSString stringWithUTF8String:nl_langinfo_l(PM_STR, names)]];
    [dict setObject:arr forKey:NSAMPMDesignation];

    freelocale(names);
    objc_setAssociatedObject(self, &globalBaseKey, dict, OBJC_ASSOCIATION_RETAIN);
    [dict release];
    [self _reloadGlobalDomain];

   [_domains setObject:[NSMutableDictionary dictionary]
                forKey:NSRegistrationDomain];

   return self;
}

-(void)dealloc {
   [_domains release];
   [_searchList release];
   [_dictionaryRep release];
   [_persistentName release];
   [super dealloc];
}

/* Only the user running the process has defaults here. */
-initWithUser:(NSString *)user {
   if(user!=nil && ![user isEqualToString:NSUserName()]){
    [self release];
    return nil;
   }
   return [self init];
}

-initWithSuiteName:(NSString *)suiteName {
   NSString           *identifier=[[NSBundle mainBundle] bundleIdentifier];
   NSPersistantDomain *domain;

   self=[self init];
   if(self==nil || suiteName==nil || [suiteName isEqualToString:identifier])
    return self;
   if([suiteName isEqualToString:NSGlobalDomain]){
    [self release];
    return nil;
   }
   domain=[[[NSPlatform currentPlatform] persistantDomainClass] persistantDomainWithName:suiteName];
   @synchronized(self){
    [_domains setObject:domain forKey:suiteName];
    _persistentName=[suiteName copy];
    [_searchList release];
    _searchList=[[NSArray alloc] initWithObjects:NSArgumentDomain,suiteName,NSGlobalDomain,NSRegistrationDomain,@"Foundation",nil];
   }
   return self;
}

static NSUserDefaults* stdUserDefaults = nil;

/* Set while the standard defaults are made: what they read then (NSBundle
   resources) must not ask for them. */
static BOOL creatingStandardDefaults;

+(NSUserDefaults *)standardUserDefaults {
	@synchronized(self) {
		if (nil == stdUserDefaults && !creatingStandardDefaults) {
			creatingStandardDefaults = YES;
			stdUserDefaults = [[NSUserDefaults alloc] init];
			creatingStandardDefaults = NO;
		}
	}
	return stdUserDefaults;
}

+(void)resetStandardUserDefaults {
   NSUnimplementedMethod();
}

/* Whether +standardUserDefaults may be asked: always, but while they are
   being made (it was only once made, so the first lookups ignored the
   user's languages). */
+ (BOOL)standardUserDefaultsAvailable
{
    return stdUserDefaults != nil || !creatingStandardDefaults;
}

/* A suite is searched after the application's own domain. */
-(void)addSuiteNamed:(NSString *)name {
   if(name==nil || [name isEqualToString:NSGlobalDomain])
    return;
   @synchronized(self){
    NSMutableArray *list=[[_searchList mutableCopy] autorelease];
    NSUInteger      index=[list indexOfObject:NSGlobalDomain];

    if([list containsObject:name])
     return;
    if([_domains objectForKey:name]==nil)
     [_domains setObject:[[[NSPlatform currentPlatform] persistantDomainClass] persistantDomainWithName:name] forKey:name];
    [list insertObject:name atIndex:(index!=NSNotFound)?index:[list count]];
    [_searchList release];
    _searchList=[list copy];
    [_dictionaryRep autorelease];
    _dictionaryRep=nil;
   }
}

-(void)removeSuiteNamed:(NSString *)name {
   @synchronized(self){
    NSMutableArray *list=[[_searchList mutableCopy] autorelease];

    if(name==nil || [name isEqualToString:_persistentName])
     return;
    [list removeObject:name];
    [_searchList release];
    _searchList=[list copy];
    [_dictionaryRep autorelease];
    _dictionaryRep=nil;
   }
}

-(NSArray *)searchList {
   return _searchList;
}

-(void)setSearchList:(NSArray *)array {
	@synchronized(self) {
		[array retain];
	   [_searchList release];
	   _searchList=array;
	}
}

-(NSDictionary *)_buildDictionaryRep {
	NSMutableDictionary *result=[NSMutableDictionary dictionary];
	@synchronized(self) {
	   NSInteger                  i,count=[_searchList count];

	   for(i=0;i<count;i++){
		NSDictionary *domain=[_domains objectForKey:[_searchList objectAtIndex:i]];
		NSEnumerator *state=[domain keyEnumerator];
		id            key;

		while((key=[state nextObject])!=nil){
		 id value=[domain objectForKey:key];

	// NSPersistantDomain may return nil, addEntriesFromDictionary doesn't do that test
		 if(value!=nil)
		  [result setObject:value forKey:key];
		}
	   }
	}
   return result;
}

-(NSDictionary *)dictionaryRepresentation {
	NSDictionary* dictRep = nil;
	@synchronized(self) {
	   if(_dictionaryRep==nil)
		_dictionaryRep=[[self _buildDictionaryRep] retain];

		dictRep = _dictionaryRep;
	}
	return dictRep;
}

-(void)registerDefaults:(NSDictionary *)values {
	@synchronized(self) {
		[[_domains objectForKey:NSRegistrationDomain] addEntriesFromDictionary:values];
	}
}


-(NSArray *)volatileDomainNames {
   NSUnimplementedMethod();
   return nil;
}

-(NSArray *)persistentDomainNames {
    return [NSArray arrayWithObject:[[NSProcessInfo processInfo] processName]];
}

-(NSDictionary *)volatileDomainForName:(NSString *)name {
   NSUnimplementedMethod();
   return nil;
}

/* Minkar: the persistent domain a name stands for, as an object of the
   platform's domain class: the one these defaults already hold for it
   (the application's own, a suite), else one read from its file now.
   NSGlobalDomain is the user's global preferences (.GlobalPreferences,
   as _reloadGlobalDomain reads them). */
-(id)_persistentDomainObjectForName:(NSString *)name {
   id domain=nil;

   if([name isEqualToString:NSGlobalDomain])
    return [[[NSPlatform currentPlatform] persistantDomainClass] persistantDomainWithName:@".GlobalPreferences"];
   @synchronized(self){
    domain=[_domains objectForKey:name];
    if(domain==nil && ([name isEqualToString:[[NSBundle mainBundle] bundleIdentifier]] ||
                       [name isEqualToString:_persistentName]))
     domain=[self persistantDomain];
    if(![domain isKindOfClass:[NSPersistantDomain class]])
     domain=nil;
    [[domain retain] autorelease];
   }
   if(domain==nil)
    domain=[[[NSPlatform currentPlatform] persistantDomainClass] persistantDomainWithName:name];
   return domain;
}

-(NSDictionary *)persistentDomainForName:(NSString *)name {
   NSMutableDictionary   *result=[NSMutableDictionary dictionary];
   NSPersistantDomain    *domain;
   NSArray               *allKeys;
   NSInteger                    i,count;

   if(name==nil)
    return nil;
   domain=[self _persistentDomainObjectForName:name];
   allKeys=[domain allKeys];
   count=[allKeys count];
   for(i=0;i<count;i++){
    NSString *key=[allKeys objectAtIndex:i];
       id value = [domain objectForKey: key];
       if (value) {
           [result setObject:value forKey:key];
       }
   }

   return result;
}

-(void)setVolatileDomain:(NSDictionary *)domain
  forName:(NSString *)name {
   NSUnimplementedMethod();
}

/* Minkar: the domain becomes the dictionary given, as the documentation
   says ("sets the dictionary for the specified persistent domain"): its
   keys take the dictionary's values and the keys it does not have go.
   It is written to the domain's file before this returns, so that
   persistentDomainForName: gives it back, in this process, in another one
   (after it synchronizes) and at the next launch. */
-(void)setPersistentDomain:(NSDictionary *)domain
   forName:(NSString *)name {
   id target;

   if(name==nil)
    return;
   target=[self _persistentDomainObjectForName:name];
   @synchronized(self){
    /* What the file holds now (another process may have written keys this
       one has not read): those go too when the dictionary lacks them. */
    if([target respondsToSelector:@selector(synchronize)])
     [target synchronize];
    for(NSString *key in [[[target allKeys] copy] autorelease])
     if([domain objectForKey:key]==nil)
      [target removeObjectForKey:key];
    for(NSString *key in domain)
     [target setObject:[domain objectForKey:key] forKey:key];
    if([target respondsToSelector:@selector(synchronize)])
     [target synchronize];
    [_dictionaryRep autorelease];
    _dictionaryRep=nil;
   }
   if([name isEqualToString:NSGlobalDomain])
    [self _reloadGlobalDomain];
   [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self];
}


-(void)removeVolatileDomainForName:(NSString *)name {
   NSUnimplementedMethod();
}

/* The domain's values go, from memory and its file. */
-(void)removePersistentDomainForName:(NSString *)name {
   id domain;

   @synchronized(self){
    domain=[_domains objectForKey:name];
    if(domain==nil && [name isEqualToString:[[NSBundle mainBundle] bundleIdentifier]])
     domain=[self persistantDomain];
    for(NSString *key in [[[domain allKeys] copy] autorelease])
     [domain removeObjectForKey:key];
    if([domain respondsToSelector:@selector(synchronize)])
     [domain synchronize];
    [_dictionaryRep autorelease];
    _dictionaryRep=nil;
   }
   [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self];
}

/* Minkar: the user's global preferences (defaults -g: AppleLanguages,
   AppleActionOnDoubleClick...), from the reference platform's file,
   .GlobalPreferences.plist, over what the global domain had before them.
   Read when the defaults are made, and again by synchronize, so a change
   another process made (System Preferences) is seen, as on the
   reference. */
-(void)_reloadGlobalDomain {
   NSDictionary *base = objc_getAssociatedObject(self, &globalBaseKey);
   NSMutableDictionary *dict;

   if(base == nil) {
      base = [[[_domains objectForKey:NSGlobalDomain] copy] autorelease];
      if(base == nil)
         base = [NSDictionary dictionary];
      objc_setAssociatedObject(self, &globalBaseKey, base, OBJC_ASSOCIATION_RETAIN);
   }
   dict = [NSMutableDictionary dictionaryWithDictionary:base];
   NSPersistantDomain *global = [[[NSPlatform currentPlatform] persistantDomainClass]
       persistantDomainWithName:@".GlobalPreferences"];
   for (NSString *key in [global allKeys]) {
      id value = [global objectForKey:key];
      if (value != nil)
         [dict setObject:value forKey:key];
   }
   @synchronized(self) {
      [_domains setObject:dict forKey:NSGlobalDomain];
      [_dictionaryRep autorelease];
      _dictionaryRep=nil;
   }
}

-(BOOL)synchronize {
   NSMutableDictionary *p = [self persistantDomain];
   if(p) {
      [p synchronize];
      @synchronized(self) {
         [_dictionaryRep autorelease];
         _dictionaryRep=nil;
      }
   }
   [self _reloadGlobalDomain];
   return YES;
}

-(NSMutableDictionary *)persistantDomain {
	NSMutableDictionary *dict = nil;
	@synchronized(self) {
		dict = [_domains objectForKey:(_persistentName!=nil)?_persistentName:[[NSProcessInfo processInfo] processName]];
		[[dict retain] autorelease];
	}
	return dict;
}

-objectForKey:(NSString *)defaultName {
	@synchronized(self) {
	   NSInteger i,count=[_searchList count];

	   for(i=0;i<count;i++){
		NSDictionary *domain=[_domains objectForKey:[_searchList objectAtIndex:i]];
		id            object=[domain objectForKey:defaultName];

		if(object!=nil)
		 return object;
	   }
	}
   return nil;
}

-(NSData *)dataForKey:(NSString *)defaultName {
   NSData *data=[self objectForKey:defaultName];

   return [data isKindOfClass:objc_lookUpClass("NSData")]?data:(NSData *)nil;
}

-(NSString *)stringForKey:(NSString *)defaultName {
   NSString *string=[self objectForKey:defaultName];

   return [string isKindOfClass:objc_lookUpClass("NSString")]?string:(NSString *)nil;
}

-(NSArray *)arrayForKey:(NSString *)defaultName {
   NSArray *array=[self objectForKey:defaultName];

   return [array isKindOfClass:objc_lookUpClass("NSArray")]?array:(NSArray *)nil;
}


-(NSDictionary *)dictionaryForKey:(NSString *)defaultName {
   NSDictionary *dictionary=[self objectForKey:defaultName];

   return [dictionary isKindOfClass:objc_lookUpClass("NSDictionary")]?dictionary:(NSDictionary *)nil;
}

-(NSArray *)stringArrayForKey:(NSString *)defaultName {
   NSArray *array=[self objectForKey:defaultName];
   NSInteger      count;

   if(![array isKindOfClass:objc_lookUpClass("NSArray")])
    return nil;

   count=[array count];
   while(--count>=0)
    if(![[array objectAtIndex:count] isKindOfClass:objc_lookUpClass("NSString")])
     return nil;

   return array;
}


-(BOOL)boolForKey:(NSString *)defaultName {
   id object=[self objectForKey:defaultName];

   if([object isKindOfClass:[NSNumber class]] || [object isKindOfClass:[NSString class]])
    return [object boolValue];
   
   return NO;
}

-(NSInteger)integerForKey:(NSString *)defaultName {
   id number=[self objectForKey:defaultName];

   return [number isKindOfClass:objc_lookUpClass("NSString")]?[(NSString *)number integerValue]:
     ([number isKindOfClass:objc_lookUpClass("NSNumber")]?[(NSNumber *)number integerValue]:0);
}


-(float)floatForKey:(NSString *)defaultName {
   id number=[self objectForKey:defaultName];

   return [number isKindOfClass:objc_lookUpClass("NSString")]?[(NSString *)number floatValue]:
     ([number isKindOfClass:objc_lookUpClass("NSNumber")]?[(NSNumber *)number floatValue]:0.0);

}

-(double)doubleForKey:(NSString *)defaultName {
	id number=[self objectForKey:defaultName];
	
	return [number isKindOfClass:objc_lookUpClass("NSString")]?[(NSString *)number doubleValue]:
	([number isKindOfClass:objc_lookUpClass("NSNumber")]?[(NSNumber *)number doubleValue]:0.0);
	
}

/* Minkar: key-value coding on the defaults' keys, as the public
   documentation describes them (observed with key-value observing): a
   key's value is its default, nil when it has none, and setting it sets
   the default. Sparkle observes its keys so. */
-valueForKey:(NSString *)key {
   return [self objectForKey:key];
}

-(void)setValue:value forKey:(NSString *)key {
   [self setObject:value forKey:key];
}

-(void)setObject:value forKey:(NSString *)key {
	@synchronized(self) {
        // We'll remove from the persistant domain the values that are equal to the registered one
        // Cocoa does that - even if the method documentation says nothing about it
        if ([value isEqual:[[_domains objectForKey:NSRegistrationDomain] objectForKey:key]]) {
            value = nil;
        }
        if (value) {
            [[self persistantDomain] setObject:value forKey:key];
        } else {
            [[self persistantDomain] removeObjectForKey:key];
        }
	   [_dictionaryRep autorelease];
	   _dictionaryRep=nil;
	   
	   [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self];
	}
}

/* A boolean, as the reference keeps it (strings "YES" and "NO" written
   before still read as booleans). */
-(void)setBool:(BOOL)value forKey:(NSString *)defaultName {
   [self setObject:[NSNumber numberWithBool:value] forKey:defaultName];
}

-(NSURL *)URLForKey:(NSString *)defaultName {
   id value=[self objectForKey:defaultName];

   if([value isKindOfClass:[NSURL class]])
    return value;
   if([value isKindOfClass:[NSString class]])
    return ([value length]>0)?[NSURL fileURLWithPath:[value stringByExpandingTildeInPath]]:nil;
   if([value isKindOfClass:[NSData class]]){
    id url=[NSKeyedUnarchiver unarchiveObjectWithData:value];

    return [url isKindOfClass:[NSURL class]]?url:nil;
   }
   return nil;
}

-(void)setURL:(NSURL *)url forKey:(NSString *)defaultName {
   if(url==nil)
    [self removeObjectForKey:defaultName];
   else if([url isFileURL])
    [self setObject:[[url path] stringByAbbreviatingWithTildeInPath] forKey:defaultName];
   else
    [self setObject:[NSKeyedArchiver archivedDataWithRootObject:url] forKey:defaultName];
}

-(void)setInteger:(NSInteger)value forKey:(NSString *)defaultName {
   [self setObject:[NSNumber numberWithInteger:value] forKey:defaultName];
}

-(void)setFloat:(float)value forKey:(NSString *)defaultName {
   [self setObject:[NSNumber numberWithFloat:value] forKey:defaultName];
}

-(void)setDouble:(double)value forKey:(NSString *)defaultName {
	[self setObject:[NSNumber numberWithDouble:value] forKey:defaultName];
}

-(void)removeObjectForKey:(NSString *)key {
	@synchronized(self) {
	   [[self persistantDomain] removeObjectForKey:key];
	   [_dictionaryRep autorelease];
	   _dictionaryRep=nil;
	   
	   [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self];
	}
}

/* No value is forced: Minkar has no managed preferences. */
-(BOOL)objectIsForcedForKey:(NSString *)key {
   return NO;
}

-(BOOL)objectIsForcedForKey:(NSString *)key inDomain:(NSString *)domain {
   return NO;
}

@end
