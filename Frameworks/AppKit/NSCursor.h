/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSObject.h>
#import <Foundation/NSGeometry.h>
#include <os/availability.h>

@class NSImage, NSColor, NSEvent;

/* A frame's edge or corner, and the ways it can be dragged (API 15). */
typedef NS_OPTIONS(NSUInteger, NSCursorFrameResizePosition) {
    NSCursorFrameResizePositionTop = (1 << 0),
    NSCursorFrameResizePositionLeft = (1 << 1),
    NSCursorFrameResizePositionBottom = (1 << 2),
    NSCursorFrameResizePositionRight = (1 << 3),
    NSCursorFrameResizePositionTopLeft = NSCursorFrameResizePositionTop | NSCursorFrameResizePositionLeft,
    NSCursorFrameResizePositionTopRight = NSCursorFrameResizePositionTop | NSCursorFrameResizePositionRight,
    NSCursorFrameResizePositionBottomLeft = NSCursorFrameResizePositionBottom | NSCursorFrameResizePositionLeft,
    NSCursorFrameResizePositionBottomRight = NSCursorFrameResizePositionBottom | NSCursorFrameResizePositionRight,
};
typedef NS_OPTIONS(NSUInteger, NSCursorFrameResizeDirections) {
    NSCursorFrameResizeDirectionsInward = (1 << 0),
    NSCursorFrameResizeDirectionsOutward = (1 << 1),
    NSCursorFrameResizeDirectionsAll = NSCursorFrameResizeDirectionsInward | NSCursorFrameResizeDirectionsOutward,
};

@interface NSCursor : NSObject <NSCoding> {
    NSImage *_image;
    NSPoint _hotSpot;
    BOOL _isSetOnMouseEntered;
    BOOL _isSetOnMouseExited;
    id _platformCursor;
}

@property (class, readonly, strong) NSCursor *currentCursor;
@property (class, readonly, strong) NSCursor *currentSystemCursor;

@property (class, readonly, strong) NSCursor *arrowCursor;
@property (class, readonly, strong) NSCursor *closedHandCursor;
@property (class, readonly, strong) NSCursor *contextualMenuCursor;
@property (class, readonly, strong) NSCursor *crosshairCursor;
@property (class, readonly, strong) NSCursor *disappearingItemCursor;
@property (class, readonly, strong) NSCursor *IBeamCursor;
@property (class, readonly, strong) NSCursor *openHandCursor;
@property (class, readonly, strong) NSCursor *pointingHandCursor;
@property (class, readonly, strong) NSCursor *resizeDownCursor;
@property (class, readonly, strong) NSCursor *resizeLeftCursor;
@property (class, readonly, strong) NSCursor *resizeLeftRightCursor;
@property (class, readonly, strong) NSCursor *resizeRightCursor;
@property (class, readonly, strong) NSCursor *resizeUpCursor;
@property (class, readonly, strong) NSCursor *resizeUpDownCursor;
@property (class, readonly, strong) NSCursor *IBeamCursorForVerticalLayout;
@property (class, readonly, strong) NSCursor *rowResizeCursor;
@property (class, readonly, strong) NSCursor *columnResizeCursor;
@property (class, readonly, strong) NSCursor *busyButClickableCursor;

+ (NSCursor *)frameResizeCursorFromPosition:(NSCursorFrameResizePosition)position inDirections:(NSCursorFrameResizeDirections)directions;

@property (class, readonly, strong) NSCursor *dragCopyCursor;
@property (class, readonly, strong) NSCursor *dragLinkCursor;
@property (class, readonly, strong) NSCursor *operationNotAllowedCursor;
/* API 24: a magnifying glass with a plus, and with a minus. */
@property (class, readonly, strong) NSCursor *zoomInCursor API_AVAILABLE(macos(15.0));
@property (class, readonly, strong) NSCursor *zoomOutCursor API_AVAILABLE(macos(15.0));

+ (void)hide;
+ (void)unhide;

+ (void)setHiddenUntilMouseMoves:(BOOL)flag;

- initWithImage:(NSImage *)image foregroundColorHint:(NSColor *)foregroundHint backgroundColorHint:(NSColor *)backgroundHint hotSpot:(NSPoint)hotSpot;
- initWithImage:(NSImage *)image hotSpot:(NSPoint)hotSpot;

@property (readonly, strong) NSImage *image;
@property (readonly) NSPoint hotSpot;

@property (readonly, getter=isSetOnMouseEntered) BOOL setOnMouseEntered;
@property (readonly, getter=isSetOnMouseExited) BOOL setOnMouseExited;

- (void)setOnMouseEntered:(BOOL)value;
- (void)setOnMouseExited:(BOOL)value;

- (void)mouseEntered:(NSEvent *)event;
- (void)mouseExited:(NSEvent *)event;

- (void)pop;

- (void)set;

- (void)push;
+ (void)pop;

@end
