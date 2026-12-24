/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ServicesTestRequestor: the requestor of Services' tests
 * (services-test.sh), written from the documented requestor side: it
 * registers its types with registerServicesMenuSendTypes:returnTypes:,
 * and its view answers validRequestorForSendType:returnType: and
 * implements writeSelectionToPasteboard:types: and
 * readSelectionFromPasteboard:.
 *
 *   ServicesTestRequestor -mode text|fileurl|textview|textview-readonly
 *
 * text: it sends and takes back NSPasteboardTypeString, and is a
 * requestor only with a selection; fileurl: it sends public.file-url
 * (one file with declareTypes:owner:, or several with writeObjects:, one
 * item each), takes nothing back; textview and textview-readonly: its
 * window holds an NSTextView (editable or not), which is the requestor
 * by itself (NSTextView's own validRequestorForSendType:returnType:), and
 * the app registers no types of its own. It reads commands, one per write, from
 * /tmp/services-test/requestor.cmd (written whole, then renamed; it
 * removes the file when done) and prints what it does:
 *
 *   select TEXT | deselect | file PATH | files PATH...
 *   menu                 the Services menu, updated as it opens
 *   perform PATH         chooses a Services menu item ("A/B")
 *   nsperform NAME|TEXT  NSPerformService on a pasteboard with TEXT
 *   index                launchservicesd's services
 *   update               NSUpdateDynamicServices
 */

#import <AppKit/AppKit.h>
#include <stdio.h>

NSArray *_NSServicesCopyIndex(BOOL rescan);

static void say(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    printf("%s\n", [line UTF8String]);
    fflush(stdout);
}

static NSString *mode = @"text";

@interface RequestorView : NSView <NSServicesMenuRequestor>
@property (copy) NSString *selection;
@property (copy) NSString *file;
@property (copy) NSArray *files;
@end

@implementation RequestorView

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (id)validRequestorForSendType:(NSString *)sendType returnType:(NSString *)returnType
{
    if ([mode isEqualToString:@"text"]) {
        BOOL sendOK = sendType == nil ||
            ([sendType isEqualToString:NSPasteboardTypeString] && [self.selection length] > 0);
        BOOL returnOK = returnType == nil || [returnType isEqualToString:NSPasteboardTypeString];
        if (sendOK && returnOK && (sendType != nil || returnType != nil))
            return self;
    } else if ([sendType isEqualToString:NSPasteboardTypeFileURL] && returnType == nil &&
               (self.file != nil || [self.files count] > 0))
        return self;
    return [super validRequestorForSendType:sendType returnType:returnType];
}

- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)pboard types:(NSArray *)types
{
    say(@"requestor write types=%@", [types componentsJoinedByString:@","]);
    if ([mode isEqualToString:@"text"]) {
        if (![types containsObject:NSPasteboardTypeString] || [self.selection length] == 0)
            return NO;
        [pboard declareTypes:[NSArray arrayWithObject:NSPasteboardTypeString] owner:nil];
        return [pboard setString:self.selection forType:NSPasteboardTypeString];
    }
    if ([types containsObject:NSPasteboardTypeFileURL] && [self.files count] > 0) {
        /* Several files: one item each (as Skim and TextMate write them). */
        NSMutableArray *urls = [NSMutableArray array];
        for (NSString *path in self.files)
            [urls addObject:[NSURL fileURLWithPath:path]];
        [pboard clearContents];
        return [pboard writeObjects:urls];
    }
    if (![types containsObject:NSPasteboardTypeFileURL] || self.file == nil)
        return NO;
    [pboard declareTypes:[NSArray arrayWithObject:NSPasteboardTypeFileURL] owner:nil];
    return [pboard setString:[[NSURL fileURLWithPath:self.file] absoluteString]
                     forType:NSPasteboardTypeFileURL];
}

- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)pboard
{
    NSString *text = [pboard stringForType:NSPasteboardTypeString];
    say(@"requestor read %@", text);
    if (text == nil)
        return NO;
    self.selection = text;
    return YES;
}

@end

@interface Requestor : NSObject <NSApplicationDelegate>
@property (strong) NSWindow *window;
@property (strong) RequestorView *view;
@property (strong) NSTextView *textView;
@end

static BOOL textViewMode(void)
{
    return [mode hasPrefix:@"textview"];
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
    NSMenuItem *holder = [parent addItemWithTitle:title action:NULL keyEquivalent:@""];
    NSMenu *m = [[NSMenu alloc] initWithTitle:title];
    [holder setSubmenu:m];
    return m;
}

static void dumpMenu(NSMenu *menu, NSString *prefix)
{
    [menu update];
    for (NSMenuItem *item in [menu itemArray]) {
        if ([item isSeparatorItem])
            continue;
        NSString *path = [prefix length] ? [NSString stringWithFormat:@"%@/%@", prefix, [item title]]
                                         : [item title];
        if ([item hasSubmenu])
            dumpMenu([item submenu], path);
        else
            say(@"menu-item %@ enabled=%@ key=%@", path, [item isEnabled] ? @"yes" : @"no",
                [[item keyEquivalent] length] ? [item keyEquivalent] : @"-");
    }
}

static NSMenuItem *findItem(NSMenu *menu, NSString *path)
{
    NSArray *parts = [path componentsSeparatedByString:@"/"];
    NSMenuItem *item = nil;
    for (NSString *p in parts) {
        if (menu == nil)
            return nil;
        [menu update];
        item = [menu itemWithTitle:p];
        menu = [item submenu];
    }
    return item;
}

@implementation Requestor

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    NSMenu *main = [[NSMenu alloc] initWithTitle:@"Main"];
    [NSApp setMainMenu:main];
    NSMenu *app = submenu(main, @"ServicesTestRequestor");
    [NSApp setServicesMenu:submenu(app, @"Services")];
    [app addItemWithTitle:@"Quit" action:@selector(terminate:) keyEquivalent:@"q"];

    if ([mode isEqualToString:@"text"])
        [NSApp registerServicesMenuSendTypes:[NSArray arrayWithObject:NSPasteboardTypeString]
                                 returnTypes:[NSArray arrayWithObject:NSPasteboardTypeString]];
    else if (textViewMode())
        ;   /* the text view registers its own */
    else
        [NSApp registerServicesMenuSendTypes:[NSArray arrayWithObject:NSPasteboardTypeFileURL]
                                 returnTypes:[NSArray array]];

    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 200, 400, 200)
        styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    [self.window setTitle:@"Services Test"];
    self.view = [[RequestorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    if (textViewMode()) {
        self.textView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
        [self.textView setRichText:NO];
        [self.textView setEditable:![mode isEqualToString:@"textview-readonly"]];
        [self.textView setSelectable:YES];
        [self.window setContentView:self.textView];
    } else
        [self.window setContentView:self.view];
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:[self.window contentView]];
    [NSApp activateIgnoringOtherApps:YES];
    [NSTimer scheduledTimerWithTimeInterval:0.2 target:self selector:@selector(poll:)
        userInfo:nil repeats:YES];
    say(@"requestor ready mode=%@ pid=%d", mode, getpid());
}

- (void)run:(NSString *)line
{
    NSRange space = [line rangeOfString:@" "];
    NSString *cmd = space.location == NSNotFound ? line : [line substringToIndex:space.location];
    NSString *arg = space.location == NSNotFound ? @"" : [line substringFromIndex:space.location + 1];

    if (![self.window isKeyWindow]) {
        [self.window makeKeyAndOrderFront:nil];
        [self.window makeFirstResponder:[self.window contentView]];
    }
    if ([cmd isEqualToString:@"select"] && textViewMode()) {
        [self.textView setString:arg];
        [self.textView setSelectedRange:NSMakeRange(0, [arg length])];
    } else if ([cmd isEqualToString:@"deselect"] && textViewMode())
        [self.textView setSelectedRange:NSMakeRange(0, 0)];
    else if ([cmd isEqualToString:@"select"])
        self.view.selection = arg;
    else if ([cmd isEqualToString:@"deselect"])
        self.view.selection = nil;
    else if ([cmd isEqualToString:@"file"])
        self.view.file = arg;
    else if ([cmd isEqualToString:@"files"])
        self.view.files = [arg componentsSeparatedByString:@" "];
    else if ([cmd isEqualToString:@"menu"])
        dumpMenu([NSApp servicesMenu], @"");
    else if ([cmd isEqualToString:@"perform"]) {
        NSMenuItem *item = findItem([NSApp servicesMenu], arg);
        if (item == nil || ![item isEnabled])
            say(@"perform %@: %@", arg, item == nil ? @"no such item" : @"disabled");
        else
            [NSApp sendAction:[item action] to:[item target] from:item];
        say(@"selection %@", textViewMode() ? [self.textView string] : self.view.selection);
    } else if ([cmd isEqualToString:@"nsperform"]) {
        NSArray *parts = [arg componentsSeparatedByString:@"|"];
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        [pb declareTypes:[NSArray arrayWithObject:NSPasteboardTypeString] owner:nil];
        [pb setString:[parts count] > 1 ? [parts objectAtIndex:1] : @"" forType:NSPasteboardTypeString];
        CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
        BOOL ok = NSPerformService([parts objectAtIndex:0], pb);
        say(@"nsperform %@ ok=%@ result=%@ seconds=%.0f", [parts objectAtIndex:0], ok ? @"YES" : @"NO",
            [pb stringForType:NSPasteboardTypeString], CFAbsoluteTimeGetCurrent() - start);
        [pb releaseGlobally];
    } else if ([cmd isEqualToString:@"index"]) {
        for (NSDictionary *entry in _NSServicesCopyIndex(NO))
            say(@"index port=%@ item=%@ message=%@", [entry objectForKey:@"NSPortName"],
                [[entry objectForKey:@"NSMenuItem"] objectForKey:@"default"],
                [entry objectForKey:@"NSMessage"]);
    } else if ([cmd isEqualToString:@"update"])
        NSUpdateDynamicServices();
    say(@"done %@", cmd);
}

- (void)poll:(NSTimer *)timer
{
    NSString *path = @"/tmp/services-test/requestor.cmd";
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    if (text == nil)
        return;
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    for (NSString *line in [text componentsSeparatedByString:@"\n"])
        if ([line length] > 0)
            [self run:line];
}

@end

int main(int argc, char *argv[])
{
    @autoreleasepool {
        for (int i = 1; i + 1 < argc; i++)
            if (strcmp(argv[i], "-mode") == 0)
                mode = [NSString stringWithUTF8String:argv[i + 1]];
        [NSApplication sharedApplication];
        Requestor *requestor = [[Requestor alloc] init];
        [NSApp setDelegate:requestor];
        [NSApp run];
    }
    return 0;
}
