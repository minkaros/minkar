/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "IVSlideshow.h"
#import <ImageIO/ImageIO.h>

static const NSTimeInterval kSlideSeconds = 4;

@interface IVSlideView : NSView
@property (nonatomic) CGImageRef image;
@property (nonatomic, weak) IVSlideshow *slideshow;
@end

@interface IVSlideshow ()
- (void)step:(NSInteger)offset;
- (void)togglePause;
@end

/* A borderless window takes the keyboard only if it says it can. */
@interface IVSlideWindow : NSWindow
@end

@implementation IVSlideWindow
- (BOOL)canBecomeKeyWindow
{
    return YES;
}
@end

@implementation IVSlideView

- (void)dealloc
{
    if (_image != NULL)
        CGImageRelease(_image);
}

- (void)setImage:(CGImageRef)image
{
    if (image != NULL)
        CGImageRetain(image);
    if (_image != NULL)
        CGImageRelease(_image);
    _image = image;
    [self setNeedsDisplay:YES];
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (void)drawRect:(NSRect)dirty
{
    [[NSColor blackColor] setFill];
    NSRectFill(dirty);
    if (_image == NULL)
        return;
    NSRect b = [self bounds];
    CGFloat w = CGImageGetWidth(_image), h = CGImageGetHeight(_image);
    CGFloat fit = MIN(NSWidth(b) / w, NSHeight(b) / h);
    CGFloat s = MIN(1, fit);
    CGRect r = CGRectMake(floor((NSWidth(b) - w * s) / 2), floor((NSHeight(b) - h * s) / 2), w * s, h * s);
    CGContextRef context = [[NSGraphicsContext currentContext] graphicsPort];
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextDrawImage(context, r, _image);
}

- (void)keyDown:(NSEvent *)event
{
    NSString *chars = [event charactersIgnoringModifiers];
    unichar c = [chars length] ? [chars characterAtIndex:0] : 0;

    switch (c) {
    case 27:
        [_slideshow stop];
        break;
    case ' ':
        [_slideshow togglePause];
        break;
    case NSRightArrowFunctionKey: case NSDownArrowFunctionKey:
        [_slideshow step:1];
        break;
    case NSLeftArrowFunctionKey: case NSUpArrowFunctionKey:
        [_slideshow step:-1];
        break;
    default:
        [super keyDown:event];
    }
}

- (void)cancelOperation:(id)sender
{
    [_slideshow stop];
}

@end

@implementation IVSlideshow {
    NSWindow *_window;
    IVSlideView *_view;
    NSArray<NSURL *> *_images;
    NSInteger _index;
    NSTimer *_timer;
}

+ (instancetype)sharedSlideshow
{
    static IVSlideshow *shared;
    if (shared == nil)
        shared = [IVSlideshow new];
    return shared;
}

- (BOOL)running
{
    return _window != nil;
}

- (void)showImages:(NSArray<NSURL *> *)images startingAt:(NSURL *)first
{
    if ([images count] == 0)
        return;
    _images = [images copy];
    _index = 0;
    for (NSUInteger i = 0; i < [images count]; i++)
        if ([[[images[i] path] lastPathComponent] isEqualToString:[[first path] lastPathComponent]])
            _index = (NSInteger)i;
    if (_window == nil) {
        NSRect screen = [[NSScreen mainScreen] frame];
        _window = [[IVSlideWindow alloc] initWithContentRect:screen styleMask:NSBorderlessWindowMask
            backing:NSBackingStoreBuffered defer:NO];
        [_window setLevel:NSScreenSaverWindowLevel];
        [_window setBackgroundColor:[NSColor blackColor]];
        [_window setReleasedWhenClosed:NO];
        _view = [[IVSlideView alloc] initWithFrame:[[_window contentView] bounds]];
        [_view setSlideshow:self];
        [_view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [_window setContentView:_view];
    }
    [self show];
    [_window makeKeyAndOrderFront:nil];
    [_window makeFirstResponder:_view];
    [NSCursor setHiddenUntilMouseMoves:YES];
    [self startTimer];
}

- (void)startTimer
{
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:kSlideSeconds target:self selector:@selector(advance:)
        userInfo:nil repeats:YES];
}

- (void)advance:(NSTimer *)timer
{
    [self step:1];
}

- (void)show
{
    NSURL *url = _images[_index];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    CGImageRef image = source != NULL ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;

    [_view setImage:image];
    if (image != NULL)
        CGImageRelease(image);
    if (source != NULL)
        CFRelease(source);
}

- (void)step:(NSInteger)offset
{
    NSInteger count = (NSInteger)[_images count];

    if (count == 0)
        return;
    _index = ((_index + offset) % count + count) % count;
    [self show];
    if (_timer != nil)
        [self startTimer];
}

- (void)togglePause
{
    if (_timer != nil) {
        [_timer invalidate];
        _timer = nil;
    } else
        [self startTimer];
}

- (void)stop
{
    [_timer invalidate];
    _timer = nil;
    [_window orderOut:nil];
    _window = nil;
    _view = nil;
}

@end
