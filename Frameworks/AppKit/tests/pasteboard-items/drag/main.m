/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * DragTest: a drag of several items from one app to another, for
 * pasteboard-items-test.sh, written from the group's usage contract and
 * the documentation of NSDraggingSession, NSDraggingItem, NSDraggingInfo
 * and NSPasteboardItemDataProvider.
 *
 *   DragTest -mode source   a window whose view starts a drag of three
 *                           items when the mouse goes down in it: two file
 *                           URLs and an NSPasteboardItem with a string and
 *                           a type its data provider gives when asked
 *   DragTest -mode dest     a window whose view takes the drop and walks
 *                           its items
 *   DragTest -drag X1 Y1 X2 Y2
 *                           the mouse: down at X1 Y1, dragged to X2 Y2,
 *                           up (screen points from the top left)
 *
 * Each app prints "ready mode=M pid=P at X Y" (its view's center, in the
 * same points) and then one line per thing it sees.
 */

#import <AppKit/AppKit.h>
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <unistd.h>

#define kLaterType @"org.minkar.test.drag.later"

static void say(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    printf("%s\n", [line UTF8String]);
    fflush(stdout);
}

static NSString *mode = @"source";

static NSString *describe(id object)
{
    if ([object isKindOfClass:[NSURL class]])
        return [object isFileURL] ? [object path] : [object absoluteString];
    if ([object isKindOfClass:[NSPasteboardItem class]])
        return [NSString stringWithFormat:@"item[%@]", [[object types] componentsJoinedByString:@","]];
    return [object description];
}

/* ---- The source ---- */

@interface SourceView : NSView <NSDraggingSource, NSPasteboardItemDataProvider>
@property (strong) NSPasteboardItem *third;
@property int asked;
@end

@implementation SourceView

- (void)drawRect:(NSRect)rect
{
    [[NSColor colorWithCalibratedRed:0.6 green:0.8 blue:1 alpha:1] set];
    NSRectFill([self bounds]);
}

- (NSImage *)swatch:(NSColor *)color
{
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(32, 32)];
    [image lockFocus];
    [color set];
    NSRectFill(NSMakeRect(0, 0, 32, 32));
    [image unlockFocus];
    return image;
}

- (void)mouseDown:(NSEvent *)event
{
    NSPoint at = [self convertPoint:[event locationInWindow] fromView:nil];
    NSMutableArray *items = [NSMutableArray array];
    NSArray *writers = @[ [NSURL fileURLWithPath:@"/tmp/pasteboard-items/one.txt"],
        [NSURL fileURLWithPath:@"/tmp/pasteboard-items/two.txt"] ];

    self.third = [[NSPasteboardItem alloc] init];
    [self.third setString:@"third item" forType:NSPasteboardTypeString];
    [self.third setDataProvider:self forTypes:@[ kLaterType ]];
    writers = [writers arrayByAddingObject:self.third];
    for (NSUInteger i = 0; i < [writers count]; i++) {
        NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:writers[i]];
        [item setDraggingFrame:NSMakeRect(at.x - 16 + 8 * i, at.y - 16, 32, 32)
                      contents:[self swatch:[NSColor grayColor]]];
        [items addObject:item];
    }
    say(@"source begins items=%lu", (unsigned long)[items count]);
    [self beginDraggingSessionWithItems:items event:event source:self];
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session
    sourceOperationMaskForDraggingContext:(NSDraggingContext)context
{
    return NSDragOperationCopy;
}

/* As Skim and Firefox do: each item's image set again as the drag begins. */
- (void)draggingSession:(NSDraggingSession *)session willBeginAtPoint:(NSPoint)point
{
    [session enumerateDraggingItemsWithOptions:0 forView:self classes:@[ [NSURL class] ]
        searchOptions:@{} usingBlock:^(NSDraggingItem *item, NSInteger idx, BOOL *stop) {
        say(@"source enumerate NSURL idx=%ld %@", (long)idx, describe([item item]));
        [item setDraggingFrame:[item draggingFrame] contents:[self swatch:[NSColor blueColor]]];
    }];
    [session enumerateDraggingItemsWithOptions:0 forView:self classes:@[ [NSPasteboardItem class] ]
        searchOptions:@{} usingBlock:^(NSDraggingItem *item, NSInteger idx, BOOL *stop) {
        say(@"source enumerate NSPasteboardItem idx=%ld %@", (long)idx, describe([item item]));
        if (idx == 1)
            *stop = YES;
    }];
}

- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point
    operation:(NSDragOperation)operation
{
    say(@"source ended operation=%lu asked=%d", (unsigned long)operation, self.asked);
}

- (void)pasteboard:(NSPasteboard *)pasteboard item:(NSPasteboardItem *)item
    provideDataForType:(NSPasteboardType)type
{
    self.asked++;
    say(@"source provider item=%@ type=%@", item == self.third ? @"third" : @"other", type);
    [item setString:@"given by the source" forType:type];
}

@end

/* ---- The destination ---- */

@interface DestView : NSView
@end

@implementation DestView

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame]) != nil)
        [self registerForDraggedTypes:@[ NSPasteboardTypeFileURL, NSPasteboardTypeString,
            NSFilenamesPboardType ]];
    return self;
}

- (void)drawRect:(NSRect)rect
{
    [[NSColor colorWithCalibratedRed:1 green:0.85 blue:0.6 alpha:1] set];
    NSRectFill([self bounds]);
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info
{
    say(@"dest entered");
    return NSDragOperationCopy;
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info
{
    return NSDragOperationCopy;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)info
{
    NSPasteboard *pb = [info draggingPasteboard];
    /* Firefox: the number of items, and each by its index. */
    NSArray *items = [pb pasteboardItems];
    say(@"dest items=%lu", (unsigned long)[items count]);
    for (NSUInteger i = 0; i < [items count]; i++)
        say(@"dest item %lu types=%@", (unsigned long)i, [[items[i] types] componentsJoinedByString:@","]);
    /* iTerm2, TextMate and Skim: the walk with a class, its index and stop. */
    [info enumerateDraggingItemsWithOptions:0 forView:self classes:@[ [NSURL class] ]
        searchOptions:@{} usingBlock:^(NSDraggingItem *item, NSInteger idx, BOOL *stop) {
        say(@"dest enumerate NSURL idx=%ld %@", (long)idx, describe([item item]));
    }];
    [info enumerateDraggingItemsWithOptions:0 forView:self classes:@[ [NSPasteboardItem class] ]
        searchOptions:@{} usingBlock:^(NSDraggingItem *item, NSInteger idx, BOOL *stop) {
        NSPasteboardItem *pi = [item item];
        NSString *later = [[pi types] containsObject:kLaterType] ? [pi stringForType:kLaterType] : nil;
        say(@"dest enumerate NSPasteboardItem idx=%ld %@%@", (long)idx, describe(pi),
            later != nil ? [@" later=" stringByAppendingString:later] : @"");
    }];
    [info enumerateDraggingItemsWithOptions:0 forView:self classes:@[ [NSString class] ]
        searchOptions:@{} usingBlock:^(NSDraggingItem *item, NSInteger idx, BOOL *stop) {
        say(@"dest enumerate NSString idx=%ld", (long)idx);
        if (idx == 1)
            *stop = YES;
    }];
    say(@"dest filenames=%@", [[pb propertyListForType:NSFilenamesPboardType]
        componentsJoinedByString:@" "]);
    say(@"dest dropped");
    return YES;
}

@end

/* ---- The apps ---- */

@interface App : NSObject <NSApplicationDelegate>
@property (strong) NSWindow *window;
@end

@implementation App

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    BOOL source = [mode isEqualToString:@"source"];
    NSRect frame = NSMakeRect(source ? 100 : 520, 300, 320, 220);
    self.window = [[NSWindow alloc] initWithContentRect:frame styleMask:NSTitledWindowMask
        backing:NSBackingStoreBuffered defer:NO];
    [self.window setTitle:source ? @"Drag Source" : @"Drag Destination"];
    NSView *view = source ? [[SourceView alloc] initWithFrame:NSMakeRect(0, 0, 320, 220)] :
        [[DestView alloc] initWithFrame:NSMakeRect(0, 0, 320, 220)];
    [self.window setContentView:view];
    [self.window orderFront:nil];
    if (source) {
        [self.window makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
    }
    NSRect onScreen = [self.window convertRectToScreen:[view convertRect:[view bounds] toView:nil]];
    CGFloat height = NSHeight([[[NSScreen screens] objectAtIndex:0] frame]);
    say(@"ready mode=%@ pid=%d at %.0f %.0f", mode, getpid(), NSMidX(onScreen), height - NSMidY(onScreen));
}

@end

/* The mouse, as a user moves it: down, dragged in steps, up. */
static int drag(double x1, double y1, double x2, double y2)
{
    CGEventRef e = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved, CGPointMake(x1, y1), kCGMouseButtonLeft);
    if (e == NULL)
        return 1;
    CGEventPost(kCGHIDEventTap, e);
    CFRelease(e);
    usleep(300000);
    e = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDown, CGPointMake(x1, y1), kCGMouseButtonLeft);
    CGEventPost(kCGHIDEventTap, e);
    CFRelease(e);
    usleep(500000);
    for (int i = 1; i <= 40; i++) {
        CGPoint p = CGPointMake(x1 + (x2 - x1) * i / 40, y1 + (y2 - y1) * i / 40);
        e = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDragged, p, kCGMouseButtonLeft);
        CGEventPost(kCGHIDEventTap, e);
        CFRelease(e);
        usleep(50000);
    }
    /* A moment over the destination, as a user's hand stops. */
    for (int i = 0; i < 6; i++) {
        e = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDragged, CGPointMake(x2, y2), kCGMouseButtonLeft);
        CGEventPost(kCGHIDEventTap, e);
        CFRelease(e);
        usleep(150000);
    }
    e = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseUp, CGPointMake(x2, y2), kCGMouseButtonLeft);
    CGEventPost(kCGHIDEventTap, e);
    CFRelease(e);
    return 0;
}

int main(int argc, char *argv[])
{
    @autoreleasepool {
        if (argc == 6 && strcmp(argv[1], "-drag") == 0)
            return drag(atof(argv[2]), atof(argv[3]), atof(argv[4]), atof(argv[5]));
        for (int i = 1; i + 1 < argc; i++)
            if (strcmp(argv[i], "-mode") == 0)
                mode = [NSString stringWithUTF8String:argv[i + 1]];
        [NSApplication sharedApplication];
        App *app = [[App alloc] init];
        [NSApp setDelegate:app];
        [NSApp run];
    }
    return 0;
}
