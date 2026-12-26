/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#include <limits.h>
#import <CoreServices/CoreServices.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSRunningApplication.h>
#import "NSRunningApplication_private.h"
#import <AppKit/NSImage.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSCell.h>
#include <notify.h>
#include <spawn.h>
#include <crt_externs.h>
#include <dispatch/dispatch.h>
#include <unistd.h>
#include <LaunchServices/LaunchServices.h>
#include <DiskArbitration/DiskArbitration.h>
#include <sys/mount.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "../../CoreServices/launchservicesd/DefaultAppRequest.h"
#include <dispatch/dispatch.h>

NSString * const NSWorkspaceWillPowerOffNotification=@"NSWorkspaceWillPowerOffNotification";
NSString * const NSWorkspaceDidLaunchApplicationNotification=@"NSWorkspaceDidLaunchApplicationNotification";
NSString * const NSWorkspaceDidTerminateApplicationNotification=@"NSWorkspaceDidTerminateApplicationNotification";
NSString * const NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification=@"NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification";
NSString * const NSWorkspaceDidActivateApplicationNotification=@"NSWorkspaceDidActivateApplicationNotification";
NSString * const NSWorkspaceDidDeactivateApplicationNotification=@"NSWorkspaceDidDeactivateApplicationNotification";
NSString * const NSWorkspaceDidHideApplicationNotification=@"NSWorkspaceDidHideApplicationNotification";
NSString * const NSWorkspaceDidUnhideApplicationNotification=@"NSWorkspaceDidUnhideApplicationNotification";
NSString * const NSWorkspaceApplicationKey=@"NSWorkspaceApplicationKey";

NSString * const NSWorkspaceRecycleOperation=@"NSWorkspaceRecycleOperation";

NSString * const NSWorkspaceDesktopImageScalingKey=@"NSWorkspaceDesktopImageScalingKey";
NSString * const NSWorkspaceDesktopImageAllowClippingKey=@"NSWorkspaceDesktopImageAllowClippingKey";
NSString * const NSWorkspaceDesktopImageFillColorKey=@"NSWorkspaceDesktopImageFillColorKey";


NSString * const NSWorkspaceWillUnmountNotification=@"NSWorkspaceWillUnmountNotification";
NSString * const NSWorkspaceDidMountNotification=@"NSWorkspaceDidMountNotification";
NSString * const NSWorkspaceDidUnmountNotification=@"NSWorkspaceDidUnmountNotification";
NSString * const NSWorkspaceDidRenameVolumeNotification=@"NSWorkspaceDidRenameVolumeNotification";
NSString * const NSWorkspaceVolumeLocalizedNameKey=@"NSWorkspaceVolumeLocalizedNameKey";
NSString * const NSWorkspaceVolumeURLKey=@"NSWorkspaceVolumeURLKey";
NSString * const NSWorkspaceVolumeOldLocalizedNameKey=@"NSWorkspaceVolumeOldLocalizedNameKey";
NSString * const NSWorkspaceVolumeOldURLKey=@"NSWorkspaceVolumeOldURLKey";
NSString * const NSWorkspaceDidWakeNotification=@"NSWorkspaceDidWakeNotification";
NSString * const NSWorkspaceWillSleepNotification=@"NSWorkspaceWillSleepNotification";
NSString * const NSWorkspaceScreensDidSleepNotification=@"NSWorkspaceScreensDidSleepNotification";
NSString * const NSWorkspaceScreensDidWakeNotification=@"NSWorkspaceScreensDidWakeNotification";
NSString * const NSWorkspaceSessionDidBecomeActiveNotification=@"NSWorkspaceSessionDidBecomeActiveNotification";
NSString * const NSWorkspaceSessionDidResignActiveNotification=@"NSWorkspaceSessionDidResignActiveNotification";
NSString * const NSWorkspaceDidChangeFileLabelsNotification=@"NSWorkspaceDidChangeFileLabelsNotification";
NSString * const NSWorkspaceActiveSpaceDidChangeNotification=@"NSWorkspaceActiveSpaceDidChangeNotification";
NSString * const NSWorkspaceDidPerformFileOperationNotification=@"NSWorkspaceDidPerformFileOperationNotification";

NSWorkspaceLaunchConfigurationKey const NSWorkspaceLaunchConfigurationAppleEvent=@"NSWorkspaceLaunchConfigurationAppleEvent";
NSWorkspaceLaunchConfigurationKey const NSWorkspaceLaunchConfigurationArguments=@"NSWorkspaceLaunchConfigurationArguments";
NSWorkspaceLaunchConfigurationKey const NSWorkspaceLaunchConfigurationEnvironment=@"NSWorkspaceLaunchConfigurationEnvironment";
NSWorkspaceLaunchConfigurationKey const NSWorkspaceLaunchConfigurationArchitecture=@"NSWorkspaceLaunchConfigurationArchitecture";

@implementation NSWorkspaceOpenConfiguration

+(instancetype)configuration {
   return [[[self alloc] init] autorelease];
}

-init {
   _promptsUserIfNeeded=YES;
   _addsToRecentItems=YES;
   _activates=YES;
   _allowsRunningApplicationSubstitution=YES;
   return self;
}

-(void)dealloc {
   [_arguments release];
   [_environment release];
   [_appleEvent release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   NSWorkspaceOpenConfiguration *copy=[[[self class] allocWithZone:zone] init];

   copy->_promptsUserIfNeeded=_promptsUserIfNeeded;
   copy->_addsToRecentItems=_addsToRecentItems;
   copy->_activates=_activates;
   copy->_hides=_hides;
   copy->_hidesOthers=_hidesOthers;
   copy->_forPrinting=_forPrinting;
   copy->_createsNewApplicationInstance=_createsNewApplicationInstance;
   copy->_allowsRunningApplicationSubstitution=_allowsRunningApplicationSubstitution;
   copy->_requiresUniversalLinks=_requiresUniversalLinks;
   copy->_arguments=[_arguments copy];
   copy->_environment=[_environment copy];
   copy->_appleEvent=[_appleEvent retain];
   copy->_architecture=_architecture;
   return copy;
}

-(BOOL)promptsUserIfNeeded { return _promptsUserIfNeeded; }
-(void)setPromptsUserIfNeeded:(BOOL)flag { _promptsUserIfNeeded=flag; }
-(BOOL)addsToRecentItems { return _addsToRecentItems; }
-(void)setAddsToRecentItems:(BOOL)flag { _addsToRecentItems=flag; }
-(BOOL)activates { return _activates; }
-(void)setActivates:(BOOL)flag { _activates=flag; }
-(BOOL)hides { return _hides; }
-(void)setHides:(BOOL)flag { _hides=flag; }
-(BOOL)hidesOthers { return _hidesOthers; }
-(void)setHidesOthers:(BOOL)flag { _hidesOthers=flag; }
-(BOOL)isForPrinting { return _forPrinting; }
-(void)setForPrinting:(BOOL)flag { _forPrinting=flag; }
-(BOOL)createsNewApplicationInstance { return _createsNewApplicationInstance; }
-(void)setCreatesNewApplicationInstance:(BOOL)flag { _createsNewApplicationInstance=flag; }
-(BOOL)allowsRunningApplicationSubstitution { return _allowsRunningApplicationSubstitution; }
-(void)setAllowsRunningApplicationSubstitution:(BOOL)flag { _allowsRunningApplicationSubstitution=flag; }
-(BOOL)requiresUniversalLinks { return _requiresUniversalLinks; }
-(void)setRequiresUniversalLinks:(BOOL)flag { _requiresUniversalLinks=flag; }
-(NSArray *)arguments { return _arguments; }
-(void)setArguments:(NSArray *)arguments { arguments=[arguments copy]; [_arguments release]; _arguments=arguments; }
-(NSDictionary *)environment { return _environment; }
-(void)setEnvironment:(NSDictionary *)environment { environment=[environment copy]; [_environment release]; _environment=environment; }
-(id)appleEvent { return _appleEvent; }
-(void)setAppleEvent:(id)event { event=[event retain]; [_appleEvent release]; _appleEvent=event; }
-(int)architecture { return _architecture; }
-(void)setArchitecture:(int)value { _architecture=value; }

@end

@implementation NSWorkspace

/* One per process: its notification center gets the session's notices
 * whichever thread asks for it. */
+(NSWorkspace *)sharedWorkspace {
   static NSWorkspace *shared;
   static dispatch_once_t once;

   dispatch_once(&once, ^{
      shared=[NSWorkspace new];
   });
   return shared;
}

/* Volumes mounted, unmounted or renamed, from DiskArbitration on the
   main run loop, as notifications of the workspace's center. */
static void volumePosted(NSString *name,NSDictionary *info){
   [[[NSWorkspace sharedWorkspace] notificationCenter] postNotificationName:name object:[NSWorkspace sharedWorkspace] userInfo:info];
}

static NSDictionary *volumeInfo(NSURL *url,NSString *name){
   NSMutableDictionary *info=[NSMutableDictionary dictionary];

   if(url!=nil){
    [info setObject:url forKey:NSWorkspaceVolumeURLKey];
    [info setObject:[url path] forKey:@"NSDevicePath"];
   }
   if(name!=nil)
    [info setObject:name forKey:NSWorkspaceVolumeLocalizedNameKey];
   return info;
}

static NSMutableDictionary *volumesByDisk(void){
   static NSMutableDictionary *volumes;

   if(volumes==nil)
    volumes=[[NSMutableDictionary alloc] init];
   return volumes;
}

static void diskChanged(DADiskRef disk,CFArrayRef keys,void *context){
   NSDictionary *description=[(NSDictionary *)DADiskCopyDescription(disk) autorelease];
   NSString     *bsd=[NSString stringWithUTF8String:DADiskGetBSDName(disk)?:""];
   NSURL        *url=[description objectForKey:(NSString *)kDADiskDescriptionVolumePathKey];
   NSString     *name=[description objectForKey:(NSString *)kDADiskDescriptionVolumeNameKey];
   /* Kept while posted: removing it from the table would free it. */
   NSDictionary *old=[[[volumesByDisk() objectForKey:bsd] retain] autorelease];

   if(url!=nil && old==nil){
    [volumesByDisk() setObject:volumeInfo(url,name) forKey:bsd];
    volumePosted(NSWorkspaceDidMountNotification,volumeInfo(url,name));
   }
   else if(url==nil && old!=nil){
    [volumesByDisk() removeObjectForKey:bsd];
    volumePosted(NSWorkspaceDidUnmountNotification,old);
   }
   else if(url!=nil && old!=nil && (![url isEqual:[old objectForKey:NSWorkspaceVolumeURLKey]] || (name!=nil && ![name isEqual:[old objectForKey:NSWorkspaceVolumeLocalizedNameKey]]))){
    NSMutableDictionary *info=[[volumeInfo(url,name) mutableCopy] autorelease];

    [info setObject:[old objectForKey:NSWorkspaceVolumeURLKey] forKey:NSWorkspaceVolumeOldURLKey];
    if([old objectForKey:NSWorkspaceVolumeLocalizedNameKey]!=nil)
     [info setObject:[old objectForKey:NSWorkspaceVolumeLocalizedNameKey] forKey:NSWorkspaceVolumeOldLocalizedNameKey];
    [volumesByDisk() setObject:volumeInfo(url,name) forKey:bsd];
    volumePosted(NSWorkspaceDidRenameVolumeNotification,info);
   }
}

static void diskAppeared(DADiskRef disk,void *context){
   NSDictionary *description=[(NSDictionary *)DADiskCopyDescription(disk) autorelease];
   NSURL        *url=[description objectForKey:(NSString *)kDADiskDescriptionVolumePathKey];

   /* Volumes there when the process starts are known, not announced. */
   if(url!=nil)
    [volumesByDisk() setObject:volumeInfo(url,[description objectForKey:(NSString *)kDADiskDescriptionVolumeNameKey])
       forKey:[NSString stringWithUTF8String:DADiskGetBSDName(disk)?:""]];
}

static void diskDisappeared(DADiskRef disk,void *context){
   NSString     *bsd=[NSString stringWithUTF8String:DADiskGetBSDName(disk)?:""];
   NSDictionary *old=[[[volumesByDisk() objectForKey:bsd] retain] autorelease];

   if(old!=nil){
    [volumesByDisk() removeObjectForKey:bsd];
    volumePosted(NSWorkspaceDidUnmountNotification,old);
   }
}

-init {
   _notificationCenter=[[NSNotificationCenter alloc] init];
   return self;
}

/* DiskArbitration is asked about volumes once something asks for the
   center (that is, may observe it). */
-(void)_watchVolumes {
   static dispatch_once_t once;

   dispatch_once(&once,^{
      dispatch_async(dispatch_get_main_queue(),^{
         DASessionRef session=DASessionCreate(kCFAllocatorDefault);

         if(session==NULL)
          return;
         DARegisterDiskAppearedCallback(session,NULL,diskAppeared,NULL);
         DARegisterDiskDisappearedCallback(session,NULL,diskDisappeared,NULL);
         DARegisterDiskDescriptionChangedCallback(session,NULL,kDADiskDescriptionWatchVolumePath,diskChanged,NULL);
         DARegisterDiskDescriptionChangedCallback(session,NULL,kDADiskDescriptionWatchVolumeName,diskChanged,NULL);
         DASessionScheduleWithRunLoop(session,CFRunLoopGetMain(),kCFRunLoopCommonModes);
      });
   });
}

-(NSNotificationCenter *)notificationCenter {
   [self _watchVolumes];
   return _notificationCenter;
}

/* An application's icon: CFBundleIconFile in its Resources, tried as
 * named and with the image types NSImage reads. Others get the generic
 * application icon (applications) or nil. */
static NSImage *bundleIcon(NSString *path) {
   /* Read from the disk each time, not through NSBundle, which keeps one
      bundle a path for the process: an app seen while it was being copied
      (no Resources yet) kept the generic icon in Files for good. */
   NSString *contents=[path stringByAppendingPathComponent:@"Contents"];
   NSDictionary *info=[NSDictionary dictionaryWithContentsOfFile:[contents stringByAppendingPathComponent:@"Info.plist"]];
   NSString *resources=[contents stringByAppendingPathComponent:@"Resources"];

   if(info==nil){
      NSBundle *bundle=[NSBundle bundleWithPath:path];
      info=[bundle infoDictionary];
      resources=[bundle resourcePath];
   }
   NSString *name=[info objectForKey:@"CFBundleIconFile"];

   if(![name isKindOfClass:[NSString class]] || [name length]==0)
      return nil;
   // Minkar: the name is often given without its .icns.
   NSArray *candidates=[NSArray arrayWithObjects:name,
      [[name stringByDeletingPathExtension] stringByAppendingPathExtension:@"icns"],
      [[name stringByDeletingPathExtension] stringByAppendingPathExtension:@"png"],
      [[name stringByDeletingPathExtension] stringByAppendingPathExtension:@"tiff"],nil];

   for(NSString *candidate in candidates) {
      NSString *file=[resources stringByAppendingPathComponent:candidate];
      if([[NSFileManager defaultManager] fileExistsAtPath:file]) {
         NSImage *image=[[NSImage alloc] initWithContentsOfFile:file];
         if(image!=nil)
            return [image autorelease];
      }
   }
   return nil;
}

/* An icon of the system's set (/System/Library/Icons). */
static NSImage *systemIcon(NSString *relative) {
   extern NSString *_NSSystemIconPath(NSString *relative);
   NSString *path=_NSSystemIconPath(relative);

   return [[[NSImage alloc] initWithContentsOfFile:path] autorelease];
}

static NSImage *mimeIcon(NSString *name);

/* A file's icon by its name, whatever its extension: README.md, ChangeLog. */
static NSString *namedFileIcon(NSString *name) {
   NSString *stem=[[name stringByDeletingPathExtension] uppercaseString];
   NSString *ext=[[name pathExtension] lowercaseString];

   if([ext length]>0 && ![ext isEqualToString:@"txt"] && ![ext isEqualToString:@"md"])
    return nil;
   if([stem isEqualToString:@"README"] || [stem isEqualToString:@"READ ME"] || [stem isEqualToString:@"READ-ME"])
    return @"text-x-readme";
   if([stem isEqualToString:@"CHANGELOG"] || [stem isEqualToString:@"CHANGES"] || [stem isEqualToString:@"NEWS"])
    return @"text-x-changelog";
   if([stem isEqualToString:@"COPYING"] || [stem isEqualToString:@"LICENSE"] || [stem isEqualToString:@"LICENCE"])
    return @"text-x-copying";
   if([stem isEqualToString:@"AUTHORS"] || [stem isEqualToString:@"CREDITS"] || [stem isEqualToString:@"CONTRIBUTORS"])
    return @"text-x-authors";
   if([stem isEqualToString:@"INSTALL"])
    return @"text-x-install";
   if([stem isEqualToString:@"MAKEFILE"] || [stem isEqualToString:@"GNUMAKEFILE"])
    return @"text-x-makefile";
   return nil;
}

/* An app's own icon; the startup disk's for "/"; a folder's; a file's
   for its type (never nil, as on the reference platform). */
-(NSImage *)iconForFile:(NSString *)path {
   BOOL isDirectory=NO;

   if([[path pathExtension] isEqualToString:@"app"]) {
      NSImage *icon=bundleIcon(path);
      return icon!=nil ? icon : [NSImage imageNamed:@"NSApplicationIcon"];
   }
   if([[path stringByStandardizingPath] isEqualToString:@"/"]) {
      NSImage *icon=systemIcon(@"devices/drive-harddisk.png");
      if(icon!=nil)
         return icon;
   }
   if([[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDirectory] && isDirectory) {
      NSImage *icon=[NSImage imageNamed:@"NSFolder"];
      if(icon!=nil)
         return icon;
   }
   /* Files known by their names (README, ChangeLog, COPYING...), as the
      theme draws them. */
   NSString *icon=namedFileIcon([path lastPathComponent]);
   if(icon!=nil){
    NSImage *image=mimeIcon(icon);
    if(image!=nil)
     return image;
   }
   return [self iconForFileType:[path pathExtension]];
}

-(NSImage *)iconForFiles:(NSArray *)array {
   NSInvalidAbstractInvocation();
   return 0;
}

/* A file type's icon (type: an extension or a type identifier), from the
   system's set (/System/Library/Icons/mimetypes, named by MIME type, "/"
   written "-"): the type's own MIME types first, then the kind it
   conforms to; the generic document for the rest. It used to raise. */
static NSImage *mimeIcon(NSString *name) {
   static NSMutableDictionary *cache;
   static NSMutableSet *missing;

   if(cache==nil){
    cache=[[NSMutableDictionary alloc] init];
    missing=[[NSMutableSet alloc] init];
   }
   NSImage *icon=[cache objectForKey:name];
   if(icon==nil && ![missing containsObject:name]){
    icon=systemIcon([NSString stringWithFormat:@"mimetypes/%@.png",name]);
    if(icon!=nil)
     [cache setObject:icon forKey:name];
    else
     [missing addObject:name];
   }
   /* A copy: callers set its size. */
   return [[icon copy] autorelease];
}

/* A content type's icon: its identifier's, as iconForFileType: finds it.
   UniformTypeIdentifiers is not linked: the type answers -identifier. */
-(NSImage *)iconForContentType:(UTType *)contentType {
   return [self iconForFileType:[(id)contentType identifier]];
}

-(NSImage *)iconForFileType:(NSString *)type {
   /* Kinds, most particular first: a type conforming to one takes its icon. */
   static const char *const kinds[][2]={
      { "com.apple.disk-image", "application-x-cd-image" },
      { "public.iso-image", "application-x-cd-image" },
      { "public.zip-archive", "application-zip" },
      { "public.archive", "application-x-archive" },
      { "com.apple.installer-package-archive", "package-x-generic" },
      { "com.adobe.pdf", "x-office-document" },
      { "public.rtf", "text-rtf" },
      { "org.openxmlformats.spreadsheetml.sheet", "x-office-spreadsheet" },
      { "com.microsoft.excel.xls", "x-office-spreadsheet" },
      { "org.oasis-open.opendocument.spreadsheet", "x-office-spreadsheet" },
      { "public.comma-separated-values-text", "x-office-spreadsheet" },
      { "org.openxmlformats.presentationml.presentation", "x-office-presentation" },
      { "com.microsoft.powerpoint.ppt", "x-office-presentation" },
      { "org.oasis-open.opendocument.presentation", "x-office-presentation" },
      { "org.openxmlformats.wordprocessingml.document", "x-office-document" },
      { "com.microsoft.word.doc", "x-office-document" },
      { "org.oasis-open.opendocument.text", "x-office-document" },
      { "public.image", "image-x-generic" },
      { "public.audio", "audio-x-generic" },
      { "public.movie", "video-x-generic" },
      { "public.font", "font-x-generic" },
      { "public.xml", "application-xml" },
      { "com.apple.property-list", "application-xml" },
      { "public.html", "text-html" },
      { "public.script", "text-x-script" },
      { "public.source-code", "text-x-source" },
      { "public.plain-text", "text-plain" },
      { "public.text", "text-x-generic" },
      { "public.unix-executable", "application-x-executable" },
   };
   NSString *uti=nil;
   NSImage  *icon=nil;

   if([type rangeOfString:@"."].location!=NSNotFound && [type rangeOfString:@"/"].location==NSNotFound &&
      UTTypeIsDeclared((CFStringRef)type))
    uti=type;
   else {
    NSString *extension=[[type pathExtension] length] ? [type pathExtension] : type;
    if([extension length]>0)
     uti=[(NSString *)UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension,
             (CFStringRef)[extension lowercaseString],NULL) autorelease];
   }
   if(uti!=nil && ![uti hasPrefix:@"dyn."]){
    NSArray *mimes=[(NSArray *)UTTypeCopyAllTagsWithClass((CFStringRef)uti,kUTTagClassMIMEType) autorelease];
    for(NSString *mime in mimes)
     if((icon=mimeIcon([mime stringByReplacingOccurrencesOfString:@"/" withString:@"-"]))!=nil)
      return icon;
    for(size_t i=0;i<sizeof(kinds)/sizeof(kinds[0]);i++)
     if(UTTypeConformsTo((CFStringRef)uti,(CFStringRef)[NSString stringWithUTF8String:kinds[i][0]]))
      if((icon=mimeIcon([NSString stringWithUTF8String:kinds[i][1]]))!=nil)
       return icon;
   }
   /* A type the system does not know: the theme's "unknown"; a file with
      no extension, a plain document. */
   if((uti==nil && [type length]>0) || [uti hasPrefix:@"dyn."])
    icon=mimeIcon(@"unknown");
   if(icon==nil)
    icon=mimeIcon(@"text-x-generic");
   return icon!=nil ? icon : [NSImage imageNamed:@"NSApplicationIcon"];
}

-(NSString *)localizedDescriptionForType:(NSString *)type {
   return [(NSString *)UTTypeCopyDescription((CFStringRef)type) autorelease];
}

-(BOOL)filenameExtension:(NSString *)extension isValidForType:(NSString *)type {
   NSArray *extensions=[(NSArray *)UTTypeCopyAllTagsWithClass((CFStringRef)type,kUTTagClassFilenameExtension) autorelease];

   for(NSString *candidate in extensions)
    if([candidate caseInsensitiveCompare:extension]==NSOrderedSame)
     return YES;
   return NO;
}

-(NSString *)preferredFilenameExtensionForType:(NSString *)type {
   return [(NSString *)UTTypeCopyPreferredTagWithClass((CFStringRef)type,kUTTagClassFilenameExtension) autorelease];
}

-(BOOL)type:(NSString *)type conformsToType:(NSString *)conformsToType {
   return type!=nil && conformsToType!=nil && UTTypeConformsTo((CFStringRef)type,(CFStringRef)conformsToType);
}

/* The file's type: a folder, an application or a package by what it is,
   others by their extension. */
-(NSString *)typeOfFile:(NSString *)path error:(NSError **)error {
   BOOL isDirectory=NO;

   if(![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDirectory]){
    if(error!=NULL)
     *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadNoSuchFileError
                            userInfo:[NSDictionary dictionaryWithObject:path forKey:NSFilePathErrorKey]];
    return nil;
   }
   NSString *extension=[path pathExtension];

   if(isDirectory && [extension length]==0)
    return @"public.folder";
   if(isDirectory && [extension caseInsensitiveCompare:@"app"]==NSOrderedSame)
    return @"com.apple.application-bundle";
   NSString *type=[(NSString *)UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension,(CFStringRef)extension,
      isDirectory?CFSTR("public.directory"):CFSTR("public.data")) autorelease];
   return (type!=nil)?type:(isDirectory?@"public.directory":@"public.data");
}

-(BOOL)openFile:(NSString *)path {
   return [self openURL:[NSURL fileURLWithPath:path]];
}

/* CF objects for LaunchServices: Foundation's are not CF ones here (the
 * bridge goes from CF to Objective-C only). */
static CFURLRef copyCFURL(NSURL *url) {
   const char *path=[[url path] fileSystemRepresentation];

   if(![url isFileURL] || path==NULL)
      return NULL;
   return CFURLCreateFromFileSystemRepresentation(NULL,(const UInt8 *)path,strlen(path),url.hasDirectoryPath);
}

/* Any URL, for LaunchServices' questions about who opens it: a file URL as
   copyCFURL makes it, any other from its absolute string. */
static CFURLRef copyCFURLAnyScheme(NSURL *url) {
   if([url isFileURL])
      return copyCFURL(url);
   NSString *string=[url absoluteString];
   return string ? CFURLCreateWithString(NULL,(CFStringRef)string,NULL) : NULL;
}

static CFArrayRef copyCFURLs(NSArray *urls) {
   CFMutableArrayRef list=CFArrayCreateMutable(NULL,[urls count],&kCFTypeArrayCallBacks);

   for(NSURL *url in urls) {
      CFURLRef cf=copyCFURL(url);
      if(cf!=NULL) {
         CFArrayAppendValue(list,cf);
         CFRelease(cf);
      }
   }
   return list;
}

/* Opening goes through LaunchServices: each item's application, which
 * gets it on its session port (application:openURLs: and the like). */
-(BOOL)openFile:(NSString *)path withApplication:(NSString *)application {
   if(application==nil)
      return [self openFile:path];
   NSString *app=[self pathForApplication:application];
   if(app==nil || path==nil)
      return NO;
   CFArrayRef items=copyCFURLs([NSArray arrayWithObject:[NSURL fileURLWithPath:path]]);
   CFURLRef appURL=copyCFURL([NSURL fileURLWithPath:app]);
   LSLaunchURLSpec spec={ appURL, items, NULL, kLSLaunchDefaults, NULL };
   OSStatus status=LSOpenFromURLSpec(&spec, NULL);
   CFRelease(items);
   if(appURL!=NULL)
      CFRelease(appURL);
   return status==noErr;
}

-(BOOL)openTempFile:(NSString *)path {
   NSInvalidAbstractInvocation();
   return 0;
}

-(BOOL)openFile:(NSString *)path fromImage:(NSImage *)image at:(NSPoint)point inView:(NSView *)view {
   NSInvalidAbstractInvocation();
   return 0;
}

-(BOOL)openFile:(NSString *)path withApplication:(NSString *)application andDeactivate:(BOOL)deactivate {
   return [self openFile:path withApplication:application];
}

-(BOOL)openURL:(NSURL *)url {
   CFURLRef cf=url ? copyCFURL(url) : NULL;	/* other schemes: with URL handlers */

   if(cf==NULL)
      return NO;
   OSStatus status=LSOpenCFURLRef(cf, NULL);
   CFRelease(cf);
   return status==noErr;
}

/* The file manager shows the file selected (the folder alone with no file). */
-(BOOL)selectFile:(NSString *)path inFileViewerRootedAtPath:(NSString *)rootedAtPath {
   NSString *item=[path length] ? path : rootedAtPath;

   if([item length]==0)
      return NO;
   CFArrayRef items=copyCFURLs([NSArray arrayWithObject:[NSURL fileURLWithPath:item]]);
   OSStatus status=LSRevealInFiles(items);
   CFRelease(items);
   return status==noErr;
}

-(void)activateFileViewerSelectingURLs:(NSArray *)fileURLs {
   if([fileURLs count]>0) {
      CFArrayRef items=copyCFURLs(fileURLs);
      LSRevealInFiles(items);
      CFRelease(items);
   }
}

/* An application's file URL from LaunchServices', which it releases. */
static NSURL *applicationURLFromCF(CFURLRef app) {
   NSURL *result=nil;
   char path[1024];
   if(app!=NULL && CFURLGetFileSystemRepresentation(app,true,(UInt8 *)path,sizeof(path)))
      result=[NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
   if(app!=NULL)
      CFRelease(app);
   return result;
}

-(NSURL *)URLForApplicationToOpenURL:(NSURL *)url {
   if(url==nil)
      return nil;
   CFURLRef cf=copyCFURLAnyScheme(url);
   CFURLRef app=cf ? LSCopyDefaultApplicationURLForURL(cf, kLSRolesAll, NULL) : NULL;
   if(cf!=NULL)
      CFRelease(cf);
   return applicationURLFromCF(app);
}

/* API 21. The content type's identifier, as iconForContentType: takes it:
   UniformTypeIdentifiers is not linked. */
-(NSURL *)URLForApplicationToOpenContentType:(UTType *)contentType {
   NSString *identifier=[(id)contentType identifier];
   if(identifier==nil)
      return nil;
   CFStringRef type=CFStringCreateWithCString(NULL,[identifier UTF8String],kCFStringEncodingUTF8);
   CFURLRef app=type ? LSCopyDefaultApplicationURLForContentType(type, kLSRolesAll, NULL) : NULL;
   if(type!=NULL)
      CFRelease(type);
   return applicationURLFromCF(app);
}

/* Minkar: every application that opens the URL, best first, as
   LaunchServices finds them (a file by its kind, any other URL by its
   scheme), the user's own choice and so the default one
   (URLForApplicationToOpenURL:) first; empty when none does. */
-(NSArray *)URLsForApplicationsToOpenURL:(NSURL *)url {
   NSMutableArray *result=[NSMutableArray array];

   if(url==nil)
      return result;
   CFURLRef cf=copyCFURLAnyScheme(url);
   CFArrayRef apps=cf ? LSCopyApplicationURLsForURL(cf, kLSRolesAll) : NULL;
   if(cf!=NULL)
      CFRelease(cf);
   for(CFIndex i=0; apps!=NULL && i<CFArrayGetCount(apps); i++){
      NSURL *app=applicationURLFromCF((CFURLRef)CFRetain(CFArrayGetValueAtIndex(apps,i)));
      if(app!=nil && ![result containsObject:app])
         [result addObject:app];
   }
   if(apps!=NULL)
      CFRelease(apps);
   return result;
}

-(NSArray *)URLsForApplicationsToOpenContentType:(UTType *)contentType {
   NSUnimplementedMethod();
   return [NSArray array];
}

/* Every application LaunchServices knows with that bundle identifier, the
   one URLForApplicationWithBundleIdentifier: gives first; empty for none. */
-(NSArray *)URLsForApplicationsWithBundleIdentifier:(NSString *)bundleIdentifier {
   NSMutableArray *result=[NSMutableArray array];
   CFStringRef     identifier;
   CFArrayRef      apps;

   if(bundleIdentifier==nil)
      return result;
   identifier=CFStringCreateWithCString(NULL,[bundleIdentifier UTF8String],kCFStringEncodingUTF8);
   apps=identifier ? LSCopyApplicationURLsForBundleIdentifier(identifier, NULL) : NULL;
   for(CFIndex i=0; apps!=NULL && i<CFArrayGetCount(apps); i++){
      char path[PATH_MAX];

      if(CFURLGetFileSystemRepresentation(CFArrayGetValueAtIndex(apps,i),true,(UInt8 *)path,sizeof(path))){
         NSURL *app=[NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];

         if(![result containsObject:app])
            [result addObject:app];
      }
   }
   if(apps!=NULL)
      CFRelease(apps);
   if(identifier!=NULL)
      CFRelease(identifier);
   return result;
}

/* A completion handler called on a global queue, as the documentation
   lets it be (an arbitrary queue), with error, which it retains. */
static void completeLater(void (^completionHandler)(NSError *),NSError *error) {
   void (^handler)(NSError *)=[completionHandler copy];

   if(handler==NULL)
      return;
   [error retain];
   dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
      NSAutoreleasePool *pool=[NSAutoreleasePool new];

      handler(error);
      [error release];
      [handler release];
      [pool release];
   });
}

static NSError *unsupportedError(void) {
   return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
}

/* The web schemes and web pages: the system asks the user first, in the
   Default Application Agent's window, not the app's
   (CoreServices/launchservicesd/DefaultAppRequest.h); the agent makes the
   change when the user agrees. The app learns only the outcome: declined
   or unanswered is NSUserCancelledError, as is no agent to ask. */
static void askUserForDefault(const char *kind,NSString *value,NSURL *applicationURL,void (^completionHandler)(NSError *error)) {
   NSString *path=[[applicationURL URLByStandardizingPath] path];
   void (^handler)(NSError *)=[completionHandler copy];
   NSString *valueCopy=[value copy];

   dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
      NSAutoreleasePool *pool=[NSAutoreleasePool new];
      xpc_pipe_t pipe=xpc_pipe_create(kDefaultAppAgentService,0);
      int64_t status=kDefaultAppDeclined;

      if(pipe!=NULL && path!=nil){
       xpc_object_t request=xpc_dictionary_create(NULL,NULL,0),reply=NULL;

       xpc_dictionary_set_string(request,"kind",kind);
       xpc_dictionary_set_string(request,"value",[valueCopy UTF8String]);
       xpc_dictionary_set_string(request,"app",[path fileSystemRepresentation]);
       if(xpc_pipe_routine(pipe,request,&reply)==0 && reply!=NULL){
        status=xpc_dictionary_get_int64(reply,"status");
        xpc_release(reply);
       }
       xpc_release(request);
      }
      if(pipe!=NULL)
       xpc_release(pipe);
      else
       NSLog(@"NSWorkspace: the default application for %@ is not changed: there is no agent to ask the user",valueCopy);

      NSError *error=nil;
      switch(status){
       case kDefaultAppChanged:
        /* The agent wrote LaunchServices' preferences
           (LaunchServices/LSHandlerStore.h, org.minkar.LaunchServices);
           this process reads them again, so
           LSCopyDefaultHandlerForURLScheme answers the new choice here too. */
        CFPreferencesAppSynchronize(CFSTR("org.minkar.LaunchServices"));
        break;
       case kDefaultAppInvalid:
        error=[NSError errorWithDomain:NSOSStatusErrorDomain code:kLSApplicationNotFoundErr userInfo:nil];
        break;
       case kDefaultAppFailed:
        error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
        break;
       default:
        error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil];
        break;
      }
      if(handler!=nil)
       handler(error);
      [handler release];
      [valueCopy release];
      [pool release];
   });
}

/* API 21. LaunchServices keeps the user's choice by bundle identifier.
   For the web schemes the user is asked first (askUserForDefault, above),
   as the documentation says the system does. */
-(void)setDefaultApplicationAtURL:(NSURL *)applicationURL toOpenURLsWithScheme:(NSString *)urlScheme completionHandler:(void (^)(NSError *error))completionHandler {
   NSString *identifier=applicationURL ? [[NSBundle bundleWithURL:applicationURL] bundleIdentifier] : nil;
   NSString *scheme=[urlScheme lowercaseString];
   OSStatus status;

   if(identifier==nil || [scheme length]==0)
    status=kLSApplicationNotFoundErr;
   else if([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
    askUserForDefault("scheme",scheme,applicationURL,completionHandler);
    return;
   }
   else {
    CFStringRef cfScheme=CFStringCreateWithCString(NULL,[scheme UTF8String],kCFStringEncodingUTF8);
    CFStringRef cfIdentifier=CFStringCreateWithCString(NULL,[identifier UTF8String],kCFStringEncodingUTF8);

    status=(cfScheme && cfIdentifier) ? LSSetDefaultHandlerForURLScheme(cfScheme,cfIdentifier) : kLSApplicationNotFoundErr;
    if(cfScheme!=NULL)
     CFRelease(cfScheme);
    if(cfIdentifier!=NULL)
     CFRelease(cfIdentifier);
   }
   completeLater(completionHandler,status==noErr ? nil : [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil]);
}

/* API 21. The user's own choice for a type, kept by LaunchServices as for a
   scheme (above), for the user who asks. Not every type may be changed:
   executables and applications open as themselves, so the change is refused;
   and for HTML, the web browser's own type, the user is asked first, as
   for the web schemes. */
static void setDefaultApplicationForType(NSURL *applicationURL,NSString *type,void (^completionHandler)(NSError *error)) {
   NSString *identifier=applicationURL ? [[NSBundle bundleWithURL:applicationURL] bundleIdentifier] : nil;
   OSStatus status;

   if(identifier==nil || [type length]==0)
    status=kLSApplicationNotFoundErr;
   else if(UTTypeConformsTo((CFStringRef)type,kUTTypeExecutable) || UTTypeConformsTo((CFStringRef)type,kUTTypeApplication)) {
    completeLater(completionHandler,unsupportedError());
    return;
   }
   else if(UTTypeConformsTo((CFStringRef)type,kUTTypeHTML)) {
    askUserForDefault("type",type,applicationURL,completionHandler);
    return;
   }
   else {
    CFStringRef cfType=CFStringCreateWithCString(NULL,[type UTF8String],kCFStringEncodingUTF8);
    CFStringRef cfIdentifier=CFStringCreateWithCString(NULL,[identifier UTF8String],kCFStringEncodingUTF8);

    status=(cfType && cfIdentifier) ? LSSetDefaultRoleHandlerForContentType(cfType,kLSRolesAll,cfIdentifier) : kLSApplicationNotFoundErr;
    if(cfType!=NULL)
     CFRelease(cfType);
    if(cfIdentifier!=NULL)
     CFRelease(cfIdentifier);
   }
   completeLater(completionHandler,status==noErr ? nil : [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil]);
}

-(void)setDefaultApplicationAtURL:(NSURL *)applicationURL toOpenContentType:(UTType *)contentType completionHandler:(void (^)(NSError *error))completionHandler {
   setDefaultApplicationForType(applicationURL,[(id)contentType identifier],completionHandler);
}

/* The type of the file, as typeOfFile:error: tells it. */
-(void)setDefaultApplicationAtURL:(NSURL *)applicationURL toOpenContentTypeOfFileAtURL:(NSURL *)url completionHandler:(void (^)(NSError *error))completionHandler {
   NSError  *error=nil;
   NSString *type=[url isFileURL]?[self typeOfFile:[url path] error:&error]:nil;

   if(type==nil){
    completeLater(completionHandler,(error!=nil)?error:[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadNoSuchFileError userInfo:nil]);
    return;
   }
   setDefaultApplicationForType(applicationURL,type,completionHandler);
}

-(void)setDefaultApplicationAtURL:(NSURL *)applicationURL toOpenFileAtURL:(NSURL *)url completionHandler:(void (^)(NSError *error))completionHandler {
   NSUnimplementedMethod();
   completeLater(completionHandler,unsupportedError());
}

-(NSURL *)URLForApplicationWithBundleIdentifier:(NSString *)bundleIdentifier {
   if(bundleIdentifier==nil)
      return nil;
   CFStringRef id=CFStringCreateWithCString(NULL,[bundleIdentifier UTF8String],kCFStringEncodingUTF8);
   CFArrayRef apps=id ? LSCopyApplicationURLsForBundleIdentifier(id, NULL) : NULL;
   NSURL *app=nil;
   if(apps!=NULL && CFArrayGetCount(apps)>0) {
      char path[1024];
      if(CFURLGetFileSystemRepresentation(CFArrayGetValueAtIndex(apps,0),true,(UInt8 *)path,sizeof(path)))
         app=[NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
   }
   if(apps!=NULL)
      CFRelease(apps);
   if(id!=NULL)
      CFRelease(id);
   return app;
}

-(void)slideImage:(NSImage *)image from:(NSPoint)from to:(NSPoint)to {
   NSInvalidAbstractInvocation();
}

-(BOOL)performFileOperation:(NSString *)operation source:(NSString *)source destination:(NSString *)destination files:(NSArray *)files tag:(NSInteger *)tag {
   NSInvalidAbstractInvocation();
   return 0;
}

-(BOOL)getFileSystemInfoForPath:(NSString *)path isRemovable:(BOOL *)isRemovable isWritable:(BOOL *)isWritable isUnmountable:(BOOL *)isUnmountable description:(NSString **)description type:(NSString **)type {
   NSInvalidAbstractInvocation();
   return 0;
}

-(BOOL)getInfoForFile:(NSString *)path application:(NSString **)application type:(NSString **)type {
   NSInvalidAbstractInvocation();
   return 0;
}

-(void)checkForRemovableMedia {
   NSInvalidAbstractInvocation();
}

-(NSArray *)mountNewRemovableMedia {
   NSInvalidAbstractInvocation();
   return 0;
}

/* The local file systems mounted now (getmntinfo), the root first. */
-(NSArray *)mountedLocalVolumePaths {
   struct statfs *mounts=NULL;
   int            count=getmntinfo(&mounts,MNT_NOWAIT);
   NSMutableArray *paths=[NSMutableArray array];

   for(int i=0;i<count;i++)
    if((mounts[i].f_flags&MNT_LOCAL) && !(mounts[i].f_flags&MNT_DONTBROWSE))
     [paths addObject:[NSString stringWithUTF8String:mounts[i].f_mntonname]];
   return paths;
}

/* Those on removable or ejectable media, as DiskArbitration describes
   their disks (disk images included). */
-(NSArray *)mountedRemovableMedia {
   NSMutableArray *paths=[NSMutableArray array];
   DASessionRef    session=DASessionCreate(NULL);

   if(session==NULL)
    return paths;
   for(NSString *path in [self mountedLocalVolumePaths]){
    NSURL     *url=[NSURL fileURLWithPath:path isDirectory:YES];
    DADiskRef  disk=DADiskCreateFromVolumePath(NULL,session,(CFURLRef)url);
    NSDictionary *description=(disk!=NULL)?[(NSDictionary *)DADiskCopyDescription(disk) autorelease]:nil;

    if([[description objectForKey:(NSString *)kDADiskDescriptionMediaRemovableKey] boolValue] ||
       [[description objectForKey:(NSString *)kDADiskDescriptionMediaEjectableKey] boolValue])
     [paths addObject:path];
    if(disk!=NULL)
     CFRelease(disk);
   }
   CFRelease(session);
   return paths;
}

typedef struct {
   dispatch_semaphore_t done;
   DADissenterRef       dissenter;
} NSWorkspaceDAWait;

static void daOperationDone(DADiskRef disk,DADissenterRef dissenter,void *context){
   NSWorkspaceDAWait *wait=context;

   wait->dissenter=(dissenter!=NULL)?(DADissenterRef)CFRetain(dissenter):NULL;
   dispatch_semaphore_signal(wait->done);
}

/* The volume's whole disk unmounted (all its volumes), then ejected, as
   the Eject command does; waits for DiskArbitration's answers. */
-(BOOL)unmountAndEjectDeviceAtURL:(NSURL *)url error:(NSError **)error {
   DASessionRef      session=DASessionCreate(NULL);
   dispatch_queue_t  queue=dispatch_queue_create("org.minkar.workspace.eject",NULL);
   DADiskRef         disk=(session!=NULL)?DADiskCreateFromVolumePath(NULL,session,(CFURLRef)url):NULL;
   DADiskRef         whole=(disk!=NULL)?DADiskCopyWholeDisk(disk):NULL;
   NSWorkspaceDAWait wait={ dispatch_semaphore_create(0), NULL };
   int               status=0;

   if(session!=NULL)
    DASessionSetDispatchQueue(session,queue);
   if(whole==NULL)
    status=ENOENT;
   else {
    DADiskUnmount(whole,kDADiskUnmountOptionWhole,daOperationDone,&wait);
    if(dispatch_semaphore_wait(wait.done,dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC))!=0)
     status=ETIMEDOUT;
    else if(wait.dissenter!=NULL)
     status=DADissenterGetStatus(wait.dissenter)==kDAReturnBusy?EBUSY:EIO;
    if(wait.dissenter!=NULL){
     CFRelease(wait.dissenter);
     wait.dissenter=NULL;
    }
    if(status==0){
     DADiskEject(whole,kDADiskEjectOptionDefault,daOperationDone,&wait);
     /* A disk with nothing to eject (a fixed one, an image) refuses:
        unmounted is what was asked for. */
     dispatch_semaphore_wait(wait.done,dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC));
     if(wait.dissenter!=NULL)
      CFRelease(wait.dissenter);
    }
   }
   if(whole!=NULL)
    CFRelease(whole);
   if(disk!=NULL)
    CFRelease(disk);
   if(session!=NULL){
    DASessionSetDispatchQueue(session,NULL);
    CFRelease(session);
   }
   dispatch_release(queue);
   dispatch_release(wait.done);
   if(status!=0 && error!=NULL)
    *error=[NSError errorWithDomain:NSPOSIXErrorDomain code:status userInfo:nil];
   return status==0;
}

-(BOOL)unmountAndEjectDeviceAtPath:(NSString *)path {
   return [self unmountAndEjectDeviceAtURL:[NSURL fileURLWithPath:path isDirectory:YES] error:NULL];
}

-(BOOL)fileSystemChanged {
   NSInvalidAbstractInvocation();
   return 0;
}

-(BOOL)userDefaultsChanged {
   NSInvalidAbstractInvocation();
   return 0;
}

-(void)noteFileSystemChanged {
   NSInvalidAbstractInvocation();
}

-(void)noteFileSystemChanged:(NSString *)path {
   NSInvalidAbstractInvocation();
}

-(void)noteUserDefaultsChanged {
   NSInvalidAbstractInvocation();
}

/* A directory shown as one file: its type a package (an app, a bundle,
   an installer package, rich text with pictures...), as LaunchServices
   knows them, or one of the extensions packages have. It raised. */
-(BOOL)isFilePackageAtPath:(NSString *)path {
   static NSSet *packages;
   BOOL isDirectory=NO;
   NSString *extension=[[path pathExtension] lowercaseString];

   if(packages==nil)
    packages=[[NSSet alloc] initWithObjects:@"app",@"bundle",@"plugin",@"kext",@"pkg",@"mpkg",@"rtfd",
                 @"component",@"qlgenerator",@"saver",@"prefpane",@"xpc",@"appex",@"systemextension",
                 @"wdgt",@"mdimporter",@"xcodeproj",@"xcworkspace",@"playground",@"photoslibrary",
                 @"menu",@"colorpicker",@"service",@"dsym",nil];
   if(path==nil || ![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDirectory] || !isDirectory)
    return NO;
   if([extension length]==0)
    return NO;
   if([packages containsObject:extension])
    return YES;
   CFStringRef uti=UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension,(CFStringRef)extension,kUTTypeDirectory);
   BOOL package=(uti!=NULL && UTTypeConformsTo(uti,CFSTR("com.apple.package")));
   if(uti!=NULL)
    CFRelease(uti);
   return package;
}

-(NSString *)absolutePathForAppBundleWithIdentifier:(NSString *)identifier {
   return [[self URLForApplicationWithBundleIdentifier:identifier] path];
}

-(NSString *)fullPathForApplication:(NSString *)application {
   return [self pathForApplication:application];
}

-(NSString *)pathForApplication:(NSString *)application {
   NSFileManager *fm=[NSFileManager defaultManager];
   NSString *name=[application lastPathComponent];

   if([application isAbsolutePath])
      return [fm fileExistsAtPath:application] ? application : nil;
   if(![[name pathExtension] isEqualToString:@"app"])
      name=[name stringByAppendingPathExtension:@"app"];

   NSArray *dirs=[NSArray arrayWithObjects:[@"~/Applications" stringByExpandingTildeInPath],
      @"/Applications",@"/Applications/Utilities",@"/System/Applications",
      @"/System/Applications/Utilities",@"/System/Library/CoreServices",nil];

   for(NSString *dir in dirs) {
      NSString *candidate=[dir stringByAppendingPathComponent:name];
      if([fm fileExistsAtPath:candidate])
         return candidate;
   }
   return nil;
}

/*
 * Desktop pictures: in the domain org.minkar.desktop, key "screens", one
 * entry per display (its NSScreenNumber) with the picture's URL and the
 * options; notify(3) posts org.minkar.desktop.changed, and the Dock, which
 * draws the desktop, follows. The fill color is kept as calibrated RGBA.
 */
#define kDesktopDomain CFSTR("org.minkar.desktop")

static NSString *screenKey(NSScreen *screen) {
   NSNumber *number=[[screen deviceDescription] objectForKey:@"NSScreenNumber"];

   return number ? [number stringValue] : @"0";
}

static NSDictionary *desktopEntries(void) {
   CFPreferencesAppSynchronize(kDesktopDomain);
   id screens=[(id)CFPreferencesCopyAppValue(CFSTR("screens"),kDesktopDomain) autorelease];

   return [screens isKindOfClass:[NSDictionary class]] ? screens : [NSDictionary dictionary];
}

-(BOOL)setDesktopImageURL:(NSURL *)url forScreen:(NSScreen *)screen options:(NSDictionary *)options error:(NSError **)error {
   if(url==nil || ![url isFileURL] || screen==nil ||
      ![[NSFileManager defaultManager] fileExistsAtPath:[url path]]) {
      if(error!=NULL)
         *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError
            userInfo:url ? [NSDictionary dictionaryWithObject:url forKey:NSURLErrorKey] : nil];
      return NO;
   }

   NSMutableDictionary *entry=[NSMutableDictionary dictionaryWithObject:[url absoluteString] forKey:@"url"];
   NSNumber *scaling=[options objectForKey:NSWorkspaceDesktopImageScalingKey];
   NSNumber *clipping=[options objectForKey:NSWorkspaceDesktopImageAllowClippingKey];
   NSColor *color=[[options objectForKey:NSWorkspaceDesktopImageFillColorKey]
      colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];

   if(scaling!=nil)
      [entry setObject:scaling forKey:@"scaling"];
   if(clipping!=nil)
      [entry setObject:clipping forKey:@"clipping"];
   if(color!=nil) {
      CGFloat r,g,b,a;
      [color getRed:&r green:&g blue:&b alpha:&a];
      [entry setObject:[NSArray arrayWithObjects:[NSNumber numberWithDouble:r],
         [NSNumber numberWithDouble:g],[NSNumber numberWithDouble:b],
         [NSNumber numberWithDouble:a],nil] forKey:@"color"];
      /* The color itself too, in its own space, so it reads back the
         same, as the reference keeps it. */
      NSData *archived=[NSKeyedArchiver archivedDataWithRootObject:[options objectForKey:NSWorkspaceDesktopImageFillColorKey]];
      if(archived!=nil)
         [entry setObject:archived forKey:@"colorData"];
   }

   NSMutableDictionary *screens=[[desktopEntries() mutableCopy] autorelease];
   [screens setObject:entry forKey:screenKey(screen)];
   CFPreferencesSetAppValue(CFSTR("screens"),(CFPropertyListRef)screens,kDesktopDomain);
   if(!CFPreferencesAppSynchronize(kDesktopDomain)) {
      if(error!=NULL)
         *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
      return NO;
   }
   notify_post("org.minkar.desktop.changed");
   return YES;
}

-(NSURL *)desktopImageURLForScreen:(NSScreen *)screen {
   NSString *string=[[desktopEntries() objectForKey:screenKey(screen)] objectForKey:@"url"];

   return [string isKindOfClass:[NSString class]] ? [NSURL URLWithString:string] : nil;
}

-(NSDictionary *)desktopImageOptionsForScreen:(NSScreen *)screen {
   NSDictionary *entry=[desktopEntries() objectForKey:screenKey(screen)];
   NSMutableDictionary *result=[NSMutableDictionary dictionary];
   NSArray *rgba=[entry objectForKey:@"color"];

   [result setObject:[entry objectForKey:@"scaling"] ? [entry objectForKey:@"scaling"] :
      [NSNumber numberWithInteger:NSImageScaleProportionallyUpOrDown] forKey:NSWorkspaceDesktopImageScalingKey];
   [result setObject:[entry objectForKey:@"clipping"] ? [entry objectForKey:@"clipping"] :
      [NSNumber numberWithBool:YES] forKey:NSWorkspaceDesktopImageAllowClippingKey];
   NSData *archived=[entry objectForKey:@"colorData"];
   NSColor *kept=[archived isKindOfClass:[NSData class]]?[NSKeyedUnarchiver unarchiveObjectWithData:archived]:nil;

   if([kept isKindOfClass:[NSColor class]])
      [result setObject:kept forKey:NSWorkspaceDesktopImageFillColorKey];
   else if([rgba isKindOfClass:[NSArray class]] && [rgba count]==4)
      [result setObject:[NSColor colorWithSRGBRed:[[rgba objectAtIndex:0] doubleValue]
         green:[[rgba objectAtIndex:1] doubleValue] blue:[[rgba objectAtIndex:2] doubleValue]
         alpha:[[rgba objectAtIndex:3] doubleValue]] forKey:NSWorkspaceDesktopImageFillColorKey];
   return result;
}

-(NSArray *)runningApplications {
   return [NSRunningApplication _runningApplications];
}

-(NSRunningApplication *)frontmostApplication {
   for(NSRunningApplication *app in [self runningApplications])
      if([app isActive])
         return app;
   return nil;
}

/* The dictionaries from before NSRunningApplication. */
static NSDictionary *applicationDictionary(NSRunningApplication *app) {
   NSMutableDictionary *result=[NSMutableDictionary dictionary];
   NSURL *url=[app bundleURL] ? [app bundleURL] : [app executableURL];

   [result setObject:[NSNumber numberWithInt:[app processIdentifier]]
      forKey:@"NSApplicationProcessIdentifier"];
   if([app localizedName]!=nil)
      [result setObject:[app localizedName] forKey:@"NSApplicationName"];
   if([app bundleIdentifier]!=nil)
      [result setObject:[app bundleIdentifier] forKey:@"NSApplicationBundleIdentifier"];
   if(url!=nil)
      [result setObject:[url path] forKey:@"NSApplicationPath"];
   return result;
}

-(NSArray *)launchedApplications {
   NSMutableArray *result=[NSMutableArray array];

   for(NSRunningApplication *app in [self runningApplications])
      if([app activationPolicy]==NSApplicationActivationPolicyRegular)
         [result addObject:applicationDictionary(app)];
   return result;
}

-(BOOL)launchApplication:(NSString *)application {
   NSString *path=[self pathForApplication:application];

   return path!=nil && [self openFile:path];
}

-(BOOL)launchApplication:(NSString *)application showIcon:(BOOL)showIcon autolaunch:(BOOL)autolaunch {
   return [self launchApplication:application];
}

/* The application at url once it runs: a launch may take a moment to
   register it. */
static NSRunningApplication *runningApplicationAtURL(NSURL *url,BOOL wait){
   NSString *identifier=[[NSBundle bundleWithURL:url] bundleIdentifier];
   int       tries=wait?40:1;

   while(tries-->0){
    for(NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications])
     if((identifier!=nil && [[app bundleIdentifier] isEqualToString:identifier]) ||
        [[[app bundleURL] URLByStandardizingPath] isEqual:[url URLByStandardizingPath]])
      return app;
    if(tries>0)
     usleep(50000);
   }
   return nil;
}

-(NSRunningApplication *)openURLs:(NSArray *)urls withApplicationAtURL:(NSURL *)applicationURL options:(NSWorkspaceLaunchOptions)options configuration:(NSDictionary *)configuration error:(NSError **)error {
   LSLaunchFlags flags=kLSLaunchDefaults;
   CFArrayRef    items=([urls count]>0)?copyCFURLs(urls):NULL;
   CFURLRef      appURL=(applicationURL!=nil)?copyCFURL(applicationURL):NULL;
   NSArray      *arguments=[configuration objectForKey:NSWorkspaceLaunchConfigurationArguments];
   OSStatus      status;

   if(options&NSWorkspaceLaunchAndHide) flags|=kLSLaunchAndHide;
   if(options&NSWorkspaceLaunchAndHideOthers) flags|=kLSLaunchAndHideOthers;
   if(options&NSWorkspaceLaunchNewInstance) flags|=kLSLaunchNewInstance;
   if(options&NSWorkspaceLaunchWithoutActivation) flags|=kLSLaunchDontSwitch;
   if(options&NSWorkspaceLaunchWithoutAddingToRecents) flags|=kLSLaunchDontAddToRecents;
   if(options&NSWorkspaceLaunchAndPrint) flags|=kLSLaunchAndPrint;
   if(options&NSWorkspaceLaunchAsync) flags|=kLSLaunchAsync;

   LSLaunchURLSpec spec={ appURL, items, NULL, flags, NULL };

   status=LSOpenFromURLSpecWithArguments(&spec,(CFArrayRef)arguments,NULL);
   if(items!=NULL)
    CFRelease(items);
   if(appURL!=NULL)
    CFRelease(appURL);
   if(status!=noErr){
    if(error!=NULL)
     *error=[NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:[NSDictionary dictionaryWithObject:
        (applicationURL!=nil)?(id)applicationURL:(id)[urls firstObject] forKey:NSURLErrorKey]];
    return nil;
   }
   if(applicationURL==nil && [urls count]>0)
    applicationURL=[self URLForApplicationToOpenURL:[urls objectAtIndex:0]];
   return (applicationURL!=nil)?runningApplicationAtURL(applicationURL,YES):nil;
}

-(NSRunningApplication *)launchApplicationAtURL:(NSURL *)url options:(NSWorkspaceLaunchOptions)options configuration:(NSDictionary *)configuration error:(NSError **)error {
   return [self openURLs:[NSArray array] withApplicationAtURL:url options:options configuration:configuration error:error];
}

-(NSRunningApplication *)openURL:(NSURL *)url options:(NSWorkspaceLaunchOptions)options configuration:(NSDictionary *)configuration error:(NSError **)error {
   if([url isFileURL] && [[[url path] pathExtension] isEqualToString:@"app"])
    return [self launchApplicationAtURL:url options:options configuration:configuration error:error];
   return [self openURLs:[NSArray arrayWithObject:url] withApplicationAtURL:[self URLForApplicationToOpenURL:url] options:options configuration:configuration error:error];
}

-(BOOL)launchAppWithBundleIdentifier:(NSString *)bundleIdentifier options:(NSWorkspaceLaunchOptions)options additionalEventParamDescriptor:(id)descriptor launchIdentifier:(NSNumber **)identifier {
   NSURL *url=[self URLForApplicationWithBundleIdentifier:bundleIdentifier];
   NSRunningApplication *app=(url!=nil)?[self launchApplicationAtURL:url options:options configuration:[NSDictionary dictionary] error:NULL]:nil;

   if(identifier!=NULL)
    *identifier=(app!=nil)?[NSNumber numberWithInt:[app processIdentifier]]:nil;
   return app!=nil;
}

static NSWorkspaceLaunchOptions launchOptionsOfConfiguration(NSWorkspaceOpenConfiguration *configuration){
   NSWorkspaceLaunchOptions options=NSWorkspaceLaunchAsync;

   if(![configuration activates]) options|=NSWorkspaceLaunchWithoutActivation;
   if([configuration hides]) options|=NSWorkspaceLaunchAndHide;
   if([configuration hidesOthers]) options|=NSWorkspaceLaunchAndHideOthers;
   if([configuration createsNewApplicationInstance]) options|=NSWorkspaceLaunchNewInstance;
   if(![configuration addsToRecentItems]) options|=NSWorkspaceLaunchWithoutAddingToRecents;
   if([configuration isForPrinting]) options|=NSWorkspaceLaunchAndPrint;
   return options;
}

static NSDictionary *launchConfigurationOfConfiguration(NSWorkspaceOpenConfiguration *configuration){
   NSMutableDictionary *result=[NSMutableDictionary dictionary];

   if([configuration arguments]!=nil)
    [result setObject:[configuration arguments] forKey:NSWorkspaceLaunchConfigurationArguments];
   if([configuration environment]!=nil)
    [result setObject:[configuration environment] forKey:NSWorkspaceLaunchConfigurationEnvironment];
   return result;
}

-(void)openURLs:(NSArray *)urls withApplicationAtURL:(NSURL *)applicationURL configuration:(NSWorkspaceOpenConfiguration *)configuration completionHandler:(void (^)(NSRunningApplication *app, NSError *error))completionHandler {
   NSWorkspaceOpenConfiguration *copy=[[(configuration!=nil)?configuration:[NSWorkspaceOpenConfiguration configuration] copy] autorelease];
   void (^handler)(NSRunningApplication *,NSError *)=[[completionHandler copy] autorelease];

   [urls retain];
   [applicationURL retain];
   [copy retain];
   [handler retain];
   dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
      NSAutoreleasePool    *pool=[NSAutoreleasePool new];
      NSError              *error=nil;
      NSRunningApplication *app=[self openURLs:urls withApplicationAtURL:applicationURL options:launchOptionsOfConfiguration(copy)
         configuration:launchConfigurationOfConfiguration(copy) error:&error];

      if(handler!=NULL)
       handler(app,error);
      [urls release];
      [applicationURL release];
      [copy release];
      [handler release];
      [pool release];
   });
}

-(void)openApplicationAtURL:(NSURL *)applicationURL configuration:(NSWorkspaceOpenConfiguration *)configuration completionHandler:(void (^)(NSRunningApplication *app, NSError *error))completionHandler {
   [self openURLs:[NSArray array] withApplicationAtURL:applicationURL configuration:configuration completionHandler:completionHandler];
}

-(void)openURL:(NSURL *)url configuration:(NSWorkspaceOpenConfiguration *)configuration completionHandler:(void (^)(NSRunningApplication *app, NSError *error))completionHandler {
   if([url isFileURL] && [[[url path] pathExtension] isEqualToString:@"app"])
    [self openApplicationAtURL:url configuration:configuration completionHandler:completionHandler];
   else
    [self openURLs:[NSArray arrayWithObject:url] withApplicationAtURL:[self URLForApplicationToOpenURL:url] configuration:configuration completionHandler:completionHandler];
}

-(void)findApplications {
   NSInvalidAbstractInvocation();
}

-(NSDictionary *)activeApplication {
   NSRunningApplication *app=[self frontmostApplication];

   return app ? applicationDictionary(app) : nil;
}

-(void)hideOtherApplications {
   NSInvalidAbstractInvocation();
}

-(NSInteger)extendPowerOffBy:(NSInteger)milliseconds {
   NSInvalidAbstractInvocation();
   return 0;
}


/* Custom icons for files are not kept yet. */
-(BOOL)setIcon:(NSImage *)image forFile:(NSString *)fullPath options:(NSWorkspaceIconCreationOptions)options {
   return NO;
}

@end

@implementation NSWorkspace (CocotronAdditions)

- (BOOL)isFileHiddenAtPath:(NSString*)path
{
	return NO;
}

@end

@implementation NSWorkspace (MinkarAccessibilityDisplay)
-(BOOL)isVoiceOverEnabled { return NO; }
-(BOOL)isSwitchControlEnabled { return NO; }
-(BOOL)accessibilityDisplayShouldIncreaseContrast { return NO; }
-(BOOL)accessibilityDisplayShouldReduceTransparency { return NO; }
-(BOOL)accessibilityDisplayShouldReduceMotion { return NO; }
-(BOOL)accessibilityDisplayShouldInvertColors { return NO; }
@end

/* The items to the Trash (each user's, as the file manager's command
   does), and the handler called on the main queue with where each went;
   the error is the first one met, the others still moved. */
@implementation NSWorkspace (MinkarRecycle)

-(void)recycleURLs:(NSArray *)urls completionHandler:(void (^)(NSDictionary *newURLs, NSError *error))handler {
   NSArray *items=[[urls copy] autorelease];
   void (^done)(NSDictionary *, NSError *)=[[handler copy] autorelease];

   dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
      NSMutableDictionary *moved=[NSMutableDictionary dictionary];
      NSError *first=nil;
      NSFileManager *manager=[[[NSFileManager alloc] init] autorelease];

      for(NSURL *url in items){
       NSURL   *result=nil;
       NSError *error=nil;
       if([manager trashItemAtURL:url resultingItemURL:&result error:&error]){
        if(result!=nil)
         [moved setObject:result forKey:url];
       }
       else if(first==nil)
        first=error;
      }
      if(done!=nil){
       [moved retain];
       [first retain];
       dispatch_async(dispatch_get_main_queue(),^{
          done(moved,first);
          [moved release];
          [first release];
       });
      }
   });
}

@end
