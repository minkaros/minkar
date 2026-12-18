/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors
                 2009 Markus Hitter <mah@jump-ing.de>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSControl.h>
#import <AppKit/NSImageCell.h>

@class NSColor;

@interface NSImageView : NSControl {
    id _target;
    SEL _action;
    NSColor *_contentTintColor;
}

/* An image view without a frame, scaled proportionally down, sized to
   the image. */
+ (instancetype)imageViewWithImage:(NSImage *)image;

@property BOOL allowsCutCopyPaste;
@property BOOL animates;
@property (strong) NSImage *image;
@property NSImageAlignment imageAlignment;
@property NSImageFrameStyle imageFrameStyle;
@property NSImageScaling imageScaling;
- (BOOL)isEditable;
- (void)setAllowsCutCopyPaste:(BOOL)allow;
- (void)setAnimates:(BOOL)flag;
- (void)setEditable:(BOOL)flag;
- (void)setImage:(NSImage *)image;
- (void)setImageAlignment:(NSImageAlignment)alignment;
- (void)setImageFrameStyle:(NSImageFrameStyle)frameStyle;
- (void)setImageScaling:(NSImageScaling)scaling;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isEditable) BOOL editable;

/* The color a template image is drawn in (API 10.14); nil draws it as
   it is. */
@property (copy) NSColor *contentTintColor;
@end
