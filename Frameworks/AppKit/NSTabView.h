/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSCell.h>
#import <AppKit/NSView.h>

@class NSTabViewItem, NSFont;

typedef enum {
    NSTopTabsBezelBorder,
    NSLeftTabsBezelBorder,
    NSBottomTabsBezelBorder,
    NSRightTabsBezelBorder,
    NSNoTabsBezelBorder,
    NSNoTabsLineBorder,
    NSNoTabsNoBorder
} NSTabViewType;

/* API 20 (10.12 in the public documentation): the tab type split in two. */
typedef NS_ENUM(NSUInteger, NSTabPosition) {
    NSTabPositionNone = 0,
    NSTabPositionTop = 1,
    NSTabPositionLeft = 2,
    NSTabPositionBottom = 3,
    NSTabPositionRight = 4,
};

typedef NS_ENUM(NSUInteger, NSTabViewBorderType) {
    NSTabViewBorderTypeNone = 0,
    NSTabViewBorderTypeLine = 1,
    NSTabViewBorderTypeBezel = 2,
};

@interface NSTabView : NSView {
    NSMutableArray *_items;
    NSTabViewItem *_selectedItem;
    NSFont *_font;
    NSTabViewType _type;
    BOOL _allowsTruncatedLabels;
    id _delegate;
    BOOL _drawsBackground;
    NSControlSize _controlSize;
}

@property (assign) id delegate;

@property (readonly) NSSize minimumSize;
@property (readonly) NSRect contentRect;

@property (strong) NSFont *font;
@property NSTabViewType tabViewType;
@property BOOL drawsBackground;
@property BOOL allowsTruncatedLabels;
@property NSControlSize controlSize;
@property NSTabPosition tabPosition;
@property NSTabViewBorderType tabViewBorderType;

- (void)setDelegate:delegate;
- (void)setFont:(NSFont *)font;
- (void)setTabViewType:(NSTabViewType)type;
- (void)setDrawsBackground:(BOOL)flag;
- (void)setAllowsTruncatedLabels:(BOOL)flag;

@property (readonly) NSInteger numberOfTabViewItems;
@property (readonly, strong) NSArray *tabViewItems;
- (NSTabViewItem *)tabViewItemAtIndex:(NSInteger)index;
- (NSTabViewItem *)tabViewItemAtPoint:(NSPoint)point;
- (NSInteger)indexOfTabViewItem:(NSTabViewItem *)item;
- (NSInteger)indexOfTabViewItemWithIdentifier:identifier;

- (void)addTabViewItem:(NSTabViewItem *)item;
- (void)removeTabViewItem:(NSTabViewItem *)item;
- (void)insertTabViewItem:(NSTabViewItem *)item atIndex:(NSInteger)index;

@property (readonly, strong) NSTabViewItem *selectedTabViewItem;
- (void)selectTabViewItem:(NSTabViewItem *)item;
- (void)selectTabViewItemAtIndex:(NSInteger)index;
- (void)selectTabViewItemWithIdentifier:identifier;
- (void)selectFirstTabViewItem:sender;
- (void)selectLastTabViewItem:sender;
- (void)selectNextTabViewItem:sender;
- (void)selectPreviousTabViewItem:sender;
- (void)takeSelectedTabViewItemFromSender:sender;

- (void)_itemViewDidChange:(NSTabViewItem *)item;

@end

/* The formal protocol of API 19 (all optional), beside the informal one. */
@protocol NSTabViewDelegate <NSObject>
@optional
- (BOOL)tabView:(NSTabView *)tabView shouldSelectTabViewItem:(NSTabViewItem *)item;
- (void)tabView:(NSTabView *)tabView willSelectTabViewItem:(NSTabViewItem *)item;
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item;
- (void)tabViewDidChangeNumberOfTabViewItems:(NSTabView *)tabView;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSTabView_delegate)
- (void)tabViewDidChangeNumberOfTabViewItems:(NSTabView *)tabView;

- (BOOL)tabView:(NSTabView *)tabView shouldSelectTabViewItem:(NSTabViewItem *)item;
- (void)tabView:(NSTabView *)tabView willSelectTabViewItem:(NSTabViewItem *)item;
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item;
@end
#endif
