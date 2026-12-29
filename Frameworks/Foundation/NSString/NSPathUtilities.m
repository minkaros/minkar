/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <pwd.h>
#import <Foundation/NSPathUtilities.h>
#include <string.h>
#import <Foundation/NSHFSFileTypes.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSPlatform.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSBundle.h>
#import "../NSScratchMemory.h"
#include <limits.h>
#include <stdlib.h>

#include <string.h>
#include <stdio.h>


/*  The rule of slash is to always use / for slash. All calls to platform API's must convert between
    the / and the platform slash. All public API, down to the Objective-C C string image name calls must use /.

    As of now, this is not true, but that is where it is going. The main reason being that URL's
    expect all paths to use /, and there is a trend in Cocoa code to mix filesystem path strings
    and NSURL strings. If we accept \ in file system path strings at the Cocoa layer, you end up
    with broken URL's.

    Minkar: only / separates a path's components, as on the reference
    platform, where \ is an ordinary character of a file name ("My\ App"
    lost "My" in lastPathComponent).

 */

#define ISSLASH(X)  ((X)=='/')

#define SLASH '/'

@implementation NSString(NSStringPathUtilities)

/* The files in the path's folder whose names begin with its last part
   (and, with filterTypes, have one of those extensions): outputName gets
   their longest common beginning, outputArray them sorted. */
-(NSUInteger)completePathIntoString:(NSString **)outputName caseSensitive:(BOOL)flag matchesIntoArray:(NSArray **)outputArray filterTypes:(NSArray *)filterTypes {
    NSString *expanded = [self stringByExpandingTildeInPath];
    BOOL endsInSlash = [expanded hasSuffix:@"/"];
    NSString *directory = endsInSlash ? expanded : [expanded stringByDeletingLastPathComponent];
    NSString *prefix = endsInSlash ? @"" : [expanded lastPathComponent];
    NSMutableArray *matches = [NSMutableArray array];
    NSStringCompareOptions options = flag ? 0 : NSCaseInsensitiveSearch;

    if ([directory length] == 0)
        directory = @".";
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:NULL]) {
        if ([prefix length] > 0 && ([name length] < [prefix length] ||
            [name compare:prefix options:options range:NSMakeRange(0, [prefix length])] != NSOrderedSame))
            continue;
        if ([filterTypes count] > 0 && ![filterTypes containsObject:[name pathExtension]])
            continue;
        [matches addObject:endsInSlash ? [expanded stringByAppendingString:name] :
            [[self stringByDeletingLastPathComponent] stringByAppendingPathComponent:name]];
    }
    [matches sortUsingSelector:flag ? @selector(compare:) : @selector(caseInsensitiveCompare:)];
    if (outputArray != NULL)
        *outputArray = matches;
    if (outputName != NULL) {
        NSString *common = [matches firstObject];

        for (NSString *match in matches)
            common = [common commonPrefixWithString:match options:options];
        *outputName = ([matches count] > 0) ? common : nil;
    }
    return [matches count];
}

// Minkar: as the API has them, "/" is a component: the first of an
// absolute path, the last of a path ending with a slash. Both lost it, so
// absolute paths came back relative. The separator is "/" only.
+(NSString *)pathWithComponents:(NSArray *)components {
   NSMutableString *result=[NSMutableString string];

   for(NSString *component in components){
    if([component length]==0)
     continue;
    if([result length]>0 && ![result hasSuffix:@"/"])
     [result appendString:@"/"];
    if([result hasSuffix:@"/"] && [component hasPrefix:@"/"])
     component=[component substringFromIndex:1];
    [result appendString:component];
   }
   while([result length]>1 && [result hasSuffix:@"/"])
    [result deleteCharactersInRange:NSMakeRange([result length]-1,1)];
   return result;
}

/* Minkar: the path methods below copied the path's characters into stack
   arrays as long as the path, which runs past a thread's stack for a path
   of hundreds of thousands of characters (a name taken from an archive or
   a URL). They go through withPathCharacters: a fixed buffer of 256
   characters on the stack, as most paths fit in it, or the heap for
   more, given back on every way out, an exception raised in between
   included. With no memory it raises NSMallocException. */
enum { kPathStackCharacters=256 };

typedef id (*NSPathCharactersBody)(NSString *self,unichar *buffer,void *context);

static id withPathCharacters(NSString *self,size_t count,NSPathCharactersBody body,void *context) {
   unichar  stackBuffer[kPathStackCharacters];
   unichar *buffer=NSScratchAllocate(stackBuffer,sizeof(stackBuffer),count,sizeof(unichar));
   id       result;

   if(buffer==stackBuffer)
    return body(self,buffer,context);
   if(buffer==NULL)
    NSScratchRaiseNoMemory(count);
   @try {
    result=body(self,buffer,context);
   }
   @finally {
    free(buffer);
   }
   return result;
}

static id pathComponentsOfCharacters(NSString *self,unichar *unicode,void *context) {
   NSMutableArray *array=[NSMutableArray array];
   NSUInteger length=*(NSUInteger *)context;
   NSUInteger b,e=0;

   [self getCharacters:unicode];

   if(unicode[0]=='/'){
    [array addObject:@"/"];
    while(e<length && unicode[e]=='/')
     e++;
   }
   while(e<length){
    b=e;
    while(e<length && unicode[e]!='/')
     e++;
    if(e>b)
     [array addObject:[NSString stringWithCharacters:unicode+b length:e-b]];
    while(e<length && unicode[e]=='/')
     e++;
   }
   if(length>1 && unicode[length-1]=='/' && [array count]>0 && ![[array lastObject] isEqualToString:@"/"])
    [array addObject:@"/"];

   return array;
}

-(NSArray *)pathComponents {
   NSUInteger length=[self length];

   if(length==0)
    return [NSMutableArray array];
   return withPathCharacters(self,length,pathComponentsOfCharacters,&length);
}

static id lastPathComponentOfCharacters(NSString *self,unichar *buffer,void *context) {
   NSUInteger length=*(NSUInteger *)context;
   NSInteger      i;

   [self getCharacters:buffer];

   if(length>1 && ISSLASH(buffer[length-1]))
    length--;

   for(i=length;--i>=0;)
    if(ISSLASH(buffer[i]) && i<length-1)
     return [NSString stringWithCharacters:buffer+i+1 length:(length-i)-1];

   return [NSString stringWithCharacters:buffer length:length];
}

-(NSString *)lastPathComponent {
   NSUInteger length=[self length];

   return withPathCharacters(self,length,lastPathComponentOfCharacters,&length);
}

static id pathExtensionOfCharacters(NSString *self,unichar *buffer,void *context) {
   NSUInteger length=*(NSUInteger *)context;
   NSInteger      i;

   [self getCharacters:buffer];

   if(length>0 && ISSLASH(buffer[length-1]))
    length--;

   for(i=length;--i>=0;){
    if(ISSLASH(buffer[i]))
     return @"";
    if(buffer[i]=='.')
     return [NSString stringWithCharacters:buffer+i+1 length:(length-i)-1];
   }

   return @"";
}

-(NSString *)pathExtension {
   NSUInteger length=[self length];

   return withPathCharacters(self,length,pathExtensionOfCharacters,&length);
}


struct NSPathAppending {
    NSString  *other;
    NSUInteger selfLength, otherLength;
};

static id appendingPathComponentToCharacters(NSString *self, unichar *characters, void *context)
{
    struct NSPathAppending *appending = context;
    NSString *other = appending->other;
    NSUInteger selfLength = appending->selfLength, otherLength = appending->otherLength;

    [self getCharacters:characters];
    NSUInteger p = selfLength;
    while (--p > 0 && ISSLASH(characters[p]));
    if (!ISSLASH(characters[p])) {
        ++p;
    }
    characters[p] = SLASH;
    NSUInteger q = 0;
    while (q < otherLength && ISSLASH([other characterAtIndex:q])) {
        q++;
    }
    [other getCharacters:characters + p + 1 range:NSMakeRange(q, otherLength - q)];

    return [NSString stringWithCharacters:characters length:p + 1 - q + otherLength];
}

- (NSString *)stringByAppendingPathComponent:(NSString *)other
{
    NSUInteger selfLength = [self length];

    if (selfLength == 0){
        if (other) {
            return [NSString stringWithString:other];
        } else {
            return @"";
        }
    }

    NSUInteger otherLength = [other length];
    size_t totalLength;
    struct NSPathAppending appending = { other, selfLength, otherLength };

    if (!NSScratchAdd(selfLength, 1, &totalLength) || !NSScratchAdd(totalLength, otherLength, &totalLength))
        NSScratchRaiseNoMemory(SIZE_MAX);
    return withPathCharacters(self, totalLength, appendingPathComponentToCharacters, &appending);
}


static id appendingPathExtensionToCharacters(NSString *self,unichar *characters,void *context) {
    struct NSPathAppending *appending=context;
    NSUInteger selfLength=appending->selfLength,otherLength=appending->otherLength;

    [self getCharacters:characters];
    characters[selfLength]='.';
    [appending->other getCharacters:characters+selfLength+1];

    return [NSString stringWithCharacters:characters length:selfLength+1+otherLength];
}

-(NSString *)stringByAppendingPathExtension:(NSString *)other {
    if ([other length] > 0) {
        NSUInteger selfLength=[self length];
        if(selfLength && [self characterAtIndex:selfLength-1]==SLASH)
            selfLength--;
        NSUInteger otherLength=[other length];
        size_t totalLength;
        struct NSPathAppending appending={other,selfLength,otherLength};

        if(!NSScratchAdd(selfLength,1,&totalLength) || !NSScratchAdd(totalLength,otherLength,&totalLength))
            NSScratchRaiseNoMemory(SIZE_MAX);
        return withPathCharacters(self,totalLength,appendingPathExtensionToCharacters,&appending);
    }
    else {
        return self;
    }
}

static id deletingLastPathComponentOfCharacters(NSString *self,unichar *buffer,void *context) {
   NSUInteger length=*(NSUInteger *)context;
   NSInteger      i;

   [self getCharacters:buffer];

   for(i=length;--i>=0;)
    if(ISSLASH(buffer[i])){
     if(i==0)
      return @"/";
     else if(i+1<length)
      return [NSString stringWithCharacters:buffer length:i];
    }

   return @"";
}

-(NSString *)stringByDeletingLastPathComponent {
   NSUInteger length=[self length];

   return withPathCharacters(self,length,deletingLastPathComponentOfCharacters,&length);
}

static id deletingPathExtensionOfCharacters(NSString *self,unichar *buffer,void *context) {
   NSUInteger length=*(NSUInteger *)context;
   NSInteger      i;

   [self getCharacters:buffer];

   if (length>1 && ISSLASH(buffer[length-1]))
    length--;

   for(i=length;--i>0;){
    if(ISSLASH(buffer[i]) || ISSLASH(buffer[i-1]))
     break;
    else if(buffer[i]=='.')
     return [NSString stringWithCharacters:buffer length:i];
   }

   return [NSString stringWithCharacters:buffer length:length];
}

-(NSString *)stringByDeletingPathExtension {
   NSUInteger length=[self length];

   return withPathCharacters(self,length,deletingPathExtensionOfCharacters,&length);
}

static id expandingTildeInCharacters(NSString *self,unichar *buffer,void *context) {
   NSString *homedir,*rest;
   NSUInteger  length=*(NSUInteger *)context;
   NSUInteger  i;

   [self getCharacters:buffer];

   if(length==0)
    return @"";
   else if(buffer[0]!='~')
    return [NSString stringWithCharacters:buffer length:length];

   /* The end is tested first: a user name that ran to the path's end read
      one character past it. */
   for(i=1;i<length && !ISSLASH(buffer[i]);i++)
    ;

   if(i==1)
    homedir=NSHomeDirectory();
   else{
    NSString *user=[NSString stringWithCharacters:buffer+1 length:i-1];
    homedir=NSHomeDirectoryForUser(user);
   }

   if(homedir==nil)
    return [NSString stringWithCharacters:buffer length:length];

   rest=[NSString stringWithCharacters:buffer+i length:length-i];

   return [homedir stringByAppendingString:rest];
}

-(NSString *)stringByExpandingTildeInPath {
   NSUInteger length=[self length];

   return withPathCharacters(self,length,expandingTildeInCharacters,&length);
}

struct NSPathHome {
   NSString  *homedir;
   NSUInteger length,homelength;
};

static id abbreviatingWithTildeInCharacters(NSString *self,unichar *buffer,void *context) {
   struct NSPathHome *home=context;
   NSString *homedir=home->homedir,*rest;
   NSUInteger  length=home->length,homelength=home->homelength;
   unichar  *homebuffer=buffer+length;
   int       i;

   [self getCharacters:buffer];
   if(homedir==nil)
    return [NSString stringWithCharacters:buffer length:length];

   [homedir getCharacters:homebuffer];

   if(length<homelength || (length>homelength && !ISSLASH(buffer[homelength])))
    return [NSString stringWithCharacters:buffer length:length];

   for(i=0;i<homelength;i++)
    if(buffer[i]!=homebuffer[i])
     return [NSString stringWithCharacters:buffer length:length];

   rest=[NSString stringWithCharacters:buffer+homelength
                                length:length-homelength];

   return [@"~" stringByAppendingString:rest];
}

/* The path and the home directory share one scratch buffer, the path
   first. */
-(NSString *)stringByAbbreviatingWithTildeInPath {
   NSString  *homedir=NSHomeDirectory();
   struct NSPathHome home={homedir,[self length],[homedir length]};
   size_t     count;

   if(!NSScratchAdd(home.length,home.homelength,&count))
    NSScratchRaiseNoMemory(SIZE_MAX);
   return withPathCharacters(self,count,abbreviatingWithTildeInCharacters,&home);
}

extern char *NSString_unicodeToAnyCString(NSStringEncoding encoding,
                const unichar *characters, NSUInteger length, BOOL lossy, 
                NSUInteger *resultLength, NSZone *zone, BOOL zeroTerminate);

static id standardizingCharacters(NSString *standardPath, unichar *buffer, void *context);

-(NSString *)stringByStandardizingPath {
    NSUInteger length = [self length];
    if (length < 1)
        return @"";

    // expand tilde
    NSString *standardPath = self;
    if ([self characterAtIndex:0] == '~') {
        standardPath = [standardPath stringByExpandingTildeInPath];
        length = [standardPath length];
    }

    size_t count;

    // The path and its cleaned copy share one scratch buffer.
    if (__builtin_mul_overflow(length, (size_t)2, &count))
        NSScratchRaiseNoMemory(SIZE_MAX);
    return withPathCharacters(standardPath, count, standardizingCharacters, &length);
}

static id standardizingCharacters(NSString *standardPath, unichar *buffer, void *context)
{
    NSUInteger length = *(NSUInteger *)context;
    unichar *cleanedBuffer = buffer + length;
    NSUInteger cleanedN = 0;
    NSUInteger i;

    [standardPath getCharacters:buffer];
    for (i = 0; i < length; i++) {
        cleanedBuffer[cleanedN++] = buffer[i];

        if (ISSLASH(buffer[i])) {
            while (i+1 < length && ISSLASH(buffer[i+1])) {
                i++;  // skip past all following slashes
            }
            if (i+2 < length && buffer[i+1] == '.' && ISSLASH(buffer[i+2]))
                i+=2; // skip past "./" sequence
        }
    }

    // this implementation doesn't do all transformations described in Cocoa documentation
    NSString *s = [NSString stringWithCharacters:cleanedBuffer length:cleanedN];
    return s;
}

-(BOOL)isAbsolutePath {
   if([self length]>0){
    if(ISSLASH([self characterAtIndex:0]))
     return YES;

    if([self length]>1){
     if([self characterAtIndex:1]==':')
      return YES;
    }
   }

   return NO;
}

-(const char *)fileSystemRepresentation {
   return [[NSFileManager defaultManager] fileSystemRepresentationWithPath:self];
}

-(const uint16_t *)fileSystemRepresentationW {
   return [[NSFileManager defaultManager] fileSystemRepresentationWithPathW:self];
}

// The file system representation copied into cname, its terminating NUL
// included; NO when it does not fit in max bytes or the string has none
// (it is empty, or cannot be converted).
-(BOOL)getFileSystemRepresentation:(char *)cname maxLength:(NSUInteger)max {
   const char *rep;
   size_t      length;

   if(cname==NULL || max==0 || [self length]==0)
    return NO;
   @try {
    rep=[self fileSystemRepresentation];
   }
   @catch(NSException *exception) {
    return NO;
   }
   if(rep==NULL || (length=strlen(rep))+1>max)
    return NO;
   memcpy(cname,rep,length+1);
   return YES;
}

// Minkar: this was missing. The real path of an existing file, without
// "/private" before /tmp, /var and /etc (as the API gives them); a path
// that is not there comes back standardized.
-(NSString *)stringByResolvingSymlinksInPath {
   char resolved[PATH_MAX];
   NSString *path=[self stringByExpandingTildeInPath];

   if(![path isAbsolutePath] || realpath([path fileSystemRepresentation],resolved)==NULL)
    return [path stringByStandardizingPath];
   NSString *result=[NSString stringWithUTF8String:resolved];
   for(NSString *prefix in [NSArray arrayWithObjects:@"/private/tmp",@"/private/var",@"/private/etc",nil])
    if([result isEqualToString:prefix] || [result hasPrefix:[prefix stringByAppendingString:@"/"]])
     return [result substringFromIndex:8];
   return result;
}

@end

// Minkar: every directory and domain of the API (this knew three
// directories, of the user domain only). Each entry: the directory, the
// domains it exists in, and its path inside a domain's root ("~", "",
// "/Network", "/System"). The user's Library, Caches and Application
// Support are made if they are not there, as before.
static const struct {
   NSSearchPathDirectory directory;
   NSSearchPathDomainMask domains;
   const char *path;
} searchPaths[] = {
   { NSApplicationDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Applications" },
   { NSDemoApplicationDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Applications/Demos" },
   { NSDeveloperApplicationDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Developer/Applications" },
   { NSAdminApplicationDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Applications/Utilities" },
   { NSLibraryDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Library" },
   { NSDeveloperDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Developer" },
   { NSUserDirectory, NSLocalDomainMask | NSNetworkDomainMask, "Users" },
   { NSDocumentationDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Library/Documentation" },
   { NSDocumentDirectory, NSUserDomainMask, "Documents" },
   { NSCoreServiceDirectory, NSSystemDomainMask, "Library/CoreServices" },
   { NSAutosavedInformationDirectory, NSUserDomainMask, "Library/Autosave Information" },
   { NSDesktopDirectory, NSUserDomainMask, "Desktop" },
   { NSCachesDirectory, NSUserDomainMask | NSLocalDomainMask | NSSystemDomainMask, "Library/Caches" },
   { NSApplicationSupportDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Library/Application Support" },
   { NSDownloadsDirectory, NSUserDomainMask, "Downloads" },
   { NSInputMethodsDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Library/Input Methods" },
   { NSMoviesDirectory, NSUserDomainMask, "Movies" },
   { NSMusicDirectory, NSUserDomainMask, "Music" },
   { NSPicturesDirectory, NSUserDomainMask, "Pictures" },
   { NSPrinterDescriptionDirectory, NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Library/Printers/PPDs" },
   { NSSharedPublicDirectory, NSUserDomainMask, "Public" },
   { NSPreferencePanesDirectory, NSUserDomainMask | NSLocalDomainMask | NSNetworkDomainMask | NSSystemDomainMask, "Library/PreferencePanes" },
   { NSApplicationScriptsDirectory, NSUserDomainMask, "Library/Application Scripts" },
   { NSTrashDirectory, NSUserDomainMask, ".Trash" },
};

static void appendDirectory(NSMutableArray *result, NSSearchPathDirectory directory, NSSearchPathDomainMask mask, BOOL expand) {
   static const NSSearchPathDomainMask domains[] = { NSUserDomainMask, NSLocalDomainMask, NSNetworkDomainMask, NSSystemDomainMask };
   static const char *roots[] = { "~", "", "/Network", "/System" };
   NSUInteger d, i;

   for(d=0;d<4;d++){
    if(!(mask&domains[d]))
     continue;
    for(i=0;i<sizeof(searchPaths)/sizeof(searchPaths[0]);i++){
     if(searchPaths[i].directory!=directory || !(searchPaths[i].domains&domains[d]))
      continue;
     NSString *path=[NSString stringWithFormat:@"%s/%s",roots[d],searchPaths[i].path];
     if(domains[d]==NSUserDomainMask && expand)
      path=[NSHomeDirectory() stringByAppendingPathComponent:[path substringFromIndex:2]];
     // An app's scripts directory is named after it.
     if(directory==NSApplicationScriptsDirectory){
      NSString *identifier=[[NSBundle mainBundle] bundleIdentifier];
      if(identifier!=nil)
       path=[path stringByAppendingPathComponent:identifier];
     }
     [result addObject:path];
    }
   }
}

NSArray *NSSearchPathForDirectoriesInDomains(NSSearchPathDirectory directory,NSSearchPathDomainMask mask,BOOL expand) {
   NSMutableArray *result=[NSMutableArray array];

   if(directory==NSAllApplicationsDirectory){
    appendDirectory(result,NSApplicationDirectory,mask,expand);
    appendDirectory(result,NSAdminApplicationDirectory,mask,expand);
    appendDirectory(result,NSDeveloperApplicationDirectory,mask,expand);
    appendDirectory(result,NSDemoApplicationDirectory,mask,expand);
   }
   else if(directory==NSAllLibrariesDirectory){
    appendDirectory(result,NSLibraryDirectory,mask,expand);
    appendDirectory(result,NSDeveloperDirectory,mask,expand);
   }
   else {
    appendDirectory(result,directory,mask,expand);
   }

   // Callers of the user's Library, Caches and Application Support expect
   // them to exist.
   if(expand && (mask&NSUserDomainMask) && [result count]>0 &&
      (directory==NSLibraryDirectory || directory==NSCachesDirectory || directory==NSApplicationSupportDirectory))
    [[NSFileManager defaultManager] createDirectoryAtPath:[result objectAtIndex:0] withIntermediateDirectories:YES attributes:nil error:NULL];

   return result;
}

NSString *NSHomeDirectory(void) {
   return [[NSPlatform currentPlatform] homeDirectory];
}

/* The user's home from the user database; nil for no such user. */
NSString *NSHomeDirectoryForUser(NSString *userName) {
   struct passwd  entry,*found=NULL;
   char           buffer[4096];
   const char    *name=[userName UTF8String];

   if(userName==nil || [userName length]==0)
    return NSHomeDirectory();
   if(name==NULL || getpwnam_r(name,&entry,buffer,sizeof(buffer),&found)!=0 || found==NULL || found->pw_dir==NULL)
    return nil;
   return [[NSFileManager defaultManager] stringWithFileSystemRepresentation:found->pw_dir length:strlen(found->pw_dir)];
}

/* HFS type codes as strings: the four characters in single quotes. */
NSString *NSFileTypeForHFSTypeCode(OSType hfsFileTypeCode) {
   unichar characters[6];

   characters[0]='\'';
   for(int i=0;i<4;i++)
    characters[1+i]=(unsigned char)(hfsFileTypeCode>>(24-8*i));
   characters[5]='\'';
   return [NSString stringWithCharacters:characters length:6];
}

OSType NSHFSTypeCodeFromFileType(NSString *fileTypeString) {
   OSType code=0;

   if([fileTypeString length]!=6 || [fileTypeString characterAtIndex:0]!='\'' || [fileTypeString characterAtIndex:5]!='\'')
    return 0;
   for(int i=1;i<=4;i++){
    unichar c=[fileTypeString characterAtIndex:i];
    if(c>0xFF)
     return 0;
    code=(code<<8)|c;
   }
   return code;
}

/* The file's HFS type: the type in its Finder information. */
NSString *NSHFSTypeOfFile(NSString *fullFilePath) {
   NSDictionary *attributes=[[NSFileManager defaultManager] attributesOfItemAtPath:fullFilePath error:NULL];

   if(attributes==nil)
    return nil;
   return NSFileTypeForHFSTypeCode([[attributes objectForKey:NSFileHFSTypeCode] unsignedIntValue]);
}

NSString *NSTemporaryDirectory(void) {
   return [[NSPlatform currentPlatform] temporaryDirectory];
}

NSString *NSUserName(void) {
   return [[NSPlatform currentPlatform] userName];
}

NSString *NSFullUserName(void) {
   return [[NSPlatform currentPlatform] fullUserName];
}

@implementation NSArray (NSArrayPathExtensions)

// The paths whose extension is one of the filter's.
-(NSArray *)pathsMatchingExtensions:(NSArray *)filterTypes {
   NSMutableArray *result=[NSMutableArray array];
   NSSet          *extensions=[NSSet setWithArray:filterTypes];

   for(id path in self)
    if([path isKindOfClass:[NSString class]] && [extensions containsObject:[path pathExtension]])
     [result addObject:path];
   return result;
}

@end
