/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSControl.h>

@class NSColor;

/* API 22: the color well's look. Its constants' values have no public
   source yet (UNSOURCED): the value an app sets is kept, and the well is
   drawn as before. */
typedef NSInteger NSColorWellStyle API_AVAILABLE(macos(13.0));

@interface NSColorWell : NSControl {
    NSColor *_color;
    id _target;
    SEL _action;
    BOOL _isEnabled;
    BOOL _isContinuous;
    BOOL _isBordered;
    BOOL _isActive;
    BOOL _notifyingColorPanel;
    BOOL _supportsAlpha;
    BOOL _supportsAlphaSet;
}

@property (strong) NSColor *color;
- (BOOL)isBordered;
@property (readonly, getter=isActive) BOOL active;

- (void)setColor:(NSColor *)color;
- (void)setBordered:(BOOL)flag;

- (void)activate:(BOOL)exclusive;
- (void)deactivate;

- (void)drawWellInside:(NSRect)rect;

- (void)takeColorFrom:sender;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isBordered) BOOL bordered;

/* Whether the color panel shows opacity while the well is active
   (API 24). Until it is set, the well leaves the panel as it is and
   reports the panel's setting. */
@property BOOL supportsAlpha;
@end

@interface NSColorWell (MinkarColorWellStyle)
@property NSColorWellStyle colorWellStyle API_AVAILABLE(macos(13.0));
@end
