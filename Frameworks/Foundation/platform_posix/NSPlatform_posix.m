/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#if defined(__APPLE__)
#include <crt_externs.h>
#import <objc/runtime.h>
#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <string.h>
#import <Foundation/NSPlatform_posix.h>
#import <Foundation/NSRaiseException.h>

#import "NSFileHandle_posix.h"
#import "NSLock_posix.h"
#import "NSRecursiveLock_posix.h"
#import "NSCondition_posix.h"
#import "NSConditionLock_posix.h"
#import "NSPersistantDomain_posix.h"
#import "NSTimeZone_posix.h"
#import "NSTask_posix.h"
#import "NSSocketPort_posix.h"
#import "NSPipe_posix.h"

#include <pwd.h>
#include <dispatch/dispatch.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/param.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <fcntl.h>
#include <netdb.h>
#include <time.h>
#include <stdio.h>
#include <poll.h>
#include <pthread.h>
#import <sys/socket.h>
#include <errno.h>
#import "../NSScratchMemory.h"


@implementation NSPlatform_posix

-(Class)taskClass {
    return [NSTask_posix class];
}

-(Class)socketPortClass {
    return [NSSocketPort_posix class];
}

-(Class)pipeClass {
   return [NSPipe_posix class];
}

-(Class)lockClass {
   return [NSLock_posix class];
}

-(Class)conditionLockClass {
   return [NSConditionLock_posix class];
}

-(Class)recursiveLockClass {
    return [NSRecursiveLock_posix class];
}

-(Class)persistantDomainClass {
   return [NSPersistantDomain_posix class];
}

-(Class)timeZoneClass {
    return [NSTimeZone_posix class];
}

-(Class)conditionClass {
	return [NSCondition_posix class];
}

/* The user's name, full name and home, read once. getpwuid's answer is
   copied: its storage is reused by the next lookup. A process that may
   not look users up (a sandboxed helper) gets them from its environment,
   as on the reference platform, rather than an exception. */
static NSString *pwName, *pwFullName, *pwHome;

static NSString *envString(const char *name) {
    const char *value = issetugid() ? NULL : getenv(name);
    return (value != NULL && value[0] != '\0') ? [NSString stringWithUTF8String:value] : nil;
}

static void loadUserInformation(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        struct passwd pw, *result = NULL;
        char buffer[4096];
        NSString *name = nil, *full = nil, *home = nil;

        if (getpwuid_r(getuid(), &pw, buffer, sizeof(buffer), &result) == 0 && result != NULL) {
            if (pw.pw_name != NULL)
                name = [NSString stringWithUTF8String:pw.pw_name];
            if (pw.pw_gecos != NULL && pw.pw_gecos[0] != '\0')
                full = [NSString stringWithUTF8String:pw.pw_gecos];
            if (pw.pw_dir != NULL && pw.pw_dir[0] != '\0')
                home = [NSString stringWithUTF8String:pw.pw_dir];
        }
        if (name == nil)
            name = envString("USER");
        if (name == nil)
            name = envString("LOGNAME");
        if (name == nil)
            name = [NSString stringWithFormat:@"%u", (unsigned)getuid()];
        if (full == nil)
            full = name;
        if (home == nil)
            home = envString("HOME");
        if (home == nil)
            home = @"/";
        pwName = [name copy];
        pwFullName = [full copy];
        pwHome = [home copy];
    });
}

-(NSString *)userName {
    loadUserInformation();
    return pwName;
}

-(NSString *)fullUserName {
    loadUserInformation();
    return pwFullName;
}

// Minkar: CFFIXED_USER_HOME, when set (and the process is not setuid),
// is the home directory, as for CoreFoundation (CFPlatform.c).
-(NSString *)homeDirectory {
    const char *fixed = issetugid() ? NULL : getenv("CFFIXED_USER_HOME");

    if (fixed != NULL && fixed[0] != '\0')
        return [NSString stringWithUTF8String:fixed];
    loadUserInformation();
    return pwHome;
}

-(NSString *)libraryDirectory {
    return [[self homeDirectory] stringByAppendingPathComponent:@"Library"];
}

// TMPDIR when it names a directory, else /tmp; ending in a slash, as on the
// reference platform: apps append a name to it with stringByAppendingString:
// (Platypus built its apps in "/tmpName.app", which it could not write).
-(NSString *)temporaryDirectory {
   const char *tmpdir=getenv("TMPDIR");
   struct stat st;

   if(tmpdir!=NULL && tmpdir[0]=='/' && stat(tmpdir,&st)==0 && S_ISDIR(st.st_mode)){
    NSString *path=[[NSFileManager defaultManager] stringWithFileSystemRepresentation:tmpdir length:strlen(tmpdir)];

    return [path hasSuffix:@"/"]?path:[path stringByAppendingString:@"/"];
   }
   return @"/tmp/";
}

// Minkar: the arguments as they are now (_NSGetArgv), not as they were at
// launch: a program may rewrite its argv (Firefox's child processes take
// theirs out), and the entries past its new end are NULL.
-(NSArray *)arguments {
    int             argc=*_NSGetArgc();
    char          **argv=*_NSGetArgv();
    NSMutableArray *result=[NSMutableArray array];
    int             i;

    // Arguments are UTF-8; one that is not keeps its bytes as Latin 1.
    for(i=0;argv!=NULL && i<argc && argv[i]!=NULL;i++) {
        NSString *s = [NSString stringWithUTF8String:argv[i]];
        if(s==nil)
            s=[NSString stringWithCString:argv[i] encoding:NSISOLatin1StringEncoding];
        if(s!=nil)
            [result addObject:s];
    }

    return result;
}

static NSDictionary *environmentWithBuffers(NSPlatform *self,char **env,char *keyValue,id *objects,id *keys) {
   NSUInteger count;
   NSInteger  i,len;

   for(count=0;env[count];count++){
    len=strlen(strcpy(keyValue,env[count]));

    for(i=0;i<len;i++)
     if(keyValue[i]=='=')
      break;
    keyValue[i]='\0';

    objects[count]=[NSString stringWithCString:keyValue+i+1];
    keys[count]=[NSString stringWithCString:keyValue];

    [self checkEnvironmentKey:keys[count] value:objects[count]];
   }

   return [[NSDictionary allocWithZone:NULL] initWithObjects:objects forKeys:keys count:count];
}

/* Minkar: the longest variable and the keys and values go through small
   fixed buffers, or the heap when they are more; they were three alloca()s
   as long as the environment, which whoever starts the process sets (a
   variable of hundreds of kilobytes, or tens of thousands of them, run
   past a thread's stack). */
-(NSDictionary *)environment {
   NSUInteger count;
   char **env;
   size_t len,max;
   char   stackKeyValue[256];
   id     stackObjects[NSScratchSmallCount],stackKeys[NSScratchSmallCount];
   char  *keyValue=NULL;
   id    *objects,*keys;
   NSDictionary *result;

   env = NSPlatform_environ();

   max=0;
   for(count=0;env[count];count++)
    if((len=strlen(env[count]))>max)
     max=len;

   if(NSScratchAdd(max,1,&len))
    keyValue=NSScratchAllocate(stackKeyValue,sizeof(stackKeyValue),len,1);
   objects=NSScratchAllocate(stackObjects,sizeof(stackObjects),count,sizeof(id));
   keys=NSScratchAllocate(stackKeys,sizeof(stackKeys),count,sizeof(id));
   if(keyValue==stackKeyValue && objects==stackObjects)
    return environmentWithBuffers(self,env,keyValue,objects,keys);
   if(keyValue==NULL || objects==NULL || keys==NULL){
    NSScratchFree(keyValue,stackKeyValue);
    NSScratchFree(objects,stackObjects);
    NSScratchFree(keys,stackKeys);
    NSScratchRaiseNoMemory(count);
   }
   @try {
    result=environmentWithBuffers(self,env,keyValue,objects,keys);
   }
   @finally {
    NSScratchFree(keyValue,stackKeyValue);
    NSScratchFree(objects,stackObjects);
    NSScratchFree(keys,stackKeys);
   }
   return result;
}

// silly me, we need microsecond granularity!
NSTimeInterval NSPlatformTimeIntervalSinceReferenceDate() {
    NSTimeInterval result;
    struct timeval tp;

    gettimeofday(&tp, NULL);
    result  = (((NSTimeInterval)tp.tv_sec)  - NSTimeIntervalSince1970);
    result += (((NSTimeInterval)tp.tv_usec) / ((NSTimeInterval)1000000.0));

    return result;
}

int NSPlatformProcessID() {
    return getpid();
}

NSUInteger NSPlatformThreadID() {
    return (NSUInteger)pthread_self();
}

-(NSArray *)addressesForDNSHostName:(NSString *)name {
    NSMutableArray *result=[NSMutableArray array];
    char            cString[MAXHOSTNAMELEN+1];
    struct hostent *hp;

    [name getCString:cString maxLength:MAXHOSTNAMELEN];

    if((hp=gethostbyname(cString))==NULL) {
        return nil;
    }
    else {
        uint32_t **addr_list=(uint32_t **)hp->h_addr_list;
        int             i;

        for(i=0;addr_list[i]!=NULL;i++){
            struct in_addr addr;
            NSString      *string;

            addr.s_addr=*addr_list[i];

            string=[NSString stringWithCString:inet_ntoa(addr)];

            [result addObject:string];
        }

        return result;
    }
}

-(NSString *)hostNameByAddress:(NSString *)address
{
    struct in_addr addr;
    struct hostent *remoteHost;

    if ([address length] == 0) {
        return nil;
    }

    addr.s_addr = inet_addr([address cString]);
    if (addr.s_addr == INADDR_NONE) {
        return nil;
    }
    remoteHost = gethostbyaddr((char *) &addr, 4, AF_INET);
    if(remoteHost == NULL)
        return nil;
    
    return [NSString stringWithCString:remoteHost->h_name];
}

#ifndef __MINKAR__
void NSPlatformLogString(NSString *string) {
    fprintf(stderr, "%s\n", [string UTF8String]);
}
#endif

void *NSPlatformContentsOfFile(NSString *path,NSUInteger *lengthp) {
    int fd = open([path fileSystemRepresentation], O_RDONLY);
    char *buf;
    off_t pos, total = 0;

    *lengthp = 0;

    if (fd == -1)
        return NULL;

    pos = lseek(fd, 0, SEEK_END);
    if (pos == -1)
        return NULL;
    
    if (lseek(fd, 0, SEEK_SET) == -1)
        return NULL;

    if ((buf = malloc(pos)) == NULL)
        return NULL;

    do {
        off_t bytesRead = read(fd, buf+total, pos);

        if (bytesRead == -1) {
            close(fd);
            return NULL;
        }

        total += bytesRead;
    } while (total < pos);

    close(fd);

    *lengthp = pos;

    return buf;
}

/*
        SVr4, POSIX.1b (formerly POSIX.4), 4.4BSD.  Svr4 documents
       additional error codes ENXIO and ENODEV.
 */
-(void *)mapContentsOfFile:(NSString *)path length:(NSUInteger *)lengthp {
    int fd = open([path fileSystemRepresentation], O_RDONLY);
    void *result;

    *lengthp = 0;
    if (fd == -1)
        return NULL;

    *lengthp = lseek(fd, 0, SEEK_END);
    lseek(fd, 0, SEEK_SET);

    result = mmap(NULL, *lengthp, PROT_READ, MAP_SHARED, fd, 0);
    if (result == MAP_FAILED)
        result = NULL;

    close(fd);

    return result;
}

-(void)unmapAddress:(void *)ptr length:(NSUInteger)length {
    if(length>0){
        if (munmap(ptr, length) == -1)
            NSRaiseException(NSInvalidArgumentException, self, _cmd, @"munmap() returned -1");
    }
}

-(BOOL)writeContentsOfFile:(NSString *)path bytes:(const void *)bytes length:(NSUInteger)length options:(NSUInteger)options error:(NSError **)errorp {
    BOOL atomically = (options & NSAtomicWrite);
    NSString *atomic = nil;
    int fd;
    size_t total = 0;

    if (atomically) {
        // Minkar: a name of its own (it was always path + "1"), made
        // exclusively.
        static unsigned counter;
        do {
            atomic = [path stringByAppendingFormat:@".%d.%u.tmp", getpid(), __sync_fetch_and_add(&counter, 1)];
            fd = open([atomic fileSystemRepresentation], O_WRONLY|O_CREAT|O_EXCL, FOUNDATION_FILE_MODE);
        } while (fd == -1 && errno == EEXIST);
        if (fd == -1) {
            if (errorp) *errorp = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
            return NO;
        }
    }
    else {
        // Minkar: truncated (a shorter file kept the old one's tail).
        fd = open([path fileSystemRepresentation], O_WRONLY|O_CREAT|O_TRUNC, FOUNDATION_FILE_MODE);
        if (fd == -1) {
            if (errorp) *errorp = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
            return NO;
        }
    }

    while (total < length) {
        // Minkar: what is left (each pass wrote length bytes again).
        ssize_t written = write(fd, (const char *)bytes+total, length-total);

        if (written == -1 && errno == EINTR)
            continue;
        if (written == -1) {
            if (errorp) *errorp = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
            close(fd);
            return NO;
        }

        total += written;
    }

    close(fd);

    if (atomically)
        if (rename([atomic fileSystemRepresentation], [path fileSystemRepresentation]) == -1) {
            if (errorp) *errorp = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
            return NO;
        }

    return YES;
}
@end
#endif


