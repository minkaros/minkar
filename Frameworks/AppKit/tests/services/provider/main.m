/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ServicesTestProvider: the provider of Services' tests (services-test.sh),
 * written from the documented provider method
 * -<NSMessage>:(NSPasteboard *)pboard userData:(NSString *)userData
 * error:(NSString **)error. Its services are in its Info.plist. It logs
 * what it gets to $SERVICES_TEST_DIR/provider.log (/tmp/services-test).
 * When late exists there, it registers two seconds after launching, on
 * the main queue (a provider that is not ready at once).
 *
 * Built twice: as ServicesTestExtra (extra/), the bundle a test adds to
 * ~/Library/Services, with another Info.plist.
 */

#import <AppKit/AppKit.h>
#include <stdio.h>

static NSString *testDir(void)
{
    return @"/tmp/services-test";
}

static void logLine(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    FILE *f = fopen([[testDir() stringByAppendingPathComponent:@"provider.log"] fileSystemRepresentation], "a");
    if (f != NULL) {
        fprintf(f, "%s\n", [line UTF8String]);
        fclose(f);
    }
}

@interface Provider : NSObject <NSApplicationDelegate>
@end

@implementation Provider

- (void)makeUpperCase:(NSPasteboard *)pboard userData:(NSString *)userData error:(NSString **)error
{
    NSString *text = [pboard stringForType:NSPasteboardTypeString];
    logLine(@"provider makeUpperCase userData=%@ text=%@ main=%d", userData, text,
        [NSThread isMainThread] ? 1 : 0);
    if (text == nil) {
        *error = @"services-test: no text";
        return;
    }
    [pboard declareTypes:[NSArray arrayWithObject:NSPasteboardTypeString] owner:nil];
    [pboard setString:[text uppercaseString] forType:NSPasteboardTypeString];
}

- (void)countFiles:(NSPasteboard *)pboard userData:(NSString *)userData error:(NSString **)error
{
    id names = [pboard propertyListForType:NSFilenamesPboardType];
    if (![names isKindOfClass:[NSArray class]]) {
        logLine(@"provider countFiles userData=%@ no file names", userData);
        *error = @"services-test: no file names";
        return;
    }
    logLine(@"provider countFiles userData=%@ count=%lu %@", userData,
        (unsigned long)[names count], [names componentsJoinedByString:@" "]);
}

- (void)failAlways:(NSPasteboard *)pboard userData:(NSString *)userData error:(NSString **)error
{
    logLine(@"provider failAlways text=%@", [pboard stringForType:NSPasteboardTypeString]);
    *error = @"services-test: deliberate failure";
}

- (void)extra:(NSPasteboard *)pboard userData:(NSString *)userData error:(NSString **)error
{
    logLine(@"provider extra text=%@", [pboard stringForType:NSPasteboardTypeString]);
}

- (void)registerProvider
{
    [NSApp setServicesProvider:self];
    logLine(@"provider registered pid=%d", getpid());
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    logLine(@"provider launched pid=%d", getpid());
    if ([[NSFileManager defaultManager] fileExistsAtPath:[testDir() stringByAppendingPathComponent:@"late"]])
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [self registerProvider];
        });
    else
        [self registerProvider];
}

@end

int main(int argc, char *argv[])
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        Provider *provider = [[Provider alloc] init];
        [NSApp setDelegate:provider];
        [NSApp run];
    }
    return 0;
}
