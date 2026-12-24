/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSPasteboard.h>
#import <CoreServices/CoreServices.h>
#import <AppKit/NSRaise.h>
#include <mach/mach.h>
#include <servers/bootstrap.h>
#include <string.h>
#include "Pasteboard.h"		/* MIG, generated from Pasteboard/Pasteboard.defs */
#include "PasteboardProvider.h"	/* MIG, from Pasteboard/PasteboardProvider.defs: */
#include "PasteboardProviderServer.h"	/* its client and its server */
#import <AppKit/NSApplication.h>
#import <AppKit/NSPasteboardItem.h>
#import <AppKit/NSWorkspace.h>
#include <CoreServices/CoreServices.h>

NSString *const NSPasteboardURLReadingFileURLsOnlyKey = @"NSPasteboardURLReadingFileURLsOnlyKey";
NSString *const NSPasteboardURLReadingContentsConformToTypesKey = @"NSPasteboardURLReadingContentsConformToTypesKey";

/* An object read for readObjectsForClasses:options: kept or not, by the
   URL options: only file URLs, only files of these types. */
static BOOL passesURLOptions(id object, NSDictionary *options) {
   if (![object isKindOfClass:[NSURL class]] || [options count] == 0)
      return YES;
   NSURL *url = object;
   NSArray *types = [options objectForKey:NSPasteboardURLReadingContentsConformToTypesKey];
   if ([[options objectForKey:NSPasteboardURLReadingFileURLsOnlyKey] boolValue] && ![url isFileURL])
      return NO;
   if ([types count] > 0) {
      if (![url isFileURL])
         return NO;
      NSString *uti = [[NSWorkspace sharedWorkspace] typeOfFile:[url path] error:NULL];
      if (uti == nil)
         return NO;
      for (NSString *want in types)
         if (UTTypeConformsTo((CFStringRef)uti, (CFStringRef)want))
            return YES;
      return NO;
   }
   return YES;
}

/*
 * Copyright (c) 2026 The Minkar contributors (the pasteboard server's
 * client below, the uniform type identifiers and the API of 10.6 and
 * later); same license as above.
 *
 * NSPasteboard keeps nothing itself: every pasteboard lives in the
 * pasteboard server (pboard, CoreServices/pboard), the caller's user's
 * own, so other processes of the same user see what this one writes.
 * Types are stored as uniform type identifiers; the older NS*PboardType
 * names are taken as the same types, and types lists both.
 *
 * Data given later: the types an owner declares (pasteboard:
 * provideDataForType:), an item's types with a data provider and the
 * types a writer marks NSPasteboardWritingPromised are promised to the
 * server with this process's provider port, a Mach port on the main run
 * loop. A reader in another process asks that port for the data, and
 * waits at most ten seconds (PasteboardProvider.defs); one in this
 * process gets it directly.
 */

NSString *const NSPasteboardTypeString = @"public.utf8-plain-text";
NSString *const NSPasteboardTypePDF = @"com.adobe.pdf";
NSString *const NSPasteboardTypeTIFF = @"public.tiff";
NSString *const NSPasteboardTypePNG = @"public.png";
NSString *const NSPasteboardTypeRTF = @"public.rtf";
NSString *const NSPasteboardTypeRTFD = @"com.apple.flat-rtfd";
NSString *const NSPasteboardTypeHTML = @"public.html";
NSString *const NSPasteboardTypeTabularText = @"public.utf8-tab-separated-values-text";
NSString *const NSPasteboardTypeFont = @"com.apple.cocoa.pasteboard.character-formatting";
NSString *const NSPasteboardTypeRuler = @"com.apple.cocoa.pasteboard.paragraph-formatting";
NSString *const NSPasteboardTypeColor = @"com.apple.cocoa.pasteboard.color";
NSString *const NSPasteboardTypeSound = @"com.apple.cocoa.pasteboard.sound";
NSString *const NSPasteboardTypeMultipleTextSelection = @"com.apple.cocoa.pasteboard.multiple-text-selection";
NSString *const NSPasteboardTypeTextFinderOptions = @"com.apple.cocoa.pasteboard.find-panel-search-options";
NSString *const NSPasteboardTypeURL = @"public.url";
NSString *const NSPasteboardTypeFileURL = @"public.file-url";

NSString * const NSColorPboardType=@"NSColorPboardType";
NSString * const NSFileContentsPboardType=@"NSFileContentsPboardType";
NSString * const NSFilenamesPboardType=@"NSFilenamesPboardType";
// The reference's value.
NSString * const NSFilesPromisePboardType=@"Apple files promise pasteboard type";
NSString * const NSFontPboardType=@"NSFontPboardType";
NSString * const NSPDFPboardType=@"NSPDFPboardType";
NSString * const NSPICTPboardType=@"NSPICTPboardType";
NSString * const NSPostScriptPboardType=@"NSPostScriptPboardType";
NSString * const NSRTFDPboardType=@"NSRTFDPboardType";
NSString * const NSRTFPboardType=@"NSRTFPboardType";
NSString * const NSRulerPboardType=@"NSRulerPboardType";
NSString * const NSStringPboardType=@"NSStringPboardType";
NSString * const NSTabularTextPboardType=@"NSTabularTextPboardType";
NSString * const NSTIFFPboardType=@"NSTIFFPboardType";
NSString * const NSURLPboardType=@"NSURLPboardType";
NSString * const NSHTMLPboardType=@"Apple HTML pasteboard type";

NSString * const NSDragPboard=@"Apple CFPasteboard drag";
NSString * const NSFindPboard=@"Apple CFPasteboard find";
NSString * const NSFontPboard=@"Apple CFPasteboard font";
NSString * const NSGeneralPboard=@"Apple CFPasteboard general";
NSString * const NSRulerPboard=@"Apple CFPasteboard ruler";

NSString * const NSPasteboardNameGeneral=@"Apple CFPasteboard general";
NSString * const NSPasteboardNameFont=@"Apple CFPasteboard font";
NSString * const NSPasteboardNameRuler=@"Apple CFPasteboard ruler";
NSString * const NSPasteboardNameFind=@"Apple CFPasteboard find";
NSString * const NSPasteboardNameDrag=@"Apple CFPasteboard drag";

/* The older names and the types they are. */
static NSDictionary *legacyTypes(void) {
   static NSDictionary *map;
   if (map == nil)
      map = [[NSDictionary alloc] initWithObjectsAndKeys:
         NSPasteboardTypeString, NSStringPboardType,
         NSPasteboardTypePDF, NSPDFPboardType,
         NSPasteboardTypeTIFF, NSTIFFPboardType,
         NSPasteboardTypeRTF, NSRTFPboardType,
         NSPasteboardTypeRTFD, NSRTFDPboardType,
         NSPasteboardTypeHTML, NSHTMLPboardType,
         NSPasteboardTypeTabularText, NSTabularTextPboardType,
         NSPasteboardTypeFont, NSFontPboardType,
         NSPasteboardTypeRuler, NSRulerPboardType,
         NSPasteboardTypeColor, NSColorPboardType,
         NSPasteboardTypeURL, NSURLPboardType,
         nil];
   return map;
}

static NSString *canonicalType(NSString *type) {
   NSString *uti = [legacyTypes() objectForKey:type];
   return uti != nil ? uti : type;
}

static NSString *legacyNameOf(NSString *uti) {
   NSArray *names = [legacyTypes() allKeysForObject:uti];
   return [names count] > 0 ? [names objectAtIndex:0] : nil;
}

/* ---- The server ---- */

static mach_port_t sServer = MACH_PORT_NULL;

static mach_port_t serverPort(BOOL again) {
   @synchronized([NSPasteboard class]) {
      if (again && sServer != MACH_PORT_NULL) {
         mach_port_deallocate(mach_task_self(), sServer);
         sServer = MACH_PORT_NULL;
      }
      if (sServer == MACH_PORT_NULL &&
          bootstrap_look_up(bootstrap_port, "org.minkar.pboard", &sServer) != KERN_SUCCESS)
         sServer = MACH_PORT_NULL;
      return sServer;
   }
}

/* A call, again once with a new lookup if the server went away. */
#define PB_CALL(call) ({ \
   kern_return_t _kr = MACH_SEND_INVALID_DEST; \
   for (int _try = 0; _try < 2; _try++) { \
      mach_port_t server = serverPort(_try > 0); \
      if (server == MACH_PORT_NULL) { _kr = MACH_SEND_INVALID_DEST; continue; } \
      _kr = (call); \
      if (_kr != MACH_SEND_INVALID_DEST && _kr != MIG_SERVER_DIED) break; \
   } \
   _kr; })

static BOOL nameFits(NSString *name, char *out) {
   return name != nil && [name getCString:out maxLength:sizeof(pb_name_t)
                                  encoding:NSUTF8StringEncoding];
}

@interface NSPasteboard () {
   NSMutableDictionary *_promised;   /* item (NSNumber) -> type -> the writer that gives it */
}
-(BOOL)_provideLocally:(NSString *)type item:(NSInteger)item;
-(NSInteger)_ownChangeCount;
-(NSData *)_serverDataForType:(NSString *)type item:(NSInteger)item result:(int32_t *)result
   found:(NSInteger *)found;
-(NSData *)_dataForType:(NSString *)type item:(NSInteger)item;
-(NSArray *)_itemTypes;
-(BOOL)_declaredStillCurrent;
@end

@interface NSPasteboardItem (NSPasteboardPromises)
-(id)_dataProviderForType:(NSPasteboardType)type;
-(id)_storedValueForType:(NSPasteboardType)type;
@end

/* NSPasteboardItem.m: where an item is on a pasteboard (its index, for
   the change count it was written or read at), and the items a
   pasteboard's server items are read as. */
void _NSPasteboardItemSetPlace(NSPasteboardItem *item, NSPasteboard *pasteboard, NSInteger index,
   NSInteger changeCount);
NSInteger _NSPasteboardItemIndexOn(NSPasteboardItem *item, NSPasteboard *pasteboard);
NSPasteboardItem *_NSPasteboardItemReadFrom(NSPasteboard *pasteboard, NSInteger index,
   NSArray *types, NSInteger changeCount);

/* ---- This process's provider port ---- */

static mach_port_t sProviderPort = MACH_PORT_NULL;
static CFRunLoopSourceRef sProviderSource;
static CFAbsoluteTime sLastProvided;

/* When this process last gave promised data (a drag's source waits for
   the drop's answer while it does). */
CFAbsoluteTime _NSPasteboardLastProvidedTime(void);
CFAbsoluteTime _NSPasteboardLastProvidedTime(void) {
   return sLastProvided;
}

static void providerReceived(CFMachPortRef port, void *message, CFIndex size, void *info) {
   union {
      mig_reply_error_t error;
      uint8_t bytes[1024];
   } reply;

   @autoreleasepool {
      PasteboardProvider_server((mach_msg_header_t *)message, &reply.error.Head);
   }
   if (reply.error.Head.msgh_remote_port != MACH_PORT_NULL && reply.error.RetCode != MIG_NO_REPLY)
      mach_msg(&reply.error.Head, MACH_SEND_MSG | MACH_SEND_TIMEOUT, reply.error.Head.msgh_size, 0,
         MACH_PORT_NULL, 1000, MACH_PORT_NULL);
}

static mach_port_t providerPort(void) {
   @synchronized([NSPasteboard class]) {
      if (sProviderPort == MACH_PORT_NULL) {
         CFMachPortRef port = CFMachPortCreate(NULL, providerReceived, NULL, NULL);
         if (port == NULL)
            return MACH_PORT_NULL;
         CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, port, 0);
         CFRunLoopRef main = CFRunLoopGetMain();
         /* Also while the main thread tracks a drag or runs a panel. */
         CFRunLoopAddSource(main, source, kCFRunLoopCommonModes);
         for (NSString *mode in [NSArray arrayWithObjects:NSDefaultRunLoopMode,
                NSEventTrackingRunLoopMode, NSModalPanelRunLoopMode, nil])
            CFRunLoopAddSource(main, source, (CFStringRef)mode);
         sProviderSource = source;
         sProviderPort = CFMachPortGetPort(port);
      }
      return sProviderPort;
   }
}

/* The provider port served in one more mode of the main run loop: the
   one a Services request waits for its reply in (NSServices.m), so a
   provider can read what this process promised. */
void _NSPasteboardServeInRunLoopMode(CFStringRef mode);
void _NSPasteboardServeInRunLoopMode(CFStringRef mode) {
   @synchronized([NSPasteboard class]) {
      if (sProviderSource != NULL)
         CFRunLoopAddSource(CFRunLoopGetMain(), sProviderSource, mode);
   }
}

@implementation NSPasteboard

static NSMutableDictionary *sPasteboards;

/* The item a data provider of this process is giving data for: the
   pasteboard's setData:forType: and the like write to it, rather than
   to the first item, while the provider runs. */
static NSPasteboard *sProvidingPasteboard;
static NSInteger sProvidingItem;

+(NSPasteboard *)generalPasteboard {
   return [self pasteboardWithName:NSPasteboardNameGeneral];
}

+(NSPasteboard *)pasteboardWithName:(NSString *)name {
   if (name == nil)
      return nil;
   @synchronized(self) {
      if (sPasteboards == nil)
         sPasteboards = [[NSMutableDictionary alloc] init];
      NSPasteboard *p = [sPasteboards objectForKey:name];
      if (p == nil) {
         p = [[[self alloc] init] autorelease];
         p->_name = [name copy];
         p->_declaredTypes = [[NSMutableArray alloc] init];
         [sPasteboards setObject:p forKey:name];
      }
      return p;
   }
}

+(NSPasteboard *)pasteboardWithUniqueName {
   return [self pasteboardWithName:[NSString stringWithFormat:@"Minkar unique pasteboard %@",
      [[NSProcessInfo processInfo] globallyUniqueString]]];
}

-(void)dealloc {
   [_promised release];
   [_owner release];
   [_name release];
   [_declaredTypes release];
   [super dealloc];
}

-(NSString *)name {
   return _name;
}

-(void)releaseGlobally {
   pb_name_t n;
   if (nameFits(_name, n))
      PB_CALL(pb_release(server, n));
   @synchronized([NSPasteboard class]) {
      [[self retain] autorelease];
      [sPasteboards removeObjectForKey:_name];
   }
}

-(NSInteger)changeCount {
   pb_name_t n;
   int32_t count = 0;
   if (!nameFits(_name, n) || PB_CALL(pb_change_count(server, n, &count)) != KERN_SUCCESS)
      return 0;
   return count;
}

/* The change count of this process's last clear or declare. */
-(NSInteger)_ownChangeCount {
   return _changeCount;
}

/* Whether what this process wrote last is still the pasteboard's. */
-(BOOL)_ownsCurrent {
   return _changeCount != 0 && [self changeCount] == _changeCount;
}

/* Whether this process still owns what it declared last. */
-(BOOL)_declaredStillCurrent {
   return [_declaredTypes count] > 0 && [self _ownsCurrent];
}

/* The data providers of the items this process wrote, told that the
   pasteboard no longer needs them (once each). */
-(void)_finishProviders {
   NSMutableArray *told = [NSMutableArray array];
   for (NSDictionary *byType in [_promised allValues])
      for (id writer in [byType allValues]) {
         if (![writer isKindOfClass:[NSPasteboardItem class]])
            continue;
         for (NSString *t in [writer types]) {
            id provider = [writer _dataProviderForType:t];
            if (provider == nil || [told indexOfObjectIdenticalTo:provider] != NSNotFound)
               continue;
            [told addObject:provider];
         }
      }
   for (id provider in told)
      if ([provider respondsToSelector:@selector(pasteboardFinishedWithDataProvider:)])
         [provider pasteboardFinishedWithDataProvider:self];
}

-(NSInteger)clearContents {
   pb_name_t n;
   int32_t count = 0;
   if (!nameFits(_name, n) || PB_CALL(pb_clear(server, n, &count)) != KERN_SUCCESS)
      return 0;
   id previous = _owner;
   _owner = nil;
   _changeCount = count;
   [_declaredTypes removeAllObjects];
   [self _finishProviders];
   [_promised release];
   _promised = nil;
   if (previous != nil && [previous respondsToSelector:@selector(pasteboardChangedOwner:)])
      [previous pasteboardChangedOwner:self];
   [previous release];
   return count;
}

/* Types an item gives later, promised to the server with this process's
   port. */
-(void)_promiseTypes:(NSArray *)types item:(NSInteger)item {
   NSMutableData *kinds = [NSMutableData data];
   pb_name_t n;
   int32_t result = -1;

   for (NSString *t in types) {
      const char *c = [canonicalType(t) UTF8String];
      if (c != NULL && strlen(c) < sizeof(pb_name_t))
         [kinds appendBytes:c length:strlen(c) + 1];
   }
   mach_port_t port = providerPort();
   if ([kinds length] == 0 || !nameFits(_name, n) || port == MACH_PORT_NULL ||
       mach_port_insert_right(mach_task_self(), port, port, MACH_MSG_TYPE_MAKE_SEND) != KERN_SUCCESS)
      return;
   /* The send right goes with the message; not sent, it is still ours. */
   if (PB_CALL(pb_promise(server, n, (int32_t)_changeCount, (int32_t)item, (uint8_t *)[kinds bytes],
       (mach_msg_type_number_t)[kinds length], port, &result)) == MACH_SEND_INVALID_DEST)
      mach_port_deallocate(mach_task_self(), port);
}

/* The types of an owner that gives data later: the first item's. */
-(void)_promiseOwnerTypes:(NSArray *)types {
   if ([_owner respondsToSelector:@selector(pasteboard:provideDataForType:)])
      [self _promiseTypes:types item:0];
}

-(NSInteger)declareTypes:(NSArray *)types owner:(id)owner {
   NSInteger count = [self clearContents];
   _owner = [owner retain];
   for (NSString *t in types)
      if (![_declaredTypes containsObject:canonicalType(t)])
         [_declaredTypes addObject:canonicalType(t)];
   [self _promiseOwnerTypes:types];
   return count;
}

/* Writing without a clear of this process's own: onto what is there. */
-(void)_adoptChangeCount {
   if (![self _ownsCurrent])
      _changeCount = [self changeCount];
}

-(NSInteger)addTypes:(NSArray *)types owner:(id)owner {
   if (![self _declaredStillCurrent] && [_declaredTypes count] == 0)
      _changeCount = [self changeCount];
   if (owner != nil && owner != _owner) {
      [_owner release];
      _owner = [owner retain];
   }
   for (NSString *t in types)
      if (![_declaredTypes containsObject:canonicalType(t)])
         [_declaredTypes addObject:canonicalType(t)];
   if (owner != nil)
      [self _promiseOwnerTypes:types];
   return _changeCount;
}

/* Each item's types as the server holds them (identifiers), item by item. */
-(NSArray *)_serverItems {
   pb_name_t n;
   uint8_t *list = NULL;
   mach_msg_type_number_t len = 0;
   int32_t count = 0;
   NSMutableArray *items = [NSMutableArray array];

   if (!nameFits(_name, n) ||
       PB_CALL(pb_types(server, n, &list, &len, &count)) != KERN_SUCCESS)
      return items;
   NSMutableArray *types = [NSMutableArray array];
   for (size_t at = 0; at < len; ) {
      size_t l = strnlen((const char *)list + at, len - at);
      if (l == 0) {
         /* An item's end. */
         [items addObject:types];
         types = [NSMutableArray array];
      } else {
         NSString *t = [[NSString alloc] initWithBytes:list + at length:l
                                              encoding:NSUTF8StringEncoding];
         if (t != nil)
            [types addObject:t];
         [t release];
      }
      at += l + 1;
   }
   if (list != NULL)
      vm_deallocate(mach_task_self(), (vm_address_t)list, len);
   return items;
}

static BOOL anyItemHas(NSArray *items, NSString *type) {
   for (NSArray *types in items)
      if ([types containsObject:type])
         return YES;
   return NO;
}

/* The items' types, with the files of a list of paths (NSFilenamesPboardType,
   maybe promised) as items of their own first: a writer of such a list
   adds one public.file-url item per file (setData:forType:), so it is
   read once if no item has one yet. */
-(NSArray *)_itemTypes {
   NSArray *items = [self _serverItems];
   if ([items count] > 0 && [[items objectAtIndex:0] containsObject:NSFilenamesPboardType] &&
       !anyItemHas(items, NSPasteboardTypeFileURL)) {
      [self dataForType:NSFilenamesPboardType];
      items = [self _serverItems];
   }
   return items;
}

/* The types as identifiers: every item's, in the order they first appear,
   declared ones still ours, and the two names of files (a list of paths,
   file URLs) for each other. */
-(NSArray *)_canonicalTypes {
   NSArray *items = [self _serverItems];
   NSMutableArray *types = [NSMutableArray array];
   for (NSArray *itemTypes in items)
      for (NSString *t in itemTypes)
         if (![types containsObject:t])
            [types addObject:t];
   if ([self _declaredStillCurrent])
      for (NSString *t in _declaredTypes)
         if (![types containsObject:t])
            [types addObject:t];
   if ([types containsObject:NSPasteboardTypeFileURL] && ![types containsObject:NSFilenamesPboardType])
      [types addObject:NSFilenamesPboardType];
   if ([types containsObject:NSFilenamesPboardType] && ![types containsObject:NSPasteboardTypeFileURL])
      [types addObject:NSPasteboardTypeFileURL];
   return types;
}

-(NSArray *)types {
   NSMutableArray *result = [NSMutableArray array];
   for (NSString *t in [self _canonicalTypes]) {
      [result addObject:t];
      NSString *old = legacyNameOf(t);
      if (old != nil && ![result containsObject:old])
         [result addObject:old];
   }
   return result;
}

-(NSString *)availableTypeFromArray:(NSArray *)types {
   NSArray *have = [self _canonicalTypes];
   for (NSString *t in types)
      if ([have containsObject:canonicalType(t)])
         return t;
   return nil;
}

/* The type's data in the server, in an item or (item -1) in the first
   that has it; result: 0 there, 1 promised, -1 neither; found: the item. */
-(NSData *)_serverDataForType:(NSString *)type item:(NSInteger)item result:(int32_t *)out
   found:(NSInteger *)foundOut {
   pb_name_t n, k;
   uint8_t *bytes = NULL;
   mach_msg_type_number_t len = 0;
   int32_t result = -1, found = -1;

   if (out != NULL)
      *out = -1;
   if (foundOut != NULL)
      *foundOut = -1;
   if (!nameFits(_name, n) || !nameFits(canonicalType(type), k) ||
       PB_CALL(pb_get_data(server, n, (int32_t)item, k, &bytes, &len, &result, &found)) != KERN_SUCCESS)
      return nil;
   if (out != NULL)
      *out = result;
   if (foundOut != NULL)
      *foundOut = found;
   if (result != 0) {
      if (bytes != NULL)
         vm_deallocate(mach_task_self(), (vm_address_t)bytes, len);
      return nil;
   }
   NSData *data = [NSData dataWithBytes:bytes length:len];
   if (bytes != NULL)
      vm_deallocate(mach_task_self(), (vm_address_t)bytes, len);
   return data;
}

/* A type's data in an item, its provider asked if it is promised (in this
   process, or in the one that promised it). */
-(NSData *)_dataForType:(NSString *)type item:(NSInteger)item {
   int32_t result;
   NSInteger found;
   NSData *data = [self _serverDataForType:type item:item result:&result found:&found];

   if (data == nil && result == 1 && found >= 0 &&
       ([self _provideLocally:type item:found] || [self _askProviderForType:type item:found]))
      data = [self _serverDataForType:type item:found result:NULL found:NULL];
   return data;
}

/* Data for one item, if the pasteboard is still this process's. */
-(BOOL)_setData:(NSData *)data forType:(NSString *)type item:(NSInteger)item {
   pb_name_t n, k;
   int32_t result = -1;

   if (data == nil || !nameFits(_name, n) || !nameFits(canonicalType(type), k))
      return NO;
   if (PB_CALL(pb_set_data(server, n, (int32_t)_changeCount, (int32_t)item, k,
       (uint8_t *)(uintptr_t)[data bytes], (mach_msg_type_number_t)[data length], &result)) != KERN_SUCCESS)
      return NO;
   return result == 0;
}

/* A new item after the others: its index, or -1. */
-(NSInteger)_addItem {
   pb_name_t n;
   int32_t item = -1, result = -1;

   if (!nameFits(_name, n) ||
       PB_CALL(pb_add_item(server, n, (int32_t)_changeCount, &item, &result)) != KERN_SUCCESS ||
       result != 0)
      return -1;
   return item;
}

static NSData *dataOfValue(id value) {
   if ([value isKindOfClass:[NSData class]])
      return value;
   if ([value isKindOfClass:[NSString class]])
      return [value dataUsingEncoding:NSUTF8StringEncoding];
   if (value == nil)
      return nil;
   return [NSPropertyListSerialization dataWithPropertyList:value
      format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
}

-(BOOL)_writeValue:(id)value forType:(NSString *)type item:(NSInteger)item {
   return [self _setData:dataOfValue(value) forType:type item:item];
}

/* A type this process promised or declared for an item and has not
   written: its writer, item's data provider or owner gives it now. */
-(BOOL)_provideLocally:(NSString *)type item:(NSInteger)item {
   NSString *t = canonicalType(type);
   if (![self _ownsCurrent])
      return NO;
   id writer = [[[[_promised objectForKey:[NSNumber numberWithInteger:item]] objectForKey:t]
      retain] autorelease];
   NSPasteboard *previous = sProvidingPasteboard;
   NSInteger previousItem = sProvidingItem;
   BOOL given = NO;

   sProvidingPasteboard = self;
   sProvidingItem = item;
   if (writer != nil) {
      if ([writer isKindOfClass:[NSPasteboardItem class]]) {
         id provider = [writer _dataProviderForType:t];
         [provider pasteboard:self item:writer provideDataForType:t];
         /* Given to the item rather than to the pasteboard. */
         if ([self _serverDataForType:t item:item result:NULL found:NULL] == nil)
            [self _writeValue:[writer _storedValueForType:t] forType:t item:item];
      } else
         [self _writeValue:[writer pasteboardPropertyListForType:t] forType:t item:item];
      given = YES;
   } else if (item == 0 && _owner != nil && [_declaredTypes containsObject:t] &&
       [_owner respondsToSelector:@selector(pasteboard:provideDataForType:)]) {
      [_owner pasteboard:self provideDataForType:type];
      given = YES;
   }
   sProvidingPasteboard = previous;
   sProvidingItem = previousItem;
   return given;
}

/* A type another process promised for an item: asked of it, through its port. */
-(BOOL)_askProviderForType:(NSString *)type item:(NSInteger)item {
   pb_name_t n, k;
   mach_port_t port = MACH_PORT_NULL;
   int32_t count = 0, result = -1;

   if (!nameFits(_name, n) || !nameFits(canonicalType(type), k) ||
       PB_CALL(pb_provider(server, n, (int32_t)item, &port, &count)) != KERN_SUCCESS ||
       port == MACH_PORT_NULL)
      return NO;
   /* This process's own port: what it promised is no longer current. */
   if (port != sProviderPort &&
       pbp_provide(port, n, (int32_t)item, k, count, &result) != KERN_SUCCESS)
      result = -1;
   mach_port_deallocate(mach_task_self(), port);
   return result == 0;
}

/* A file the item's writer promises (kPasteboardTypeFileURLPromise). */
static NSString *const kPromisedFileURL = @"com.apple.pasteboard.promised-file-url";

/* Every item's file URL, as paths: the list NSFilenamesPboardType gives
   when no writer wrote one. */
-(NSArray *)_pathsOfFileURLItems {
   NSMutableArray *paths = [NSMutableArray array];
   NSArray *items = [self _serverItems];
   for (NSUInteger i = 0; i < [items count]; i++) {
      NSArray *types = [items objectAtIndex:i];
      if (![types containsObject:NSPasteboardTypeFileURL])
         continue;
      /* A promised file is written when its URL is asked for, where the
         drop says: asking for the list (Files does while the pointer
         moves) must not make the source write it. */
      NSData *data = [types containsObject:kPromisedFileURL]
         ? [self _serverDataForType:NSPasteboardTypeFileURL item:(NSInteger)i result:NULL found:NULL]
         : [self _dataForType:NSPasteboardTypeFileURL item:(NSInteger)i];
      NSString *s = data != nil ? [[[NSString alloc] initWithData:data
         encoding:NSUTF8StringEncoding] autorelease] : nil;
      NSURL *url = s != nil ? [NSURL URLWithString:s] : nil;
      if ([url isFileURL] && [url path] != nil)
         [paths addObject:[url path]];
   }
   return paths;
}

-(NSData *)dataForType:(NSString *)type {
   NSString *t = canonicalType(type);
   NSData *data = [self _dataForType:type item:-1];

   if (data != nil)
      return data;
   /* The two names of files, each from the other. */
   if ([t isEqualToString:NSFilenamesPboardType]) {
      NSArray *paths = [self _pathsOfFileURLItems];
      if ([paths count] > 0)
         data = dataOfValue(paths);
   } else if ([t isEqualToString:NSPasteboardTypeFileURL] &&
              [[self _serverItems] count] > 0 &&
              [[[self _serverItems] objectAtIndex:0] containsObject:NSFilenamesPboardType]) {
      id paths = [self propertyListForType:NSFilenamesPboardType];
      data = [self _dataForType:type item:-1];
      if (data == nil && [paths isKindOfClass:[NSArray class]] && [paths count] > 0 &&
          [[paths objectAtIndex:0] isKindOfClass:[NSString class]])
         data = dataOfValue([[NSURL fileURLWithPath:[paths objectAtIndex:0]] absoluteString]);
   }
   return data;
}

-(NSString *)stringForType:(NSString *)type {
   NSData *data = [self dataForType:type];
   if (data == nil)
      return nil;
   return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
}

-(id)propertyListForType:(NSString *)type {
   NSData *data = [self dataForType:type];
   if (data == nil)
      return nil;
   return [NSPropertyListSerialization propertyListWithData:data
      options:NSPropertyListImmutable format:NULL error:NULL];
}

/* A list of paths written as NSFilenamesPboardType: each file also a
   public.file-url item, the first in the item the list is in, the others
   in items after the last one. */
-(void)_addFileURLItemsForPaths:(NSData *)data item:(NSInteger)item {
   id paths = [NSPropertyListSerialization propertyListWithData:data
      options:NSPropertyListImmutable format:NULL error:NULL];
   if (![paths isKindOfClass:[NSArray class]])
      return;
   BOOL first = YES;
   for (id path in paths) {
      if (![path isKindOfClass:[NSString class]] || [path length] == 0)
         continue;
      NSString *url = [[NSURL fileURLWithPath:path] absoluteString];
      NSInteger at = first ? item : [self _addItem];
      if (at < 0)
         break;
      [self _writeValue:url forType:NSPasteboardTypeFileURL item:at];
      first = NO;
   }
}

/* The first item, or the one a data provider of this process is giving
   data for. */
-(BOOL)setData:(NSData *)data forType:(NSString *)type {
   NSInteger item = (sProvidingPasteboard == self) ? sProvidingItem : 0;
   if (![self _setData:data forType:type item:item])
      return NO;
   if ([canonicalType(type) isEqualToString:NSFilenamesPboardType])
      [self _addFileURLItemsForPaths:data item:item];
   return YES;
}

-(BOOL)setString:(NSString *)string forType:(NSString *)type {
   return [self setData:[string dataUsingEncoding:NSUTF8StringEncoding] forType:type];
}

-(BOOL)setPropertyList:(id)plist forType:(NSString *)type {
   NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist
      format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
   return [self setData:data forType:type];
}

/* ---- Objects (10.6 and later): one item each ---- */

/* Whether a writer gives this type only when it is read: an item's type
   with a data provider, or one the writer marks promised. */
static BOOL givenLater(id object, NSString *type, NSPasteboard *pasteboard) {
   if ([object isKindOfClass:[NSPasteboardItem class]])
      return [object _dataProviderForType:type] != nil && [object _storedValueForType:type] == nil;
   return [object respondsToSelector:@selector(writingOptionsForType:pasteboard:)] &&
      ([object writingOptionsForType:type pasteboard:pasteboard] & NSPasteboardWritingPromised);
}

/* An object as an item of its own, after those already there: its index,
   -1 when it gives no type or the item could not be added; *wrote says
   whether anything was written or promised. */
-(NSInteger)_writeObject:(id)object wrote:(BOOL *)wrote {
   if (![object respondsToSelector:@selector(writableTypesForPasteboard:)])
      return -1;
   NSArray *types = [object writableTypesForPasteboard:self];
   if ([types count] == 0)
      return -1;
   NSInteger item = [self _addItem];
   if (item < 0)
      return -1;
   if ([object isKindOfClass:[NSPasteboardItem class]])
      _NSPasteboardItemSetPlace(object, self, item, _changeCount);
   NSMutableArray *later = [NSMutableArray array];
   for (NSString *type in types) {
      if (givenLater(object, type, self)) {
         if (_promised == nil)
            _promised = [[NSMutableDictionary alloc] init];
         NSNumber *key = [NSNumber numberWithInteger:item];
         NSMutableDictionary *byType = [_promised objectForKey:key];
         if (byType == nil) {
            byType = [NSMutableDictionary dictionary];
            [_promised setObject:byType forKey:key];
         }
         [byType setObject:object forKey:canonicalType(type)];
         [later addObject:type];
         *wrote = YES;
         continue;
      }
      *wrote |= [self _writeValue:[object pasteboardPropertyListForType:type] forType:type item:item];
   }
   [self _promiseTypes:later item:item];
   return item;
}

/* For a drag's items: each writer's item, in order (-1 for one that gave
   nothing). */
-(NSArray *)_writeObjectsGivingIndexes:(NSArray *)objects {
   NSMutableArray *indexes = [NSMutableArray array];
   BOOL wrote = NO;

   [self _adoptChangeCount];
   for (id object in objects)
      [indexes addObject:[NSNumber numberWithInteger:[self _writeObject:object wrote:&wrote]]];
   return indexes;
}

/* Each object an item of its own, after those already there, in order. */
-(BOOL)writeObjects:(NSArray *)objects {
   BOOL wrote = NO;

   [self _adoptChangeCount];
   for (id object in objects)
      [self _writeObject:object wrote:&wrote];
   return wrote;
}

/* An item's value of a type, as a reading class wants it. */
-(id)_valueForType:(NSString *)type item:(NSInteger)item as:(NSPasteboardReadingOptions)how {
   NSData *data = [self _dataForType:type item:item];
   if (data == nil)
      return nil;
   if (how & NSPasteboardReadingAsString)
      return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
   if (how & NSPasteboardReadingAsPropertyList)
      return [NSPropertyListSerialization propertyListWithData:data
         options:NSPropertyListImmutable format:NULL error:NULL];
   return data;
}

static BOOL readsItems(Class c) {
   return c == [NSPasteboardItem class] || [c isSubclassOfClass:[NSPasteboardItem class]];
}

/* An item read as one of the classes, the first that can (in the array's
   order, each by its readable types in its order), or nil. The URL
   options keep or drop what NSURL reads. */
-(id)_readItem:(NSInteger)item types:(NSArray *)have classes:(NSArray *)classArray
   options:(NSDictionary *)options changeCount:(NSInteger)changeCount {
   for (Class c in classArray) {
      if (readsItems(c))
         return _NSPasteboardItemReadFrom(self, item, have, changeCount);
      if (![c respondsToSelector:@selector(readableTypesForPasteboard:)])
         continue;
      for (NSString *type in [c readableTypesForPasteboard:self]) {
         if (![have containsObject:canonicalType(type)])
            continue;
         NSPasteboardReadingOptions how = NSPasteboardReadingAsData;
         if ([c respondsToSelector:@selector(readingOptionsForType:pasteboard:)])
            how = [c readingOptionsForType:type pasteboard:self];
         id value = [self _valueForType:type item:item as:how];
         id object = nil;
         if (value == nil)
            continue;
         if (how & NSPasteboardReadingAsKeyedArchive) {
            /* Unarchived, not made by the class. */
            id archived = [value isKindOfClass:[NSData class]] ?
               [NSKeyedUnarchiver unarchiveObjectWithData:value] : nil;
            object = [archived isKindOfClass:c] ? archived : nil;
         } else if ([c instancesRespondToSelector:@selector(initWithPasteboardPropertyList:ofType:)])
            object = [[[c alloc] initWithPasteboardPropertyList:value ofType:type] autorelease];
         if (object == nil)
            continue;
         if (!passesURLOptions(object, options))
            break;   /* not this class: the next one may read the item */
         return object;
      }
   }
   return nil;
}

-(NSArray *)readObjectsForClasses:(NSArray *)classArray options:(NSDictionary *)options {
   NSMutableArray *objects = [NSMutableArray array];
   NSInteger changeCount = [self changeCount];
   NSArray *items = [self _itemTypes];

   for (NSUInteger i = 0; i < [items count]; i++) {
      id object = [self _readItem:(NSInteger)i types:[items objectAtIndex:i] classes:classArray
         options:options changeCount:changeCount];
      if (object != nil)
         [objects addObject:object];
   }
   return [objects count] > 0 ? objects : nil;
}

/* An item's types, a list of paths taken as file URLs too: what can be
   read from it without asking a provider for the list. */
static NSArray *readableItemTypes(NSArray *types) {
   if ([types containsObject:NSFilenamesPboardType] && ![types containsObject:NSPasteboardTypeFileURL])
      return [types arrayByAddingObject:NSPasteboardTypeFileURL];
   return types;
}

/* Without reading, but for the URL options, which need the URL. */
-(BOOL)canReadObjectForClasses:(NSArray *)classArray options:(NSDictionary *)options {
   NSArray *items = [self _serverItems];
   for (NSUInteger i = 0; i < [items count]; i++) {
      NSArray *have = readableItemTypes([items objectAtIndex:i]);
      for (Class c in classArray) {
         if (readsItems(c))
            return YES;
         if (![c respondsToSelector:@selector(readableTypesForPasteboard:)])
            continue;
         for (NSString *type in [c readableTypesForPasteboard:self]) {
            if (![have containsObject:canonicalType(type)])
               continue;
            if ([options count] > 0 && [c isSubclassOfClass:[NSURL class]]) {
               NSArray *read = [self _itemTypes];
               if (i < [read count] && [self _readItem:(NSInteger)i types:[read objectAtIndex:i]
                     classes:[NSArray arrayWithObject:c] options:options changeCount:0] != nil)
                  return YES;
               break;
            }
            return YES;
         }
      }
   }
   return NO;
}

/* Whether an item has one of these types, or one that conforms to one
   (by the type identifiers' conformance). */
-(BOOL)canReadItemWithDataConformingToTypes:(NSArray *)types {
   for (NSArray *itemTypes in [self _serverItems])
      for (NSString *have in readableItemTypes(itemTypes))
         for (NSString *want in types) {
            NSString *w = canonicalType(want);
            if ([have isEqualToString:w] || UTTypeConformsTo((CFStringRef)have, (CFStringRef)w))
               return YES;
         }
   /* A list of paths the declared types promise, or the like. */
   for (NSString *have in [self types])
      for (NSString *want in types)
         if ([have isEqualToString:want])
            return YES;
   return NO;
}

@end

@implementation NSPasteboard (NSPasteboardItems)

/* One item per server item, with its types as written (the older aliases
   that -types adds are not an item's); each reads its data when asked. */
-(NSArray *)pasteboardItems {
   NSMutableArray *result = [NSMutableArray array];
   NSInteger changeCount = [self changeCount];
   NSArray *items = [self _itemTypes];

   for (NSUInteger i = 0; i < [items count]; i++)
      [result addObject:_NSPasteboardItemReadFrom(self, (NSInteger)i, [items objectAtIndex:i],
         changeCount)];
   /* Types declared and not written yet: the first item's. */
   if ([result count] == 0 && [self _declaredStillCurrent])
      [result addObject:_NSPasteboardItemReadFrom(self, 0, [[_declaredTypes copy] autorelease],
         changeCount)];
   return result;
}

-(NSUInteger)indexOfPasteboardItem:(NSPasteboardItem *)pasteboardItem {
   NSInteger index = _NSPasteboardItemIndexOn(pasteboardItem, self);
   return index >= 0 ? (NSUInteger)index : NSNotFound;
}

@end

/* ---- Foundation's classes on the pasteboard ---- */

@implementation NSString (NSPasteboardSupport)

-(NSArray *)writableTypesForPasteboard:(NSPasteboard *)pasteboard {
   return [NSArray arrayWithObject:NSPasteboardTypeString];
}

-(id)pasteboardPropertyListForType:(NSString *)type {
   return [canonicalType(type) isEqualToString:NSPasteboardTypeString] ? self : nil;
}

+(NSArray *)readableTypesForPasteboard:(NSPasteboard *)pasteboard {
   return [NSArray arrayWithObjects:NSPasteboardTypeString, NSPasteboardTypeURL,
      NSPasteboardTypeFileURL, nil];
}

+(NSPasteboardReadingOptions)readingOptionsForType:(NSString *)type pasteboard:(NSPasteboard *)pasteboard {
   return NSPasteboardReadingAsString;
}

-(id)initWithPasteboardPropertyList:(id)propertyList ofType:(NSString *)type {
   if (![propertyList isKindOfClass:[NSString class]]) {
      [self release];
      return nil;
   }
   return [self initWithString:propertyList];
}

@end

@implementation NSURL (NSPasteboardSupport)

-(NSArray *)writableTypesForPasteboard:(NSPasteboard *)pasteboard {
   if ([self isFileURL])
      return [NSArray arrayWithObjects:NSPasteboardTypeFileURL, NSPasteboardTypeURL,
         NSPasteboardTypeString, nil];
   return [NSArray arrayWithObjects:NSPasteboardTypeURL, NSPasteboardTypeString, nil];
}

-(id)pasteboardPropertyListForType:(NSString *)type {
   NSString *t = canonicalType(type);
   if ([t isEqualToString:NSPasteboardTypeString] && [self isFileURL])
      return [self path];
   if ([t isEqualToString:NSPasteboardTypeURL] || [t isEqualToString:NSPasteboardTypeFileURL] ||
       [t isEqualToString:NSPasteboardTypeString])
      return [self absoluteString];
   return nil;
}

+(NSArray *)readableTypesForPasteboard:(NSPasteboard *)pasteboard {
   return [NSArray arrayWithObjects:NSPasteboardTypeFileURL, NSPasteboardTypeURL, nil];
}

+(NSPasteboardReadingOptions)readingOptionsForType:(NSString *)type pasteboard:(NSPasteboard *)pasteboard {
   return NSPasteboardReadingAsString;
}

-(id)initWithPasteboardPropertyList:(id)propertyList ofType:(NSString *)type {
   if (![propertyList isKindOfClass:[NSString class]]) {
      [self release];
      return nil;
   }
   return [self initWithString:propertyList];
}

+(NSURL *)URLFromPasteboard:(NSPasteboard *)pasteboard {
   NSArray *urls = [pasteboard readObjectsForClasses:[NSArray arrayWithObject:self] options:nil];
   return [urls count] > 0 ? [urls objectAtIndex:0] : nil;
}

-(void)writeToPasteboard:(NSPasteboard *)pasteboard {
   [pasteboard writeObjects:[NSArray arrayWithObject:self]];
}

@end

/* ---- What another process asks of this one ---- */

kern_return_t pbps_provide(mach_port_t provider, pb_name_t name, int32_t item, pb_name_t kind,
    int32_t count, int32_t *result) {
   NSString *pasteboardName = [NSString stringWithUTF8String:name];
   NSString *type = [NSString stringWithUTF8String:kind];
   NSPasteboard *pasteboard = nil;

   *result = -1;
   sLastProvided = CFAbsoluteTimeGetCurrent();
   if (pasteboardName != nil)
      @synchronized([NSPasteboard class]) {
         pasteboard = [[[sPasteboards objectForKey:pasteboardName] retain] autorelease];
      }
   if (pasteboard != nil && type != nil && item >= 0 && [pasteboard _ownChangeCount] == count &&
       [pasteboard _provideLocally:type item:item] &&
       [pasteboard _serverDataForType:type item:item result:NULL found:NULL] != nil)
      *result = 0;
   sLastProvided = CFAbsoluteTimeGetCurrent();
   return KERN_SUCCESS;
}
