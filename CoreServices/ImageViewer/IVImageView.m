/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "IVImageView.h"
#import "IVDocument.h"

@implementation IVImageView

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame]))
        _scale = 1;
    return self;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (BOOL)isOpaque
{
    return YES;
}

- (NSSize)scaledSize
{
    NSSize shown = [_document shownSize];
    return NSMakeSize(round(shown.width * _scale), round(shown.height * _scale));
}

- (void)fitFrame
{
    NSSize scaled = [self scaledSize];
    NSSize clip = [[self superview] bounds].size;

    [self setFrameSize:NSMakeSize(MAX(scaled.width, clip.width), MAX(scaled.height, clip.height))];
    [self setNeedsDisplay:YES];
}

- (void)setScale:(CGFloat)scale
{
    _scale = scale;
    [self fitFrame];
}

- (NSRect)imageRect
{
    NSSize scaled = [self scaledSize];
    NSRect bounds = [self bounds];

    return NSMakeRect(floor((NSWidth(bounds) - scaled.width) / 2), floor((NSHeight(bounds) - scaled.height) / 2),
        scaled.width, scaled.height);
}

- (void)drawRect:(NSRect)dirty
{
    [[NSColor windowBackgroundColor] setFill];
    NSRectFill(dirty);
    if ([_document image] == NULL)
        return;
    NSRect r = [self imageRect];
    CGContextRef context = [[NSGraphicsContext currentContext] graphicsPort];
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, NSMinX(r), NSMinY(r));
    CGContextScaleCTM(context, _scale, _scale);
    CGContextSetInterpolationQuality(context, _scale < 1 ? kCGInterpolationHigh : kCGInterpolationNone);
    [_document drawInContext:context];
    CGContextRestoreGState(context);
}

- (void)keyDown:(NSEvent *)event
{
    NSString *chars = [event charactersIgnoringModifiers];
    unichar c = [chars length] ? [chars characterAtIndex:0] : 0;

    if (([event modifierFlags] & (NSCommandKeyMask | NSControlKeyMask | NSAlternateKeyMask)) == 0) {
        if (c == NSRightArrowFunctionKey || c == NSDownArrowFunctionKey) {
            [_navigation showImageAtOffset:1];
            return;
        }
        if (c == NSLeftArrowFunctionKey || c == NSUpArrowFunctionKey) {
            [_navigation showImageAtOffset:-1];
            return;
        }
    }
    [super keyDown:event];
}

@end
