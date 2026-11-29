/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "IVWindowController.h"
#import "IVDocument.h"
#import "IVImageView.h"
#import "IVInspector.h"
#import "IVSlideshow.h"
#import <ImageIO/ImageIO.h>

static const CGFloat kMinScale = 1.0 / 32, kMaxScale = 16;

/* The formats Export writes: ImageIO's type and the file's extension. */
static NSArray *exportFormats(void)
{
    return @[ @[ @"PNG", @"public.png", @"png" ], @[ @"JPEG", @"public.jpeg", @"jpg" ],
        @[ @"TIFF", @"public.tiff", @"tiff" ], @[ @"GIF", @"com.compuserve.gif", @"gif" ],
        @[ @"BMP", @"com.microsoft.bmp", @"bmp" ] ];
}

@interface IVWindowController () <IVImageViewNavigation, NSWindowDelegate>
@end

@implementation IVWindowController {
    NSScrollView *_scroll;
    IVImageView *_view;
    NSPopUpButton *_formats;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 360)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window])) {
        [window setMinSize:NSMakeSize(200, 140)];
        [window setDelegate:self];
        _scroll = [[NSScrollView alloc] initWithFrame:[[window contentView] bounds]];
        [_scroll setHasVerticalScroller:YES];
        [_scroll setHasHorizontalScroller:YES];
        [_scroll setBorderType:NSNoBorder];
        [_scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        _view = [[IVImageView alloc] initWithFrame:[[_scroll contentView] bounds]];
        [_view setNavigation:self];
        [_scroll setDocumentView:_view];
        [[window contentView] addSubview:_scroll];
        [window makeFirstResponder:_view];
    }
    return self;
}

- (IVDocument *)imageDocument
{
    return (IVDocument *)[self document];
}

- (void)setDocument:(NSDocument *)document
{
    [super setDocument:document];
    if (document == nil)
        return;
    [_view setDocument:(IVDocument *)document];
    [self fitToScreen];
    [[self window] center];
}

#pragma mark Sizes

- (NSRect)usableScreenFrame
{
    NSScreen *screen = [[self window] screen] ?: [NSScreen mainScreen];
    return NSInsetRect([screen visibleFrame], 20, 20);
}

/* At its own size, or smaller to fit the screen; the window sized to it. */
- (void)fitToScreen
{
    NSSize shown = [[self imageDocument] shownSize];
    NSRect usable = [self usableScreenFrame];
    NSRect frame = [[self window] frameRectForContentRect:NSMakeRect(0, 0, 100, 100)];
    CGFloat chromeH = NSHeight(frame) - 100;
    CGFloat scale = 1;

    if (shown.width > 0 && shown.height > 0) {
        CGFloat fit = MIN(NSWidth(usable) / shown.width, (NSHeight(usable) - chromeH) / shown.height);
        scale = MIN(1, fit);
    }
    [_view setScale:scale];
    [self sizeWindowToImage];
}

/* The window around the image at its scale, within the screen, its top
 * left corner kept. */
- (void)sizeWindowToImage
{
    NSWindow *window = [self window];
    NSSize shown = [[self imageDocument] shownSize];
    NSRect usable = [self usableScreenFrame];
    NSSize content = NSMakeSize(MAX(200, round(shown.width * [_view scale])), MAX(140, round(shown.height * [_view scale])));
    NSRect old = [window frame];
    NSRect frame = [window frameRectForContentRect:NSMakeRect(0, 0, content.width, content.height)];

    frame.size.width = MIN(NSWidth(frame), NSWidth(usable));
    frame.size.height = MIN(NSHeight(frame), NSHeight(usable));
    frame.origin = NSMakePoint(NSMinX(old), NSMaxY(old) - NSHeight(frame));
    if (NSMinY(frame) < NSMinY(usable))
        frame.origin.y = NSMinY(usable);
    if (NSMaxX(frame) > NSMaxX(usable))
        frame.origin.x = MAX(NSMinX(usable), NSMaxX(usable) - NSWidth(frame));
    [window setFrame:frame display:YES];
    [self updateScrollers];
    [[IVInspector sharedInspector] update];
}

/* Scroll bars only for an image larger than the window: one that fits
 * exactly would otherwise get both, each bar taking the other's room. */
- (void)updateScrollers
{
    NSSize shown = [[self imageDocument] shownSize];
    NSSize content = [[[self window] contentView] bounds].size;
    BOOL wide = round(shown.width * [_view scale]) > content.width;
    BOOL tall = round(shown.height * [_view scale]) > content.height;

    [_scroll setHasHorizontalScroller:wide || (tall && round(shown.width * [_view scale]) > content.width - 15)];
    [_scroll setHasVerticalScroller:tall || (wide && round(shown.height * [_view scale]) > content.height - 15)];
    [_view fitFrame];
}

- (void)windowDidResize:(NSNotification *)note
{
    [self updateScrollers];
}

- (void)windowDidBecomeMain:(NSNotification *)note
{
    [[IVInspector sharedInspector] update];
}

- (void)setScale:(CGFloat)scale
{
    [_view setScale:MIN(kMaxScale, MAX(kMinScale, scale))];
    [self sizeWindowToImage];
}

- (void)zoomIn:(id)sender
{
    [self setScale:[_view scale] * M_SQRT2];
}

- (void)zoomOut:(id)sender
{
    [self setScale:[_view scale] / M_SQRT2];
}

- (void)actualSize:(id)sender
{
    [self setScale:1];
}

- (void)zoomToFit:(id)sender
{
    NSSize shown = [[self imageDocument] shownSize];
    if (shown.width > 0 && shown.height > 0) {
        NSSize content = [[[self window] contentView] bounds].size;
        [_view setScale:MIN(content.width / shown.width, content.height / shown.height)];
        [self updateScrollers];
        [[IVInspector sharedInspector] update];
    }
}

#pragma mark Turns and flips

- (void)turnBy:(int)turns
{
    IVDocument *doc = [self imageDocument];

    [doc setQuarterTurns:[doc quarterTurns] + turns];
    [self sizeWindowToImage];
}

- (void)rotateLeft:(id)sender
{
    [self turnBy:-1];
}

- (void)rotateRight:(id)sender
{
    [self turnBy:1];
}

- (void)flipHorizontal:(id)sender
{
    [[self imageDocument] setFlippedHorizontally:![[self imageDocument] flippedHorizontally]];
    [_view setNeedsDisplay:YES];
}

- (void)flipVertical:(id)sender
{
    [[self imageDocument] setFlippedVertically:![[self imageDocument] flippedVertically]];
    [_view setNeedsDisplay:YES];
}

#pragma mark The folder's images

- (void)showImageAtOffset:(NSInteger)offset
{
    IVDocument *doc = [self imageDocument];
    NSArray *images = [doc imagesInFolder];
    NSUInteger here = [images indexOfObject:[[doc fileURL] URLByStandardizingPath]];

    if ([images count] < 2)
        return;
    if (here == NSNotFound) {
        for (NSUInteger i = 0; i < [images count]; i++)
            if ([[[images[i] path] lastPathComponent] isEqualToString:[[[doc fileURL] path] lastPathComponent]])
                here = i;
    }
    if (here == NSNotFound)
        here = 0;
    NSInteger count = (NSInteger)[images count];
    NSInteger next = (((NSInteger)here + offset) % count + count) % count;
    NSError *error = nil;
    if (![doc showContentsOfURL:images[next] error:&error]) {
        NSBeep();
        return;
    }
    [self fitToScreen];
}

- (void)nextImage:(id)sender
{
    [self showImageAtOffset:1];
}

- (void)previousImage:(id)sender
{
    [self showImageAtOffset:-1];
}

#pragma mark Copy, export, print

- (void)copy:(id)sender
{
    CGImageRef shown = [[self imageDocument] createShownImage];
    if (shown == NULL)
        return;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:shown];
    CGImageRelease(shown);
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes:@[ NSTIFFPboardType, NSPasteboardTypePNG ] owner:nil];
    [pb setData:[rep TIFFRepresentation] forType:NSTIFFPboardType];
    NSData *png = [rep representationUsingType:NSPNGFileType properties:@{}];
    if (png != nil)
        [pb setData:png forType:NSPasteboardTypePNG];
}

- (void)exportImage:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    NSString *base = [[[[[self imageDocument] fileURL] path] lastPathComponent] stringByDeletingPathExtension];

    _formats = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 120, 26) pullsDown:NO];
    for (NSArray *format in exportFormats())
        [_formats addItemWithTitle:format[0]];
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 4, 70, 18)];
    [label setStringValue:NSLocalizedString(@"Format:", nil)];
    [label setEditable:NO];
    [label setBordered:NO];
    [label setDrawsBackground:NO];
    [label setAlignment:NSRightTextAlignment];
    NSView *accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 210, 34)];
    [label setFrameOrigin:NSMakePoint(0, 8)];
    [_formats setFrameOrigin:NSMakePoint(78, 4)];
    [accessory addSubview:label];
    [accessory addSubview:_formats];
    [panel setAccessoryView:accessory];
    [panel setNameFieldStringValue:[base stringByAppendingPathExtension:@"png"]];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    NSArray *format = exportFormats()[MAX(0, [_formats indexOfSelectedItem])];
    NSURL *url = [panel URL];
    if (![[[url pathExtension] lowercaseString] isEqualToString:format[2]])
        url = [[url URLByDeletingPathExtension] URLByAppendingPathExtension:format[2]];
    NSError *error = nil;
    if (![self writeShownImageTo:url type:format[1] error:&error])
        [self presentError:error];
}

- (BOOL)writeShownImageTo:(NSURL *)url type:(NSString *)type error:(NSError **)error
{
    CGImageRef shown = [[self imageDocument] createShownImage];
    CGImageDestinationRef dest = shown != NULL
        ? CGImageDestinationCreateWithURL((__bridge CFURLRef)url, (__bridge CFStringRef)type, 1, NULL) : NULL;
    BOOL ok = NO;

    if (dest != NULL) {
        CGImageDestinationAddImage(dest, shown, NULL);
        ok = CGImageDestinationFinalize(dest);
        CFRelease(dest);
    }
    if (shown != NULL)
        CGImageRelease(shown);
    if (!ok && error != NULL)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError
            userInfo:@{ NSLocalizedDescriptionKey: NSLocalizedString(@"The image could not be exported.", nil) }];
    return ok;
}

- (void)printDocument:(id)sender
{
    [[NSPrintOperation printOperationWithView:_view] runOperation];
}

- (void)startSlideshow:(id)sender
{
    IVDocument *doc = [self imageDocument];
    [[IVSlideshow sharedSlideshow] showImages:[doc imagesInFolder] startingAt:[doc fileURL]];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    SEL action = [item action];
    if (action == @selector(nextImage:) || action == @selector(previousImage:))
        return [[[self imageDocument] imagesInFolder] count] > 1;
    if (action == @selector(flipHorizontal:))
        [item setState:[[self imageDocument] flippedHorizontally] ? NSOnState : NSOffState];
    if (action == @selector(flipVertical:))
        [item setState:[[self imageDocument] flippedVertically] ? NSOnState : NSOffState];
    return YES;
}

@end
