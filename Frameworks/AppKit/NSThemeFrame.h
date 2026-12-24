/*
 * Copyright (c) 2006-2007 Christopher J. W. Lloyd
 * Copyright (C) 2024 Zoe Knox <zoe@ravynsoft.com>
 * Modifications Copyright (c) 2026 The Minkar contributors
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to
 * deal in the Software without restriction, including without limitation the
 * rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
 * sell copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 * 
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
 * FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
 * IN THE SOFTWARE.
 */

#import <AppKit/NSView.h>

typedef enum {
    NSWindowNoBorderType = 0,
    NSWindowSheetBorderType,
    NSWindowToolTipBorderType,
} NSWindowBorderType;

@interface NSThemeFrame : NSView {
    NSWindowBorderType _borderType;
    NSRect _closeButtonRect;
    NSRect _miniButtonRect;
    NSRect _zoomButtonRect;
    NSPoint pointer;
    NSRect controls;
    NSView *_titlebarOverlay; /* with a full-size content view */
}

@property NSWindowBorderType windowBorderType;
- (void)setWindowBorderType:(NSWindowBorderType)borderType;
/* The close, minimize and zoom buttons together, in the frame view's
 * coordinates (empty until the frame is drawn). */
- (NSRect)_windowControlsRect;
/* Places the close, minimize and zoom buttons (and the window's standard
 * buttons' frames) for the frame's current size and title bar. */
- (void)_layoutControls;
/* The window's buttons and title, in the frame view's coordinates: drawn
 * by the frame, or above a full-size content view. */
- (void)_drawTitlebarControls;
/* The least frame width for a title bar's buttons and title. */
+ (CGFloat)_minFrameWidthWithTitle:(NSString *)title styleMask:(NSUInteger)styleMask;

@end
