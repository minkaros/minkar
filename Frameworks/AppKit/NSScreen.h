/*
 * Copyright (c) 2006-2007 Christopher J. W. Lloyd
 * Copyright (C) 2022-2025 Zoe Knox <zoe@ravynsoft.com>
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

#import <Foundation/Foundation.h>
#import <AppKit/NSColorSpace.h>
#import <AppKit/NSGraphics.h>

extern NSNotificationName const NSScreenColorSpaceDidChangeNotification NS_SWIFT_NAME(NSScreen.colorSpaceDidChangeNotification);

@interface NSScreen : NSObject

@property(class, strong, readonly) NSScreen *mainScreen;
@property(class, strong, readonly) NSScreen *deepestScreen;
@property(class, copy, readonly) NSArray *screens;
@property(class, readonly) BOOL screensHaveSeparateSpaces;

@property(readonly) NSWindowDepth depth;
@property(strong, readonly) NSColorSpace *colorSpace;
@property(readonly) NSRect frame;
@property(readonly) NSRect visibleFrame;
@property(readonly) const NSWindowDepth *supportedWindowDepths;
@property(copy, readonly) NSDictionary *deviceDescription;
@property(copy, readonly) NSString *localizedName;
@property(readonly) CGFloat backingScaleFactor;
@property(readonly) CGFloat maximumPotentialExtendedDynamicRangeColorComponentValue;
@property(readonly) CGFloat maximumExtendedDynamicRangeColorComponentValue;
@property(readonly) CGFloat maximumReferenceExtendedDynamicRangeColorComponentValue;
/* Minkar (API 21): the parts of the screen that are not covered by its
   hardware (a camera housing). Minkar's screens have none: zero insets and
   empty auxiliary areas, as documented for such screens. */
@property(readonly) NSEdgeInsets safeAreaInsets;
@property(readonly) NSRect auxiliaryTopLeftArea;
@property(readonly) NSRect auxiliaryTopRightArea;
/* Minkar (API 21): the display's refresh. Minkar's displays refresh at a
   fixed rate (the current mode's, 60 Hz when the mode does not say), so
   the minimum and maximum intervals and the granularity are one frame. */
@property(readonly) NSInteger maximumFramesPerSecond;
@property(readonly) NSTimeInterval minimumRefreshInterval;
@property(readonly) NSTimeInterval maximumRefreshInterval;
@property(readonly) NSTimeInterval displayUpdateGranularity;
@property(readonly) NSTimeInterval lastDisplayUpdateTimestamp;

-(NSScreen *)initWithFrame:(NSRect)frame visibleFrame:(NSRect)visibleFrame;
-(BOOL)canRepresentDisplayGamut:(NSDisplayGamut)displayGamut;
-(NSRect)backingAlignedRect:(NSRect)rect options:(NSAlignmentOptions)options;
-(NSRect)convertRectFromBacking:(NSRect)rect;
-(NSRect)convertRectToBacking:(NSRect)rect;

@end

/* Minkar (API 23): a display link at the screen's refresh rate. Add it
   to a run loop to start it. */
@class CADisplayLink;
@interface NSScreen (NSDisplayLink)
- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector API_AVAILABLE(macos(14.0));
@end
