/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * InteractionTest: the cases of group cr/appkit-interaction-1, for
 * interaction-test.sh, written from the group's brief and the
 * documentation of the classes it tries. Selection in a collection view
 * is made with mouse and keyboard events sent to its window, never by
 * calling its methods.
 *
 *   InteractionTest -case NAME      runs a case: collection-mouse,
 *                                   collection-keyboard, collection-delegate,
 *                                   collection-items, text-table,
 *                                   path-control, table-autosave,
 *                                   core-image, object-specifier,
 *                                   dictionary-description
 *   InteractionTest -show NAME      shows a window (collection, table) for
 *                                   a screenshot, for -seconds seconds
 *
 * Each case prints "interaction: CASE passed" or "interaction: CASE
 * FAILED (why)", and "interaction-done" at the end.
 */

#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#include <stdio.h>
#include <stdlib.h>

static NSString *caseName;
static int failures;

static void say(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    printf("%s\n", [line UTF8String]);
    fflush(stdout);
}

static BOOL check(NSString *what, BOOL ok, NSString *detail)
{
    if (ok)
        say(@"interaction: %@ passed", what);
    else {
        say(@"interaction: %@ FAILED (%@)", what, detail);
        failures++;
    }
    return ok;
}

static NSString *indexes(NSIndexSet *set)
{
    NSMutableArray *list = [NSMutableArray array];
    [set enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
        [list addObject:[NSString stringWithFormat:@"%lu", (unsigned long)i]];
    }];
    return [NSString stringWithFormat:@"{%@}", [list componentsJoinedByString:@","]];
}

/* ---- Events ---- */

/* Lets the application handle what is queued. */
static void drain(void)
{
    NSEvent *event;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:0.2];

    while ((event = [NSApp nextEventMatchingMask:NSAnyEventMask untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES]) != nil)
        [NSApp sendEvent:event];
}

static NSEvent *mouse(NSEventType type, NSWindow *window, NSPoint at, NSUInteger flags, NSInteger clicks)
{
    return [NSEvent mouseEventWithType:type location:at modifierFlags:flags timestamp:[[NSProcessInfo processInfo] systemUptime]
                          windowNumber:[window windowNumber] context:nil eventNumber:0 clickCount:clicks pressure:1];
}

/* A click (or a drag through points) at view coordinates: the mouse-up
   (and the drags) are queued, then the mouse-down is sent to the window,
   whose view takes the rest from the queue as a hand would give it. */
static void clickPath(NSView *view, NSArray *points, NSUInteger flags, NSInteger clicks)
{
    NSWindow *window = [view window];
    NSPoint first = [view convertPoint:[[points objectAtIndex:0] pointValue] toView:nil];
    NSUInteger i;

    for (i = 1; i < [points count]; i++)
        [NSApp postEvent:mouse(NSLeftMouseDragged, window, [view convertPoint:[[points objectAtIndex:i] pointValue] toView:nil], flags, 1) atStart:NO];
    [NSApp postEvent:mouse(NSLeftMouseUp, window, [view convertPoint:[[points lastObject] pointValue] toView:nil], flags, clicks) atStart:NO];
    [window sendEvent:mouse(NSLeftMouseDown, window, first, flags, clicks)];
    drain();
}

static void click(NSView *view, NSPoint at, NSUInteger flags)
{
    clickPath(view, @[[NSValue valueWithPoint:at]], flags, 1);
}

static void key(NSWindow *window, unichar character, unsigned short code, NSUInteger flags)
{
    NSString *characters = [NSString stringWithCharacters:&character length:1];
    NSEvent *down = [NSEvent keyEventWithType:NSKeyDown location:NSZeroPoint modifierFlags:flags timestamp:[[NSProcessInfo processInfo] systemUptime]
                                 windowNumber:[window windowNumber] context:nil characters:characters charactersIgnoringModifiers:characters
                                    isARepeat:NO keyCode:code];
    NSEvent *up = [NSEvent keyEventWithType:NSKeyUp location:NSZeroPoint modifierFlags:flags timestamp:[[NSProcessInfo processInfo] systemUptime]
                               windowNumber:[window windowNumber] context:nil characters:characters charactersIgnoringModifiers:characters
                                  isARepeat:NO keyCode:code];

    [NSApp sendEvent:down];
    [NSApp sendEvent:up];
    drain();
}

static NSWindow *newWindow(NSString *title, NSRect frame)
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                     backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:title];
    [window setReleasedWhenClosed:NO];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    drain();
    return window;
}

/* ---- Collection view, legacy form ---- */

@interface LabelItem : NSCollectionViewItem
@end

@implementation LabelItem

- (void)loadView
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 80, 60)];
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(4, 20, 72, 20)];

    [label setEditable:NO];
    [label setSelectable:NO];   /* a label: the click goes on to the item */
    [label setBordered:NO];
    [label setDrawsBackground:NO];
    [label setAlignment:NSCenterTextAlignment];
    [view addSubview:label];
    [self setView:view];
    [self setTextField:label];
}

- (void)setRepresentedObject:(id)object
{
    [super setRepresentedObject:object];
    [self view];
    [[self textField] setStringValue:[object description] ?: @""];
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    [[self view] setWantsLayer:YES];
    [[[self view] layer] setBackgroundColor:selected ? [[NSColor selectedContentBackgroundColor] CGColor] : NULL];
    [[self textField] setTextColor:selected ? [NSColor alternateSelectedControlTextColor] : [NSColor labelColor]];
    [[self view] setNeedsDisplay:YES];
}

@end

static NSArray *numbers(NSUInteger count)
{
    NSMutableArray *list = [NSMutableArray array];
    NSUInteger i;

    for (i = 0; i < count; i++)
        [list addObject:[NSString stringWithFormat:@"%lu", (unsigned long)i]];
    return list;
}

/* A window with a collection of ten items, five a row (80 x 60 each). */
static NSCollectionView *legacyCollection(NSWindow **windowOut)
{
    NSWindow *window = newWindow(@"Collection", NSMakeRect(120, 120, 400, 300));
    NSCollectionView *collection = [[NSCollectionView alloc] initWithFrame:[[window contentView] bounds]];

    [collection setItemPrototype:[[LabelItem alloc] initWithNibName:nil bundle:nil]];
    [collection setMinItemSize:NSMakeSize(80, 60)];
    [collection setMaxItemSize:NSMakeSize(80, 60)];
    [collection setSelectable:YES];
    [collection setAllowsMultipleSelection:YES];
    [[window contentView] addSubview:collection];
    [collection setContent:numbers(10)];
    [window display];
    drain();
    *windowOut = window;
    return collection;
}

static NSPoint centerOf(NSCollectionView *collection, NSUInteger index)
{
    NSRect frame = [collection frameForItemAtIndex:index];
    return NSMakePoint(NSMidX(frame), NSMidY(frame));
}

/* A point of the collection no item covers (below its two rows). */
static NSPoint emptyPoint(NSCollectionView *collection)
{
    NSRect last = [collection frameForItemAtIndex:9];
    return NSMakePoint(10, [collection isFlipped] ? NSMaxY(last) + 40 : NSMinY(last) - 40);
}

static void collectionMouse(void)
{
    NSWindow *window;
    NSCollectionView *collection = legacyCollection(&window);
    NSIndexSet *got;

    check(@"collection-mouse items", [[collection content] count] == 10 && !NSIsEmptyRect([collection frameForItemAtIndex:9]) &&
          [collection itemAtIndex:9] != nil, @"the legacy form made no items");
    click(collection, centerOf(collection, 1), 0);
    got = [collection selectionIndexes];
    check(@"collection-mouse click", [got isEqual:[NSIndexSet indexSetWithIndex:1]], indexes(got));
    check(@"collection-mouse item-selected", [[collection itemAtIndex:1] isSelected], @"item 1 does not say it is selected");
    click(collection, centerOf(collection, 3), NSCommandKeyMask);
    got = [collection selectionIndexes];
    {
        NSMutableIndexSet *want = [NSMutableIndexSet indexSetWithIndex:1];
        [want addIndex:3];
        check(@"collection-mouse command-click", [got isEqual:want], indexes(got));
    }
    click(collection, centerOf(collection, 6), NSShiftKeyMask);
    got = [collection selectionIndexes];
    {
        NSMutableIndexSet *want = [NSMutableIndexSet indexSetWithIndex:1];
        [want addIndexesInRange:NSMakeRange(3, 4)];
        check(@"collection-mouse shift-click", [got isEqual:want], indexes(got));
    }
    click(collection, emptyPoint(collection), 0);
    got = [collection selectionIndexes];
    check(@"collection-mouse click-empty", [got count] == 0, indexes(got));

    /* A rubber band from the empty point over items 0, 1, 5 and 6. */
    {
        NSPoint from = emptyPoint(collection);
        NSRect item0 = [collection frameForItemAtIndex:0];
        NSPoint to = NSMakePoint(NSMinX(item0) + 120, [collection isFlipped] ? NSMinY(item0) + 10 : NSMaxY(item0) - 10);
        NSPoint middle = NSMakePoint((from.x + to.x) / 2, (from.y + to.y) / 2);
        NSMutableIndexSet *want = [NSMutableIndexSet indexSet];

        clickPath(collection, @[[NSValue valueWithPoint:from], [NSValue valueWithPoint:middle], [NSValue valueWithPoint:to]], 0, 1);
        [want addIndex:0]; [want addIndex:1]; [want addIndex:5]; [want addIndex:6];
        got = [collection selectionIndexes];
        check(@"collection-mouse rubber-band", [got isEqual:want], indexes(got));
    }

    [collection setAllowsEmptySelection:NO];
    click(collection, centerOf(collection, 2), 0);
    click(collection, emptyPoint(collection), 0);
    got = [collection selectionIndexes];
    check(@"collection-mouse no-empty-selection", [collection allowsEmptySelection] == NO && [got isEqual:[NSIndexSet indexSetWithIndex:2]], indexes(got));
    [collection setAllowsEmptySelection:YES];

    [collection setAllowsMultipleSelection:NO];
    click(collection, centerOf(collection, 4), 0);
    click(collection, centerOf(collection, 7), NSCommandKeyMask);
    got = [collection selectionIndexes];
    check(@"collection-mouse single-selection", [got count] == 1, indexes(got));
    [collection setAllowsMultipleSelection:YES];

    [collection setSelectionIndexes:[NSIndexSet indexSet]];
    [collection setSelectable:NO];
    click(collection, centerOf(collection, 2), 0);
    got = [collection selectionIndexes];
    check(@"collection-mouse not-selectable", [got count] == 0, indexes(got));
    [window close];
}

static void collectionKeyboard(void)
{
    NSWindow *window;
    NSCollectionView *collection = legacyCollection(&window);
    NSIndexSet *got;

    click(collection, centerOf(collection, 0), 0);
    check(@"collection-keyboard first-responder", [window firstResponder] == collection, [[window firstResponder] description]);
    key(window, NSRightArrowFunctionKey, 124, NSFunctionKeyMask);
    got = [collection selectionIndexes];
    check(@"collection-keyboard right", [got isEqual:[NSIndexSet indexSetWithIndex:1]], indexes(got));
    key(window, NSDownArrowFunctionKey, 125, NSFunctionKeyMask);
    got = [collection selectionIndexes];
    check(@"collection-keyboard down", [got isEqual:[NSIndexSet indexSetWithIndex:6]], indexes(got));
    key(window, NSRightArrowFunctionKey, 124, NSFunctionKeyMask | NSShiftKeyMask);
    got = [collection selectionIndexes];
    check(@"collection-keyboard shift-right", [got isEqual:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(6, 2)]], indexes(got));
    key(window, 'a', 0, NSCommandKeyMask);
    got = [collection selectionIndexes];
    check(@"collection-keyboard select-all", [got isEqual:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 10)]], indexes(got));
    [window close];
}

/* ---- Collection view, data source form, its delegate ---- */

@interface Recorder : NSObject <NSCollectionViewDataSource, NSCollectionViewDelegate>
@property (strong) NSMutableArray *calls;
@end

@implementation Recorder

- (NSInteger)collectionView:(NSCollectionView *)view numberOfItemsInSection:(NSInteger)section
{
    return 6;
}

- (NSCollectionViewItem *)collectionView:(NSCollectionView *)view itemForRepresentedObjectAtIndexPath:(NSIndexPath *)path
{
    NSCollectionViewItem *item = [view makeItemWithIdentifier:@"label" forIndexPath:path];
    [item setRepresentedObject:[NSString stringWithFormat:@"%ld", (long)[path item]]];
    return item;
}

- (void)record:(NSString *)name paths:(NSSet *)paths
{
    NSMutableArray *items = [NSMutableArray array];
    for (NSIndexPath *path in paths)
        [items addObject:[NSString stringWithFormat:@"%ld", (long)[path item]]];
    [items sortUsingSelector:@selector(compare:)];
    [self.calls addObject:[NSString stringWithFormat:@"%@(%@)", name, [items componentsJoinedByString:@","]]];
}

- (NSSet *)collectionView:(NSCollectionView *)view shouldChangeItemsAtIndexPaths:(NSSet *)paths toHighlightState:(NSCollectionViewItemHighlightState)state
{
    [self record:[NSString stringWithFormat:@"shouldHighlight%ld", (long)state] paths:paths];
    return paths;
}

- (void)collectionView:(NSCollectionView *)view didChangeItemsAtIndexPaths:(NSSet *)paths toHighlightState:(NSCollectionViewItemHighlightState)state
{
    [self record:[NSString stringWithFormat:@"didHighlight%ld", (long)state] paths:paths];
}

- (NSSet *)collectionView:(NSCollectionView *)view shouldSelectItemsAtIndexPaths:(NSSet *)paths
{
    [self record:@"shouldSelect" paths:paths];
    return paths;
}

- (void)collectionView:(NSCollectionView *)view didSelectItemsAtIndexPaths:(NSSet *)paths
{
    [self record:@"didSelect" paths:paths];
}

- (NSSet *)collectionView:(NSCollectionView *)view shouldDeselectItemsAtIndexPaths:(NSSet *)paths
{
    [self record:@"shouldDeselect" paths:paths];
    return paths;
}

- (void)collectionView:(NSCollectionView *)view didDeselectItemsAtIndexPaths:(NSSet *)paths
{
    [self record:@"didDeselect" paths:paths];
}

@end

static void collectionDelegate(void)
{
    NSWindow *window = newWindow(@"Collection", NSMakeRect(120, 120, 400, 300));
    NSCollectionView *collection = [[NSCollectionView alloc] initWithFrame:[[window contentView] bounds]];
    NSCollectionViewFlowLayout *layout = [[NSCollectionViewFlowLayout alloc] init];
    Recorder *recorder = [[Recorder alloc] init];
    NSCollectionViewItem *item;
    NSString *calls;

    recorder.calls = [NSMutableArray array];
    [layout setItemSize:NSMakeSize(80, 60)];
    [collection setCollectionViewLayout:layout];
    [collection registerClass:[LabelItem class] forItemWithIdentifier:@"label"];
    [collection setDataSource:recorder];
    [collection setDelegate:recorder];
    [collection setSelectable:YES];
    [collection setAllowsMultipleSelection:YES];
    [[window contentView] addSubview:collection];
    [collection reloadData];
    [window display];
    drain();

    item = [collection itemAtIndexPath:[NSIndexPath indexPathForItem:2 inSection:0]];
    if (!check(@"collection-delegate items", item != nil, @"no item 2"))
        return;
    click(collection, NSMakePoint(NSMidX([[item view] frame]), NSMidY([[item view] frame])), 0);
    calls = [recorder.calls componentsJoinedByString:@" "];
    check(@"collection-delegate select-order",
          [calls isEqualToString:@"shouldHighlight1(2) didHighlight1(2) shouldHighlight0(2) didHighlight0(2) shouldSelect(2) didSelect(2)"], calls);
    check(@"collection-delegate item-state", [item isSelected] && [item highlightState] == NSCollectionViewItemHighlightNone,
          [NSString stringWithFormat:@"selected=%d highlight=%ld", [item isSelected], (long)[item highlightState]]);
    check(@"collection-delegate selection-paths", [[collection selectionIndexPaths] isEqual:[NSSet setWithObject:[NSIndexPath indexPathForItem:2 inSection:0]]],
          [[collection selectionIndexPaths] description]);

    [recorder.calls removeAllObjects];
    item = [collection itemAtIndexPath:[NSIndexPath indexPathForItem:4 inSection:0]];
    click(collection, NSMakePoint(NSMidX([[item view] frame]), NSMidY([[item view] frame])), 0);
    calls = [recorder.calls componentsJoinedByString:@" "];
    check(@"collection-delegate change-order",
          [calls isEqualToString:@"shouldHighlight1(4) didHighlight1(4) shouldHighlight2(2) didHighlight2(2) "
                             "shouldHighlight0(2,4) didHighlight0(2,4) shouldDeselect(2) didDeselect(2) shouldSelect(4) didSelect(4)"], calls);
    [window close];
}

static void collectionItems(void)
{
    NSCollectionView *collection = [[NSCollectionView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    NSCollectionViewItem *item;

    [collection setItemPrototype:[[LabelItem alloc] initWithNibName:nil bundle:nil]];
    @try {
        item = [collection newItemForRepresentedObject:@"seven"];
    } @catch (NSException *exception) {
        item = nil;
    }
    check(@"collection-items new-item", item != nil && [[item representedObject] isEqual:@"seven"] && [item view] != nil &&
          [[[item textField] stringValue] isEqual:@"seven"], [item description] ?: @"nil");
}

/* ---- Text tables ---- */

static NSMutableParagraphStyle *cellStyle(NSTextTable *table, NSInteger row, NSInteger column, NSTextAlignment alignment, BOOL dressed)
{
    NSTextTableBlock *cell = [[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:column columnSpan:1];
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];

    if (dressed) {
        [cell setWidth:4 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockPadding];
        [cell setWidth:1 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
        [cell setBorderColor:[NSColor systemBlueColor]];
        if (row == 0)
            [cell setBackgroundColor:[[NSColor systemBlueColor] colorWithAlphaComponent:0.25]];
    }
    [style setTextBlocks:@[cell]];
    [style setAlignment:alignment];
    return style;
}

/* A menu's title as an app makes it: a table of two columns, the name on
   the left and the shortcut on the right. */
static NSAttributedString *menuTitle(void)
{
    NSTextTable *table = [[NSTextTable alloc] init];
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] init];
    NSFont *font = [NSFont menuFontOfSize:0];

    [table setNumberOfColumns:2];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:@"Open File\n"
        attributes:@{NSFontAttributeName: font, NSParagraphStyleAttributeName: cellStyle(table, 0, 0, NSLeftTextAlignment, NO)}]];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:@"Cmd-O\n"
        attributes:@{NSFontAttributeName: font, NSParagraphStyleAttributeName: cellStyle(table, 0, 1, NSRightTextAlignment, NO)}]];
    return title;
}

static NSAttributedString *dressedTable(void)
{
    NSTextTable *table = [[NSTextTable alloc] init];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
    NSArray *cells = @[@"Name", @"Kind", @"Size", @"Text Editor", @"Application", @"2 MB"];
    NSInteger i;

    [table setNumberOfColumns:3];
    [table setWidth:1 type:NSTextBlockAbsoluteValueType forLayer:NSTextBlockBorder];
    [table setBorderColor:[NSColor systemBlueColor]];
    [table setCollapsesBorders:YES];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"A table in a text:\n"
        attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:13], NSForegroundColorAttributeName: [NSColor labelColor]}]];
    for (i = 0; i < 6; i++)
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:[[cells objectAtIndex:i] stringByAppendingString:@"\n"]
            attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:13], NSForegroundColorAttributeName: [NSColor labelColor],
                         NSParagraphStyleAttributeName: cellStyle(table, i / 3, i % 3, i % 3 == 2 ? NSRightTextAlignment : NSLeftTextAlignment, YES)}]];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"And text after it."
        attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:13], NSForegroundColorAttributeName: [NSColor labelColor]}]];
    return text;
}

static void textTable(void)
{
    NSAttributedString *title = menuTitle();
    NSFont *font = [NSFont menuFontOfSize:0];
    CGFloat nameWidth = [@"Open File" sizeWithAttributes:@{NSFontAttributeName: font}].width;
    CGFloat keyWidth = [@"Cmd-O" sizeWithAttributes:@{NSFontAttributeName: font}].width;
    CGFloat line = [[[NSLayoutManager alloc] init] defaultLineHeightForFont:font];
    NSRect bounds;
    NSTextStorage *storage;
    NSLayoutManager *layout;
    NSTextContainer *container;
    NSRect nameLine, keyLine;
    NSUInteger keyAt = [[title string] rangeOfString:@"Cmd-O"].location;

    @try {
        bounds = [title boundingRectWithSize:NSZeroSize options:NSStringDrawingUsesLineFragmentOrigin];
    } @catch (NSException *exception) {
        bounds = NSZeroRect;
    }
    check(@"text-table measure-one-line", NSHeight(bounds) > 0 && NSHeight(bounds) < line * 1.5,
          [NSString stringWithFormat:@"height %.1f, a line %.1f", NSHeight(bounds), line]);
    check(@"text-table measure-width", NSWidth(bounds) >= nameWidth + keyWidth,
          [NSString stringWithFormat:@"width %.1f, the texts %.1f", NSWidth(bounds), nameWidth + keyWidth]);

    storage = [[NSTextStorage alloc] initWithAttributedString:title];
    layout = [[NSLayoutManager alloc] init];
    container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(300, 1000)];
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    [layout glyphRangeForTextContainer:container];
    nameLine = [layout lineFragmentRectForGlyphAtIndex:0 effectiveRange:NULL];
    keyLine = [layout lineFragmentRectForGlyphAtIndex:keyAt effectiveRange:NULL];
    check(@"text-table same-row", NSMinY(nameLine) == NSMinY(keyLine),
          [NSString stringWithFormat:@"name at %@, shortcut at %@", NSStringFromRect(nameLine), NSStringFromRect(keyLine)]);
    check(@"text-table columns", NSMinX(keyLine) >= NSMinX(nameLine) + nameWidth,
          [NSString stringWithFormat:@"name at %@, shortcut at %@", NSStringFromRect(nameLine), NSStringFromRect(keyLine)]);
    @try {
        NSTextBlock *block = [[[storage attribute:NSParagraphStyleAttributeName atIndex:keyAt effectiveRange:NULL] textBlocks] firstObject];
        NSRange range = [storage rangeOfTextBlock:block atIndex:keyAt];
        NSRect cell = [layout boundsRectForTextBlock:block atIndex:keyAt effectiveRange:NULL];

        check(@"text-table block-range", NSEqualRanges(range, NSMakeRange(keyAt, 6)), NSStringFromRange(range));
        check(@"text-table block-bounds", !NSIsEmptyRect(cell) && NSMinX(cell) >= NSMinX(nameLine) + nameWidth, NSStringFromRect(cell));
    } @catch (NSException *exception) {
        check(@"text-table block-range", NO, [exception reason]);
    }
}

/* ---- Path control ---- */

@interface PathTarget : NSObject <NSPathControlDelegate>
@property int clicks, doubleClicks;
@end

@implementation PathTarget
- (void)clicked:(id)sender { self.clicks++; }
- (void)doubleClicked:(id)sender { self.doubleClicks++; }
@end

static void pathControl(void)
{
    NSWindow *window = newWindow(@"Path", NSMakeRect(120, 120, 500, 80));
    NSPathControl *control = [[NSPathControl alloc] initWithFrame:NSMakeRect(10, 20, 480, 24)];
    PathTarget *target = [[PathTarget alloc] init];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Path"];
    NSPathComponentCell *last;
    NSRect lastRect;
    NSPoint at;

    [[window contentView] addSubview:control];
    [control setURL:[NSURL fileURLWithPath:@"/usr/local/tests"]];
    [control setTarget:target];
    [control setAction:@selector(clicked:)];
    @try {
        [control setDelegate:target];
        [control setDoubleAction:@selector(doubleClicked:)];
        [control setDraggingSourceOperationMask:NSDragOperationLink forLocal:NO];
        [control setMenu:menu];
    } @catch (NSException *exception) {
        say(@"interaction-detail: %@", [exception reason]);
    }
    [window display];
    drain();
    check(@"path-control delegate", [control delegate] == target, [[(id)[control delegate] description] ?: @"nil" description]);
    check(@"path-control drag-mask", [control draggingSourceOperationMaskForLocal:NO] == NSDragOperationLink,
          [NSString stringWithFormat:@"%lu", (unsigned long)[control draggingSourceOperationMaskForLocal:NO]]);
    check(@"path-control menu", [control menu] == menu, [[control menu] description] ?: @"nil");

    last = [[control pathComponentCells] lastObject];
    lastRect = [[control cell] rectOfPathComponentCell:last withFrame:[control bounds] inView:control];
    at = NSMakePoint(NSMidX(lastRect), NSMidY(lastRect));
    click(control, at, 0);
    check(@"path-control click", target.clicks == 1 && [control clickedPathComponentCell] == last,
          [NSString stringWithFormat:@"%d actions, clicked %@", target.clicks, [[control clickedPathComponentCell] stringValue]]);
    clickPath(control, @[[NSValue valueWithPoint:at]], 0, 2);
    check(@"path-control double-click", target.doubleClicks == 1, [NSString stringWithFormat:@"%d double actions", target.doubleClicks]);

    @try {
        [[control cell] setObjectValue:@"/tmp"];
        check(@"path-control object-value", [[[control URL] path] isEqual:@"/tmp"], [[control URL] description]);
    } @catch (NSException *exception) {
        check(@"path-control object-value", NO, [exception reason]);
    }
    [window close];
}

/* ---- Table columns saved ---- */

static NSTableView *table(NSString *name)
{
    NSTableView *tableView = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    for (NSString *identifier in @[@"a", @"b", @"c"]) {
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:identifier];
        [column setWidth:50];
        [tableView addTableColumn:column];
    }
    @try {
        [tableView setAutosaveName:name];
        [tableView setAutosaveTableColumns:YES];
    } @catch (NSException *exception) {
        say(@"interaction-detail: %@", [exception reason]);
    }
    return tableView;
}

static NSString *columns(NSTableView *tableView)
{
    NSMutableArray *list = [NSMutableArray array];
    for (NSTableColumn *column in [tableView tableColumns])
        [list addObject:[NSString stringWithFormat:@"%@=%.0f", [column identifier], [column width]]];
    return [list componentsJoinedByString:@" "];
}

static void tableAutosave(void)
{
    NSString *name = [NSString stringWithFormat:@"InteractionTest-%d", getpid()];
    NSTableView *first = table(name), *second;

    [[[first tableColumns] objectAtIndex:1] setWidth:120];
    [[[first tableColumns] objectAtIndex:2] setWidth:70];
    [first moveColumn:0 toColumn:2];
    check(@"table-autosave flag", [first autosaveTableColumns], @"autosaveTableColumns is NO");
    second = table(name);
    check(@"table-autosave restored", [columns(second) isEqual:@"b=120 c=70 a=50"], columns(second));
}

/* ---- Core Image ---- */

static void coreImage(void)
{
    CIImage *image = nil;
    CIContext *context;
    CGImageRef pixels;
    unsigned char rgba[4 * 4 * 4] = {0};

    @try {
        image = [CIImage imageWithColor:[CIColor colorWithRed:1 green:0 blue:0]];
    } @catch (NSException *exception) {
        say(@"interaction-detail: %@", [exception reason]);
    }
    if (!check(@"core-image color-extent", image != nil && CGRectIsInfinite([image extent]), image ? NSStringFromRect([image extent]) : @"nil"))
        return;
    context = [CIContext contextWithCGContext:NULL options:nil];
    pixels = [context createCGImage:image fromRect:CGRectMake(0, 0, 4, 4)];
    if (pixels != NULL) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef bitmap = CGBitmapContextCreate(rgba, 4, 4, 8, 16, space, kCGImageAlphaPremultipliedLast);
        CGContextDrawImage(bitmap, CGRectMake(0, 0, 4, 4), pixels);
        CGContextRelease(bitmap);
        CGColorSpaceRelease(space);
        CGImageRelease(pixels);
    }
    check(@"core-image color-pixels", rgba[0] > 200 && rgba[1] < 50 && rgba[2] < 50 && rgba[3] > 200,
          [NSString stringWithFormat:@"%d %d %d %d", rgba[0], rgba[1], rgba[2], rgba[3]]);
    @try {
        CIContext *gl = [CIContext contextWithCGLContext:NULL pixelFormat:NULL colorSpace:NULL options:nil];
        CIContext *metal = [CIContext contextWithMTLDevice:nil];
        CGImageRef made = [gl createCGImage:image fromRect:CGRectMake(0, 0, 2, 2)];

        check(@"core-image other-contexts", gl != nil && metal != nil && made != NULL, @"no context, or no pixels");
        CGImageRelease(made);
    } @catch (NSException *exception) {
        check(@"core-image other-contexts", NO, [exception reason]);
    }
}

/* ---- Object specifiers ---- */

static NSAppleEventDescriptor *specifier(OSType want, OSType form, NSAppleEventDescriptor *data)
{
    NSAppleEventDescriptor *record = [NSAppleEventDescriptor recordDescriptor];

    [record setDescriptor:[NSAppleEventDescriptor descriptorWithTypeCode:want] forKeyword:'want'];
    [record setDescriptor:[NSAppleEventDescriptor descriptorWithEnumCode:form] forKeyword:'form'];
    [record setDescriptor:data forKeyword:'seld'];
    [record setDescriptor:[NSAppleEventDescriptor nullDescriptor] forKeyword:'from'];
    return record;
}

static void objectSpecifier(void)
{
    NSScriptObjectSpecifier *name = nil, *window = nil;

    @try {
        name = [NSScriptObjectSpecifier objectSpecifierWithDescriptor:specifier('prop', 'prop', [NSAppleEventDescriptor descriptorWithTypeCode:'pnam'])];
        window = [NSScriptObjectSpecifier objectSpecifierWithDescriptor:specifier('cwin', 'indx', [NSAppleEventDescriptor descriptorWithInt32:2])];
    } @catch (NSException *exception) {
        say(@"interaction-detail: %@", [exception reason]);
    }
    check(@"object-specifier property", [name isKindOfClass:[NSPropertySpecifier class]] && [[name key] isEqual:@"name"], [name description] ?: @"nil");
    check(@"object-specifier index", [window isKindOfClass:[NSIndexSpecifier class]] && [(NSIndexSpecifier *)window index] == 1,
          [window description] ?: @"nil");
}

/* ---- Dictionary descriptions ---- */

static void dictionaryDescription(void)
{
    NSDictionary *dictionary = [NSDictionary dictionaryWithObjectsAndKeys:@"v", @"k", @"w", @"l", nil];
    NSString *text = nil;

    @try {
        text = [dictionary descriptionWithLocale:nil indent:1];
    } @catch (NSException *exception) {
        say(@"interaction-detail: %@", [exception reason]);
    }
    say(@"interaction-detail: %@ at indent 1: %@", [dictionary class], text);
    check(@"dictionary-description indent", text != nil && [text rangeOfString:@"k = v;"].location != NSNotFound &&
          ![text isEqual:[dictionary description]], @"the same as description, or no entries");
}

/* ---- Windows for screenshots ---- */

static void show(NSString *what, double seconds)
{
    if ([what isEqual:@"collection"]) {
        NSWindow *window;
        NSCollectionView *collection = legacyCollection(&window);

        click(collection, centerOf(collection, 1), 0);
        click(collection, centerOf(collection, 3), NSCommandKeyMask);
        click(collection, centerOf(collection, 7), NSCommandKeyMask);
        say(@"interaction-ready collection %@", indexes([collection selectionIndexes]));
    } else {
        NSWindow *window = newWindow(@"Table", NSMakeRect(120, 120, 420, 220));
        NSTextView *text = [[NSTextView alloc] initWithFrame:[[window contentView] bounds]];

        [[text textStorage] setAttributedString:dressedTable()];
        [text setEditable:NO];
        [[window contentView] addSubview:text];
        [window display];
        drain();
        say(@"interaction-ready table");
    }
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSUserDefaults *arguments = [NSUserDefaults standardUserDefaults];
        NSString *showName = [arguments stringForKey:@"show"];
        double seconds = [arguments doubleForKey:@"seconds"];

        caseName = [arguments stringForKey:@"case"];
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp finishLaunching];
        drain();

        if (showName != nil)
            show(showName, seconds > 0 ? seconds : 30);
        else if ([caseName isEqual:@"collection-mouse"])
            collectionMouse();
        else if ([caseName isEqual:@"collection-keyboard"])
            collectionKeyboard();
        else if ([caseName isEqual:@"collection-delegate"])
            collectionDelegate();
        else if ([caseName isEqual:@"collection-items"])
            collectionItems();
        else if ([caseName isEqual:@"text-table"])
            textTable();
        else if ([caseName isEqual:@"path-control"])
            pathControl();
        else if ([caseName isEqual:@"table-autosave"])
            tableAutosave();
        else if ([caseName isEqual:@"core-image"])
            coreImage();
        else if ([caseName isEqual:@"object-specifier"])
            objectSpecifier();
        else if ([caseName isEqual:@"dictionary-description"])
            dictionaryDescription();
        else
            say(@"interaction: %@ FAILED (no such case)", caseName);
        say(@"interaction-done %d", failures);
    }
    return failures ? 1 : 0;
}
