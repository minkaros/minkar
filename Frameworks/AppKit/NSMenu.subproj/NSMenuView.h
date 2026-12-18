/*
 * Copyright (C) 2024 Zoe Knox <zoe@ravynsoft.com>
 * Contains code Copyright (c) 2006-2007 Christopher J. W. Lloyd
 * Modifications Copyright (c) 2026 The Minkar contributors
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */

#import <AppKit/AppKit.h>
#import <AppKit/NSGraphicsStyle.h>

@interface NSMenu(NSMenuViews)
-(NSString *)_name;
-(BOOL)_sendActionOfItem:(NSMenuItem *)item;
-(NSMenuItem *)_popUpAtScreenPoint:(NSPoint)screenPoint positioning:(NSMenuItem *)positioned
    event:(NSEvent *)event startedOpen:(BOOL)startedOpen minimumWidth:(CGFloat)minimumWidth
    flips:(BOOL)flips perform:(BOOL)perform;
/* Items now, or a delegate that fills it as it opens (an empty submenu
   such as Recent Items still has its arrow and opens). */
-(BOOL)_hasItemsToShow;
/* Filled by its delegate when empty; YES with items. */
-(BOOL)_fillToOpen;
@end

/* An item's height in the menu bar and in menus. SHORTCUT(Phase 5): the
 * look of SystemUIServer's menus, kept until Atlas's design; taken in
 * WS4b. */
#define kNSMenuItemHeight	22

@interface NSMenuView : NSView {
    NSWindow *_menuWindow;
    NSUInteger _selectedItemIndex;
    NSMutableArray *_visibleArray;
    /* Minkar: each visible item's top in the menu's content (one more for
       its end), measured once; the content's height, and how far it is
       scrolled when it is taller than the screen. */
    CGFloat *_itemTops;
    NSUInteger _itemTopsCount;
    CGFloat _contentHeight;
    CGFloat _scrollOffset;
    /* Minkar: a callout's arrow (the Dock's menus) at the bottom edge,
       its tip this far from the left; 0, none. */
    CGFloat _calloutTipX;
    BOOL _stateColumn;      /* some item shows a state (a check mark) */
}

-initWithMenu:(NSMenu *)menu;
/* The arrow under a callout, its tip at x (0: none). */
-(void)_setCalloutTipX:(CGFloat)x;
/* The callout's outline (its surface and arrow), in the view's coordinates. */
-(NSBezierPath *)_calloutOutline;
@property (readonly, strong) NSArray *itemArray;
@property (readonly, strong) NSArray *visibleItemArray;
-(NSSize)sizeForMenuItemImage:(NSMenuItem *)item;
-(NSSize)sizeForMenuItems:(NSArray *)items;
-(void)positionBranchForSelectedItem:(NSWindow *)branch screen:(NSScreen *)screen;
-(NSMenuView *)viewAtSelectedIndexPositionOnScreen:(NSScreen *)screen;
-(NSUInteger)itemIndexAtPoint:(NSPoint)point;
@property NSUInteger selectedItemIndex;
-(void)setSelectedItemIndex:(NSUInteger)itemIndex;
-(void)mouseDown:(NSEvent *)event;
-(NSMenuItem *)trackForEvent:(NSEvent *)event;
/* NO here, YES for the menu bar, whose items run left to right. */
-(BOOL)_isMenuBar;
/* Tracks the menus from here and sends the chosen item's action (see
   _trackForEvent:selecting:startedOpen:); the item chosen, or nil. */
-(NSMenuItem *)_trackAndPerform:(NSEvent *)event selecting:(NSUInteger)selecting startedOpen:(BOOL)startedOpen;
-(NSMenuItem *)_trackForEvent:(NSEvent *)event selecting:(NSUInteger)selecting startedOpen:(BOOL)startedOpen;
-(NSMenuItem *)_trackMenus:(NSEvent *)event selecting:(NSUInteger)selecting startedOpen:(BOOL)startedOpen;
/* Control-F2: from the keyboard, the first item selected. */
-(void)_trackFromKeyboard;
/* How far below the menu's top the item's top is, in points. */
-(CGFloat)_topOfItemAtIndex:(NSUInteger)index;
/* A menu taller than the room it has is cut to that height and scrolls:
   arrows at its top and bottom, the pointer over them, the wheel, the
   keyboard. */
-(void)_fitToHeight:(CGFloat)height;
-(BOOL)_isScrollable;
-(void)_setScrollOffset:(CGFloat)offset;
-(CGFloat)_scrollOffset;
-(CGFloat)_maximumScrollOffset;
/* Scrolls one step when the point (the view's) is over an arrow; YES
   when it scrolled. */
-(BOOL)_scrollAtPoint:(NSPoint)point;
-(void)_scrollByWheel:(CGFloat)deltaY;
@property (readonly, strong) NSMenuItem *itemAtSelectedIndex;
-(void)setWindow:(NSWindow *)window;

@end

/* A menu's own surface and edge colors, its supermenus' or the
   appearance's (NSMenu.m). */
@interface NSMenu (NSMenuColors)
-(void)_setBackgroundColor:(NSColor *)color frameColor:(NSColor *)frame;
-(NSColor *)_effectiveBackgroundColor;
-(NSColor *)_effectiveFrameColor;
@end
