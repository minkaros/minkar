/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AXTestProvider: the app the accessibility tests (ax-test.sh) read, act
 * on and observe. A window "AX Test Window" with a text field ("hello"), a
 * password field ("s3cret"), a label and a button "Press Me"; and an
 * element of its own that is no view (as Firefox's are). It takes commands
 * from $AX_TEST_DIR/cmd (/tmp/ax-test), one per line, and writes what it
 * did to provider.log there:
 *
 *   post ELEMENT NOTIFICATION [info]   ELEMENT: app window field button
 *                                      custom; info: with a dictionary
 *   announce TEXT                      an announcement on NSApp
 *   layout                             a layout change with the elements
 *   set TEXT | focus | move | resize | newwindow | closewindow | hide |
 *   unhide | menu                      the changes AppKit tells by itself
 *   selfcheck                          asks about its own elements
 *   hang SECONDS                       the main thread does not answer
 *   flood N                            N posts; the messages it sent
 *   quit
 */

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#include <mach/mach.h>
#include <stdio.h>

static NSString *testDir(void) {
    NSString *dir = [[[NSProcessInfo processInfo] environment] objectForKey:@"AX_TEST_DIR"];
    return dir != nil ? dir : @"/tmp/ax-test";
}

static void logLine(NSString *format, ...) {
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

/* An element that is no view, with the older protocol (as Firefox's). */
@interface CustomElement : NSObject
@property (weak) id parent;
@end

@implementation CustomElement
- (NSArray *)accessibilityAttributeNames {
    return @[ NSAccessibilityRoleAttribute, NSAccessibilityTitleAttribute, NSAccessibilityParentAttribute ];
}
- (id)accessibilityAttributeValue:(NSString *)attribute {
    if ([attribute isEqualToString:NSAccessibilityRoleAttribute])
        return NSAccessibilityGroupRole;
    if ([attribute isEqualToString:NSAccessibilityTitleAttribute])
        return @"Custom Element";
    if ([attribute isEqualToString:NSAccessibilityParentAttribute])
        return self.parent;
    return nil;
}
- (BOOL)accessibilityIsIgnored {
    return NO;
}
@end

@interface Provider : NSObject <NSApplicationDelegate>
@property (strong) NSWindow *window, *extra;
@property (strong) NSTextField *field, *label;
@property (strong) NSSecureTextField *secure;
@property (strong) NSButton *button;
@property (strong) CustomElement *custom;
@end

@implementation Provider

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSView *content;

    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 200, 400, 220)
                                              styleMask:NSTitledWindowMask | NSClosableWindowMask |
                                                        NSResizableWindowMask | NSMiniaturizableWindowMask
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    [self.window setTitle:@"AX Test Window"];
    [self.window setReleasedWhenClosed:NO];
    content = [self.window contentView];

    self.label = [[NSTextField alloc] initWithFrame:NSMakeRect(20, 170, 200, 22)];
    [self.label setStringValue:@"Name:"];
    [self.label setEditable:NO];
    [self.label setBezeled:NO];
    [content addSubview:self.label];

    self.field = [[NSTextField alloc] initWithFrame:NSMakeRect(20, 130, 300, 24)];
    [self.field setStringValue:@"hello"];
    [content addSubview:self.field];

    self.secure = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(20, 90, 300, 24)];
    [self.secure setStringValue:@"s3cret"];
    [content addSubview:self.secure];

    self.button = [[NSButton alloc] initWithFrame:NSMakeRect(20, 30, 160, 32)];
    [self.button setTitle:@"Press Me"];
    [self.button setTarget:self];
    [self.button setAction:@selector(pressed:)];
    [content addSubview:self.button];

    self.custom = [[CustomElement alloc] init];
    self.custom.parent = self.window;

    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];

    [[NSFileManager defaultManager] createDirectoryAtPath:testDir() withIntermediateDirectories:YES
                                               attributes:nil error:NULL];
    [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(poll:) userInfo:nil repeats:YES];
    logLine(@"ready pid=%d", getpid());
}

- (void)pressed:(id)sender {
    logLine(@"pressed main=%d", [NSThread isMainThread] ? 1 : 0);
}

- (id)element:(NSString *)name {
    if ([name isEqualToString:@"window"])
        return self.window;
    if ([name isEqualToString:@"field"])
        return [self.field cell];
    if ([name isEqualToString:@"button"])
        return [self.button cell];
    if ([name isEqualToString:@"custom"])
        return self.custom;
    return NSApp;
}

static uint64_t messagesSent(void) {
    task_events_info_data_t info;
    mach_msg_type_number_t count = TASK_EVENTS_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_EVENTS_INFO, (task_info_t)&info, &count) != KERN_SUCCESS)
        return 0;
    return (uint64_t)info.messages_sent;
}

- (void)run:(NSArray *)words {
    NSString *verb = [words firstObject];
    NSUInteger n = [words count];

    if ([verb isEqualToString:@"post"] && n >= 3) {
        id element = [self element:words[1]];
        if (n >= 4)
            NSAccessibilityPostNotificationWithUserInfo(element, words[2], @{ @"AXTestKey" : @"with-info" });
        else
            NSAccessibilityPostNotification(element, words[2]);
        logLine(@"posted %@ on %@%@", words[2], words[1], n >= 4 ? @" with info" : @"");
    } else if ([verb isEqualToString:@"announce"] && n >= 2) {
        NSString *text = [[words subarrayWithRange:NSMakeRange(1, n - 1)] componentsJoinedByString:@" "];
        NSAccessibilityPostNotificationWithUserInfo(NSApp, NSAccessibilityAnnouncementRequestedNotification, @{
            NSAccessibilityAnnouncementKey : text,
            NSAccessibilityPriorityKey : @(NSAccessibilityPriorityHigh)
        });
        logLine(@"announced %@", text);
    } else if ([verb isEqualToString:@"layout"]) {
        NSAccessibilityPostNotificationWithUserInfo(NSAccessibilityUnignoredAncestor(self.field),
                                                    NSAccessibilityLayoutChangedNotification,
                                                    @{ NSAccessibilityUIElementsKey : @[ [self.field cell], [self.button cell] ] });
        logLine(@"layout");
    } else if ([verb isEqualToString:@"set"] && n >= 2) {
        [self.field setStringValue:words[1]];
        logLine(@"set %@", words[1]);
    } else if ([verb isEqualToString:@"focus"]) {
        [self.window makeFirstResponder:self.field];
        logLine(@"focus");
    } else if ([verb isEqualToString:@"move"]) {
        [self.window setFrameOrigin:NSMakePoint(240, 180)];
        logLine(@"move");
    } else if ([verb isEqualToString:@"resize"]) {
        NSRect frame = [self.window frame];
        frame.size.width += 40;
        [self.window setFrame:frame display:YES];
        logLine(@"resize");
    } else if ([verb isEqualToString:@"newwindow"]) {
        self.extra = [[NSWindow alloc] initWithContentRect:NSMakeRect(300, 300, 200, 100)
                                                 styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                   backing:NSBackingStoreBuffered defer:NO];
        [self.extra setTitle:@"AX Extra Window"];
        [self.extra setReleasedWhenClosed:NO];
        [self.extra makeKeyAndOrderFront:nil];
        logLine(@"newwindow");
    } else if ([verb isEqualToString:@"closewindow"]) {
        [self.extra close];
        self.extra = nil;
        logLine(@"closewindow");
    } else if ([verb isEqualToString:@"main"]) {
        [self.window makeKeyAndOrderFront:nil];
        logLine(@"main");
    } else if ([verb isEqualToString:@"hide"]) {
        [NSApp hide:nil];
        logLine(@"hide");
    } else if ([verb isEqualToString:@"unhide"]) {
        [NSApp unhide:nil];
        logLine(@"unhide");
    } else if ([verb isEqualToString:@"menu"]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:NSMenuDidBeginTrackingNotification
                                                            object:[NSApp mainMenu]];
        [[NSNotificationCenter defaultCenter] postNotificationName:NSMenuDidEndTrackingNotification
                                                            object:[NSApp mainMenu]];
        logLine(@"menu");
    } else if ([verb isEqualToString:@"hang"] && n >= 2) {
        logLine(@"hang %@", words[1]);
        sleep((unsigned)[words[1] intValue]);
        logLine(@"unhung");
    } else if ([verb isEqualToString:@"flood"] && n >= 2) {
        /* task_info is itself a message (a MIG call): what measuring
           costs, measured with nothing between two readings, is taken
           off. */
        int count = [words[1] intValue];
        uint64_t first = messagesSent(), before = messagesSent();
        uint64_t measuring = before - first;
        for (int i = 0; i < count; i++)
            NSAccessibilityPostNotification([self.field cell], NSAccessibilityValueChangedNotification);
        uint64_t after = messagesSent();
        logLine(@"flood %d posted, %llu messages sent (measuring sends %llu)", count,
                after - before - measuring, measuring);
    } else if ([verb isEqualToString:@"selfcheck"]) {
        /* Its own elements: on the main thread (answered in place) and
           from another (through accessibilityd, which always allows it). */
        AXUIElementRef me = AXUIElementCreateApplication(getpid());
        CFTypeRef role = NULL;
        AXError err = AXUIElementCopyAttributeValue(me, kAXRoleAttribute, &role);
        logLine(@"self main err=%d role=%@", (int)err, role != NULL ? (__bridge NSString *)role : @"-");
        if (role != NULL)
            CFRelease(role);
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            CFTypeRef title = NULL;
            AXError e = AXUIElementCopyAttributeValue(me, kAXTitleAttribute, &title);
            logLine(@"self thread err=%d title=%@", (int)e, title != NULL ? (__bridge NSString *)title : @"-");
            if (title != NULL)
                CFRelease(title);
            CFRelease(me);
        });
    } else if ([verb isEqualToString:@"quit"]) {
        logLine(@"quit");
        exit(0);
    } else
        logLine(@"unknown %@", [words componentsJoinedByString:@" "]);
}

- (void)poll:(NSTimer *)timer {
    NSString *path = [testDir() stringByAppendingPathComponent:@"cmd"];
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];

    if (text == nil)
        return;
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSArray *words = [[line componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
        if ([words count] > 0)
            [self run:words];
    }
}

@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        Provider *provider = [[Provider alloc] init];
        [app setDelegate:provider];
        [app run];
    }
    return 0;
}
