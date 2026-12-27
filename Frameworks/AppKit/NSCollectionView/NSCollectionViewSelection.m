// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/* A collection view's selection made by the user, with the mouse and the
   keyboard, as the collection view's documentation describes it (API 10.5
   and 10.11), for both its forms (content and itemPrototype, or a data
   source):

   - Only when it is selectable. A click selects the item under it alone;
     with Command it adds or removes that item; with Shift it adds the items
     from the last one clicked to it; in the empty space it empties the
     selection, and a drag there draws a rubber band that selects the items
     it touches (with Shift added to the selection, with Command toggled).
     Without multiple selection one item at most is selected; without empty
     selection the user cannot leave none selected.
   - The arrow keys select the next item that way, with Shift extending the
     selection from where it started; Command-A selects every item
     (selectAll:, deselectAll: as actions).
   - While the mouse is down the items about to be selected or deselected
     are highlighted (highlightState), each change asked of and told to the
     delegate (shouldChangeItemsAtIndexPaths:toHighlightState:,
     didChangeItemsAtIndexPaths:toHighlightState:). When it comes up the
     highlights go back to none, then the deselections and the selections
     are asked (shouldDeselectItemsAtIndexPaths:,
     shouldSelectItemsAtIndexPaths:; the delegate may return fewer) and
     told (didDeselectItemsAtIndexPaths:, didSelectItemsAtIndexPaths:), in
     that order. A selection made by the program tells the delegate
     nothing. */

#import <AppKit/NSCollectionView.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSBezierPath.h>
#import <Foundation/Foundation.h>
#include <math.h>

#import "NSCollectionViewPrivate.h"

/* The rubber band, over the items. */
@interface _NSCollectionViewMarquee : NSView
@end

@implementation _NSCollectionViewMarquee

- (BOOL)isFlipped {
    return YES;
}

- (NSView *)hitTest:(NSPoint)point {
    return nil;
}

- (void)drawRect:(NSRect)rect {
    NSColor *color = [NSColor selectedContentBackgroundColor];
    NSRect bounds = NSInsetRect([self bounds], 0.5, 0.5);

    [[color colorWithAlphaComponent:0.2] setFill];
    NSRectFill([self bounds]);
    [[color colorWithAlphaComponent:0.8] setStroke];
    [NSBezierPath strokeRect:bounds];
}

@end

static id delegateOf(NSCollectionView *self) {
    return NSCollectionViewStateOf(self)->_delegate;
}

static void setPath(NSIndexPath **slot, NSIndexPath *path) {
    [path retain];
    [*slot release];
    *slot = path;
}

static NSMutableSet *minus(NSSet *a, NSSet *b) {
    NSMutableSet *result = [NSMutableSet setWithSet:a];

    [result minusSet:b];
    return result;
}

/* ---- Highlights ---- */

static void changeHighlight(NSCollectionView *self, NSSet *paths, NSCollectionViewItemHighlightState state) {
    _NSCollectionViewDataSourceState *s = NSCollectionViewStateOf(self);
    id delegate = delegateOf(self);

    if ([paths count] == 0)
        return;
    if ([delegate respondsToSelector:@selector(collectionView:shouldChangeItemsAtIndexPaths:toHighlightState:)])
        paths = [delegate collectionView:self shouldChangeItemsAtIndexPaths:paths toHighlightState:state];
    if ([paths count] == 0)
        return;
    paths = [[paths copy] autorelease];
    [s->_highlightedForSelection minusSet:paths];
    [s->_highlightedForDeselection minusSet:paths];
    if (state == NSCollectionViewItemHighlightForSelection)
        [s->_highlightedForSelection unionSet:paths];
    else if (state == NSCollectionViewItemHighlightForDeselection)
        [s->_highlightedForDeselection unionSet:paths];
    for (NSIndexPath *path in paths) {
        NSCollectionViewItem *item = [self itemAtIndexPath:path];

        if (item != nil && [item highlightState] != state)
            [item setHighlightState:state];
    }
    if ([delegate respondsToSelector:@selector(collectionView:didChangeItemsAtIndexPaths:toHighlightState:)])
        [delegate collectionView:self didChangeItemsAtIndexPaths:paths toHighlightState:state];
}

/* The items highlighted for the selection proposed, from the one there
   was when the mouse went down. */
static void highlightProposal(NSCollectionView *self, NSSet *original, NSSet *proposed) {
    _NSCollectionViewDataSourceState *s = NSCollectionViewStateOf(self);
    NSSet *forSelection = minus(proposed, original);
    NSSet *forDeselection = minus(original, proposed);
    NSMutableSet *none = minus(s->_highlightedForSelection, forSelection);

    [none unionSet:minus(s->_highlightedForDeselection, forDeselection)];
    changeHighlight(self, none, NSCollectionViewItemHighlightNone);
    changeHighlight(self, minus(forSelection, s->_highlightedForSelection), NSCollectionViewItemHighlightForSelection);
    changeHighlight(self, minus(forDeselection, s->_highlightedForDeselection), NSCollectionViewItemHighlightForDeselection);
}

/* ---- Selecting ---- */

/* Asked of the delegate, made, and told to it: first what leaves the
   selection, then what comes into it. */
static void selectAsUser(NSCollectionView *self, NSSet *toDeselect, NSSet *toSelect) {
    id delegate = delegateOf(self);

    if ([toDeselect count] > 0) {
        if ([delegate respondsToSelector:@selector(collectionView:shouldDeselectItemsAtIndexPaths:)])
            toDeselect = [delegate collectionView:self shouldDeselectItemsAtIndexPaths:toDeselect];
        if ([toDeselect count] > 0) {
            toDeselect = [[toDeselect copy] autorelease];
            [self setSelectionIndexPaths:minus([self selectionIndexPaths], toDeselect)];
            if ([delegate respondsToSelector:@selector(collectionView:didDeselectItemsAtIndexPaths:)])
                [delegate collectionView:self didDeselectItemsAtIndexPaths:toDeselect];
        }
    }
    if ([toSelect count] > 0) {
        if ([delegate respondsToSelector:@selector(collectionView:shouldSelectItemsAtIndexPaths:)])
            toSelect = [delegate collectionView:self shouldSelectItemsAtIndexPaths:toSelect];
        if ([toSelect count] > 0) {
            NSMutableSet *selection;

            toSelect = [[toSelect copy] autorelease];
            if ([self allowsMultipleSelection])
                selection = [NSMutableSet setWithSet:[self selectionIndexPaths]];
            else {
                selection = [NSMutableSet set];
                toSelect = [NSSet setWithObject:[toSelect anyObject]];
            }
            [selection unionSet:toSelect];
            [self setSelectionIndexPaths:selection];
            if ([delegate respondsToSelector:@selector(collectionView:didSelectItemsAtIndexPaths:)])
                [delegate collectionView:self didSelectItemsAtIndexPaths:toSelect];
        }
    }
}

/* When the mouse comes up: the highlights back to none, then the
   selection as they were. */
static void commitHighlights(NSCollectionView *self) {
    _NSCollectionViewDataSourceState *s = NSCollectionViewStateOf(self);
    NSSet *toSelect = [[s->_highlightedForSelection copy] autorelease];
    NSSet *toDeselect = [[s->_highlightedForDeselection copy] autorelease];
    NSMutableSet *all = [NSMutableSet setWithSet:toSelect];

    [all unionSet:toDeselect];
    changeHighlight(self, all, NSCollectionViewItemHighlightNone);
    [s->_highlightedForSelection removeAllObjects];
    [s->_highlightedForDeselection removeAllObjects];
    selectAsUser(self, toDeselect, toSelect);
}

/* Without empty selection the user cannot leave none selected. */
static NSSet *allowedProposal(NSCollectionView *self, NSSet *original, NSSet *proposed) {
    if ([proposed count] == 0 && [original count] > 0 && ![self allowsEmptySelection])
        return original;
    if (![self allowsMultipleSelection] && [proposed count] > 1)
        return [NSSet setWithObject:[proposed anyObject]];
    return proposed;
}

/* The items from one to another, in their order, both included. */
static NSSet *itemsBetween(NSCollectionView *self, NSIndexPath *from, NSIndexPath *to) {
    NSArray *paths = [self _allIndexPaths];
    NSUInteger a = [paths indexOfObject:from], b = [paths indexOfObject:to];

    if (a == NSNotFound || b == NSNotFound)
        return [NSSet setWithObject:to];
    return [NSSet setWithArray:[paths subarrayWithRange:NSMakeRange(MIN(a, b), (MAX(a, b) - MIN(a, b)) + 1)]];
}

@implementation NSCollectionView (NSCollectionViewUserSelection)

- (BOOL)acceptsFirstResponder {
    return [self isSelectable];
}

- (void)mouseDown:(NSEvent *)event {
    _NSCollectionViewDataSourceState *s = NSCollectionViewStateOf(self);
    NSUInteger flags = [event modifierFlags];
    BOOL toggle = (flags & NSCommandKeyMask) != 0;
    BOOL extend = !toggle && (flags & NSShiftKeyMask) != 0 && [self allowsMultipleSelection];
    NSPoint start = [self convertPoint:[event locationInWindow] fromView:nil];
    NSIndexPath *path;
    NSSet *original, *proposed;

    if (![self isSelectable]) {
        [super mouseDown:event];
        return;
    }
    [[self window] makeFirstResponder:self];
    path = [self _indexPathForItemAtPoint:start];
    original = [NSSet setWithSet:[self selectionIndexPaths]];
    [s->_highlightedForSelection removeAllObjects];
    [s->_highlightedForDeselection removeAllObjects];

    if (path != nil) {
        if (toggle) {
            if ([original containsObject:path])
                proposed = minus(original, [NSSet setWithObject:path]);
            else if ([self allowsMultipleSelection])
                proposed = [original setByAddingObject:path];
            else
                proposed = [NSSet setWithObject:path];
        } else if (extend) {
            NSMutableSet *set = [NSMutableSet setWithSet:original];

            [set unionSet:itemsBetween(self, (s->_anchor != nil) ? s->_anchor : path, path)];
            proposed = set;
        } else
            proposed = [NSSet setWithObject:path];
        if (!extend)
            setPath(&s->_anchor, path);
        setPath(&s->_cursor, path);
    } else
        proposed = (toggle || extend) ? original : [NSSet set];
    highlightProposal(self, original, allowedProposal(self, original, proposed));

    if (path == nil && [self allowsMultipleSelection]) {
        /* The rubber band. */
        NSSet *base = (toggle || extend) ? original : [NSSet set];

        for (;;) {
            NSEvent *next = [[self window] nextEventMatchingMask:NSLeftMouseUpMask | NSLeftMouseDraggedMask];
            NSPoint point = [self convertPoint:[next locationInWindow] fromView:nil];
            NSRect band = NSMakeRect(MIN(start.x, point.x), MIN(start.y, point.y), fabs(point.x - start.x), fabs(point.y - start.y));
            NSSet *touched;
            NSMutableSet *set;

            if ([next type] == NSLeftMouseUp)
                break;
            [self autoscroll:next];
            if (s->_marquee == nil)
                s->_marquee = [[_NSCollectionViewMarquee alloc] initWithFrame:band];
            if ([s->_marquee superview] != self)
                [self addSubview:s->_marquee];
            [s->_marquee setFrame:band];
            [self setNeedsDisplayInRect:NSInsetRect(NSUnionRect(band, [s->_marquee frame]), -2, -2)];
            touched = [self _indexPathsOfItemsInRect:band];
            set = [NSMutableSet setWithSet:base];
            if (toggle)
                for (NSIndexPath *each in touched) {
                    if ([base containsObject:each])
                        [set removeObject:each];
                    else
                        [set addObject:each];
                }
            else
                [set unionSet:touched];
            highlightProposal(self, original, allowedProposal(self, original, set));
        }
        if ([s->_marquee superview] != nil) {
            [self setNeedsDisplayInRect:[s->_marquee frame]];
            [s->_marquee removeFromSuperview];
        }
    } else {
        NSEvent *next;

        do
            next = [[self window] nextEventMatchingMask:NSLeftMouseUpMask | NSLeftMouseDraggedMask];
        while ([next type] != NSLeftMouseUp);
    }
    commitHighlights(self);
}

/* The item next to one, the way an arrow key points: before or after it
   in their order for left and right; for up and down the nearest line of
   items above or below, the item there nearest across. */
- (NSIndexPath *)_indexPathNextTo:(NSIndexPath *)from key:(unichar)key {
    NSArray *paths = [self _allIndexPaths];
    NSUInteger index = [paths indexOfObject:from];
    NSRect frame = [self _frameForItemAtIndexPath:from];
    NSIndexPath *best = nil;
    CGFloat bestLine = 0, bestAcross = 0;

    if (index == NSNotFound)
        return nil;
    if (key == NSLeftArrowFunctionKey)
        return (index > 0) ? [paths objectAtIndex:index - 1] : nil;
    if (key == NSRightArrowFunctionKey)
        return (index + 1 < [paths count]) ? [paths objectAtIndex:index + 1] : nil;
    for (NSIndexPath *path in paths) {
        NSRect other = [self _frameForItemAtIndexPath:path];
        CGFloat line, across;

        if (NSIsEmptyRect(other))
            continue;
        line = (key == NSDownArrowFunctionKey) ? NSMidY(other) - NSMidY(frame) : NSMidY(frame) - NSMidY(other);
        if (line < NSHeight(frame) / 2)
            continue;
        across = fabs(NSMidX(other) - NSMidX(frame));
        if (best == nil || line < bestLine - 0.5 || (fabs(line - bestLine) <= 0.5 && across < bestAcross)) {
            best = path;
            bestLine = line;
            bestAcross = across;
        }
    }
    return best;
}

- (void)keyDown:(NSEvent *)event {
    _NSCollectionViewDataSourceState *s = NSCollectionViewStateOf(self);
    NSString *characters = [event charactersIgnoringModifiers];
    NSUInteger flags = [event modifierFlags];
    unichar key = ([characters length] == 1) ? [characters characterAtIndex:0] : 0;
    BOOL extend = (flags & NSShiftKeyMask) != 0 && [self allowsMultipleSelection];
    NSArray *paths;
    NSIndexPath *from, *to;
    NSSet *original, *proposed;

    if (![self isSelectable] || (key != NSUpArrowFunctionKey && key != NSDownArrowFunctionKey &&
                                 key != NSLeftArrowFunctionKey && key != NSRightArrowFunctionKey)) {
        [super keyDown:event];
        return;
    }
    paths = [self _allIndexPaths];
    if ([paths count] == 0)
        return;
    original = [NSSet setWithSet:[self selectionIndexPaths]];
    from = s->_cursor;
    if (from == nil || ![paths containsObject:from] || ![original containsObject:from]) {
        from = nil;
        for (NSIndexPath *path in paths)
            if ([original containsObject:path]) {
                from = path;
                if (key == NSUpArrowFunctionKey || key == NSLeftArrowFunctionKey)
                    break;
            }
    }
    if (from == nil)
        to = (key == NSDownArrowFunctionKey || key == NSRightArrowFunctionKey) ? [paths objectAtIndex:0] : [paths lastObject];
    else
        to = [self _indexPathNextTo:from key:key];
    if (to == nil)
        return;
    if (extend) {
        if (s->_anchor == nil || ![paths containsObject:s->_anchor])
            setPath(&s->_anchor, (from != nil) ? from : to);
        proposed = itemsBetween(self, s->_anchor, to);
    } else {
        proposed = [NSSet setWithObject:to];
        setPath(&s->_anchor, to);
    }
    setPath(&s->_cursor, to);
    selectAsUser(self, minus(original, proposed), minus(proposed, original));
    [self scrollToItemsAtIndexPaths:[NSSet setWithObject:to] scrollPosition:NSCollectionViewScrollPositionNearestVerticalEdge];
}

/* Command-A selects every item when the collection view has the focus. */
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    NSUInteger flags = [event modifierFlags] & (NSCommandKeyMask | NSShiftKeyMask | NSAlternateKeyMask | NSControlKeyMask);

    if ([event type] == NSKeyDown && flags == NSCommandKeyMask && [self isSelectable] &&
        [[self window] firstResponder] == self && [[event charactersIgnoringModifiers] isEqualToString:@"a"]) {
        [self selectAll:self];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

- (void)selectAll:(id)sender {
    NSSet *original;

    if (![self isSelectable] || ![self allowsMultipleSelection])
        return;
    original = [self selectionIndexPaths];
    selectAsUser(self, [NSSet set], minus([NSSet setWithArray:[self _allIndexPaths]], original));
}

- (void)deselectAll:(id)sender {
    NSSet *original = [self selectionIndexPaths];

    if (![self isSelectable] || [original count] == 0 || ![self allowsEmptySelection])
        return;
    selectAsUser(self, original, [NSSet set]);
}

@end
