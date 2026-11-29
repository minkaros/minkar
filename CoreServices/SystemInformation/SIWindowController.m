/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "SIWindowController.h"
#import "SIReport.h"

/* The sidebar: each group's own data type, then those under it, as the
 * reference's. */
static NSArray *groups(void)
{
    return @[
        @[ @"SPHardwareDataType", @[ @"SPAudioDataType", @"SPDisplaysDataType", @"SPPCIDataType",
            @"SPStorageDataType", @"SPUSBDataType" ] ],
        @[ @"SPNetworkDataType", @[] ],
        @[ @"SPSoftwareDataType", @[] ],
    ];
}

/* A data type's name in the sidebar. */
static NSString *titleFor(NSString *type)
{
    static NSDictionary *titles;
    if (titles == nil)
        titles = @{ @"SPHardwareDataType": @"Hardware", @"SPAudioDataType": @"Audio",
            @"SPDisplaysDataType": @"Graphics/Displays", @"SPPCIDataType": @"PCI",
            @"SPStorageDataType": @"Storage", @"SPUSBDataType": @"USB",
            @"SPNetworkDataType": @"Network", @"SPSoftwareDataType": @"Software" };
    return NSLocalizedString(titles[type] ?: type, nil);
}

/* A sidebar row: a data type, with its children for a group. */
@interface SINode : NSObject
@property (nonatomic, copy) NSString *dataType;
@property (nonatomic, strong) NSArray *children;
@property (nonatomic, weak) SINode *parent;
@end

@implementation SINode
@end

@interface SIWindowController () <NSOutlineViewDataSource, NSOutlineViewDelegate, NSTableViewDataSource,
    NSTableViewDelegate, NSWindowDelegate>
@end

@implementation SIWindowController {
    NSOutlineView *_sidebar;
    NSArray<SINode *> *_roots;
    NSView *_detail;
    NSSplitView *_split;
    NSTableView *_items;
    NSScrollView *_itemsScroll;
    NSTextView *_text;
    NSScrollView *_textScroll;
    NSTextField *_path;
    NSMutableDictionary<NSString *, SIReport *> *_reports;
    SIReport *_report;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 880, 560)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window])) {
        [window setTitle:[self computerName]];
        [window setMinSize:NSMakeSize(560, 320)];
        [window setReleasedWhenClosed:NO];
        [window setDelegate:self];
        _reports = [NSMutableDictionary new];
        [self buildNodes];
        [self buildViews];
        [_sidebar reloadData];
        for (SINode *root in _roots)
            [_sidebar expandItem:root];
        [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [self showSelected];
        /* Centered the first time, then where it was left (Minkar's apps). */
        [window center];
        [window setFrameAutosaveName:@"SystemInformation"];
        [window setInitialFirstResponder:_sidebar];
        [window makeFirstResponder:_sidebar];
    }
    return self;
}

/* The sidebar takes the keyboard once the window is up: the arrows go
 * through the data types, as on the reference. */
- (void)showWindow:(id)sender
{
    [super showWindow:sender];
    [[self window] makeFirstResponder:_sidebar];
}

- (NSString *)computerName
{
    NSString *name = [[NSHost currentHost] localizedName];

    if ([name length] == 0)
        name = [[[NSProcessInfo processInfo] hostName] componentsSeparatedByString:@"."][0];
    return [name length] ? name : NSLocalizedString(@"System Information", nil);
}

/* Only the data types system_profiler knows. */
- (void)buildNodes
{
    NSSet *known = [NSSet setWithArray:[SIReport availableDataTypes]];
    NSMutableArray *roots = [NSMutableArray new];

    for (NSArray *group in groups()) {
        if (![known containsObject:group[0]])
            continue;
        SINode *root = [SINode new];
        [root setDataType:group[0]];
        NSMutableArray *children = [NSMutableArray new];
        for (NSString *type in group[1])
            if ([known containsObject:type]) {
                SINode *child = [SINode new];
                [child setDataType:type];
                [child setParent:root];
                [children addObject:child];
            }
        [root setChildren:children];
        [roots addObject:root];
    }
    _roots = roots;
}

- (NSScrollView *)scrollViewWithFrame:(NSRect)frame document:(NSView *)document
{
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];

    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [scroll setDocumentView:document];
    return scroll;
}

- (void)buildViews
{
    NSView *content = [[self window] contentView];
    NSRect bounds = [content bounds];
    CGFloat sidebarWidth = 190, pathHeight = 24;

    _sidebar = [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, sidebarWidth, 100)];
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    [column setWidth:sidebarWidth - 4];
    /* Not editable: a click on the chosen row would start editing it and
     * its field would take the arrow keys. */
    [column setEditable:NO];
    [_sidebar addTableColumn:column];
    [_sidebar setOutlineTableColumn:column];
    [_sidebar setHeaderView:nil];
    [_sidebar setDataSource:self];
    [_sidebar setDelegate:self];
    [_sidebar setRowHeight:18];
    NSScrollView *sideScroll = [self scrollViewWithFrame:NSMakeRect(0, pathHeight, sidebarWidth,
        NSHeight(bounds) - pathHeight) document:_sidebar];
    [sideScroll setAutoresizingMask:NSViewHeightSizable];
    [content addSubview:sideScroll];

    NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(sidebarWidth, pathHeight, 1, NSHeight(bounds) - pathHeight)];
    [line setBoxType:NSBoxSeparator];
    [line setAutoresizingMask:NSViewHeightSizable];
    [content addSubview:line];

    NSRect detailFrame = NSMakeRect(sidebarWidth + 1, pathHeight, NSWidth(bounds) - sidebarWidth - 1,
        NSHeight(bounds) - pathHeight);
    _detail = [[NSView alloc] initWithFrame:detailFrame];
    [_detail setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [content addSubview:_detail];

    _text = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(detailFrame), 100)];
    [_text setEditable:NO];
    [_text setSelectable:YES];
    [_text setTextContainerInset:NSMakeSize(14, 12)];
    [_text setAutoresizingMask:NSViewWidthSizable];
    _textScroll = [self scrollViewWithFrame:[_detail bounds] document:_text];

    _items = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(detailFrame), 100)];
    NSTableColumn *names = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    [[names headerCell] setStringValue:NSLocalizedString(@"Name", nil)];
    [names setWidth:NSWidth(detailFrame) - 20];
    [names setEditable:NO];
    [_items addTableColumn:names];
    [_items setDataSource:self];
    [_items setDelegate:self];
    [_items setUsesAlternatingRowBackgroundColors:YES];
    _itemsScroll = [self scrollViewWithFrame:NSMakeRect(0, 0, NSWidth(detailFrame), 150) document:_items];

    _split = [[NSSplitView alloc] initWithFrame:[_detail bounds]];
    [_split setVertical:NO];
    [_split setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

    NSBox *pathLine = [[NSBox alloc] initWithFrame:NSMakeRect(0, pathHeight - 1, NSWidth(bounds), 1)];
    [pathLine setBoxType:NSBoxSeparator];
    [pathLine setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];
    [content addSubview:pathLine];
    _path = [[NSTextField alloc] initWithFrame:NSMakeRect(12, 4, NSWidth(bounds) - 24, 16)];
    [_path setEditable:NO];
    [_path setBordered:NO];
    [_path setDrawsBackground:NO];
    [_path setFont:[NSFont systemFontOfSize:11]];
    [_path setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];
    [content addSubview:_path];
}

#pragma mark Reports

- (SINode *)selectedNode
{
    NSInteger row = [_sidebar selectedRow];
    return row >= 0 ? [_sidebar itemAtRow:row] : nil;
}

- (SIReport *)reportFor:(NSString *)type
{
    SIReport *report = _reports[type];

    if (report == nil) {
        report = [SIReport reportForDataType:type];
        _reports[type] = report;
    }
    return report;
}

/* "Model Name: Standard PC" -> label and value; a label alone heads a
 * group of lines below it. */
- (NSAttributedString *)attributedItem:(SIReportItem *)item withHeading:(BOOL)heading
{
    NSMutableAttributedString *out = [NSMutableAttributedString new];
    NSFont *font = [NSFont systemFontOfSize:12], *bold = [NSFont boldSystemFontOfSize:12];
    NSColor *color = [NSColor textColor];
    CGFloat labelWidth = 0;

    for (NSString *line in [item lines]) {
        NSRange colon = [line rangeOfString:@": "];
        NSString *label = colon.location != NSNotFound ? [line substringToIndex:colon.location]
                                                       : [line hasSuffix:@":"] ? line : nil;
        if (label == nil)
            continue;
        NSString *shown = [self localizedLabel:[label stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]]];
        CGFloat indent = ([label length] - [[label stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]] length]) * 3.5;
        labelWidth = MAX(labelWidth, indent + [[shown stringByAppendingString:@":"]
            sizeWithAttributes:@{ NSFontAttributeName: font }].width);
    }
    if (heading) {
        [out appendAttributedString:[[NSAttributedString alloc]
            initWithString:[NSString stringWithFormat:@"%@:\n\n", [self localizedLabel:[item name]]]
            attributes:@{ NSFontAttributeName: bold, NSForegroundColorAttributeName: color }]];
    }
    for (NSString *line in [item lines]) {
        NSUInteger spaces = 0;
        while (spaces < [line length] && [line characterAtIndex:spaces] == ' ')
            spaces++;
        NSString *rest = [line substringFromIndex:spaces];
        NSRange colon = [rest rangeOfString:@": "];
        NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
        CGFloat indent = 12 + spaces * 3.5;
        [style setFirstLineHeadIndent:indent];
        [style setHeadIndent:12 + labelWidth + 16];
        [style setTabStops:@[ [[NSTextTab alloc] initWithType:NSLeftTabStopType location:12 + labelWidth + 16] ]];
        NSString *shown;
        if (colon.location != NSNotFound)
            shown = [NSString stringWithFormat:@"%@:\t%@\n", [self localizedLabel:[rest substringToIndex:colon.location]],
                [rest substringFromIndex:colon.location + 2]];
        else if ([rest hasSuffix:@":"])
            shown = [NSString stringWithFormat:@"%@:\n",
                [self localizedLabel:[rest substringToIndex:[rest length] - 1]]];
        else
            shown = [rest stringByAppendingString:@"\n"];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:shown
            attributes:@{ NSFontAttributeName: font, NSForegroundColorAttributeName: color,
                NSParagraphStyleAttributeName: style }]];
    }
    return out;
}

- (NSString *)localizedLabel:(NSString *)label
{
    return [[NSBundle mainBundle] localizedStringForKey:label value:label table:@"Report"];
}

- (void)showText:(NSAttributedString *)text
{
    [[_text textStorage] setAttributedString:text];
    [_text scrollRangeToVisible:NSMakeRange(0, 0)];
}

- (void)showSelected
{
    SINode *node = [self selectedNode];

    [_split removeFromSuperview];
    [_textScroll removeFromSuperview];
    [_itemsScroll removeFromSuperview];
    if (node == nil) {
        _report = nil;
        return;
    }
    _report = [self reportFor:[node dataType]];
    NSArray *items = [_report items];
    if ([items count] > 1) {
        /* Its items above, the chosen one's details below. */
        [_split setFrame:[_detail bounds]];
        [_itemsScroll setFrame:NSMakeRect(0, 0, NSWidth([_detail bounds]), 160)];
        [_textScroll setFrame:NSMakeRect(0, 161, NSWidth([_detail bounds]), NSHeight([_detail bounds]) - 161)];
        [_split addSubview:_itemsScroll];
        [_split addSubview:_textScroll];
        [_split adjustSubviews];
        [_split setPosition:160 ofDividerAtIndex:0];
        [_detail addSubview:_split];
        [_items reloadData];
        [_items selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [self showItem:0];
    } else {
        [_textScroll setFrame:[_detail bounds]];
        [_detail addSubview:_textScroll];
        if ([items count] == 1)
            [self showText:[self attributedItem:items[0] withHeading:YES]];
        else
            [self showText:[[NSAttributedString alloc]
                initWithString:NSLocalizedString(@"No information found.", nil)
                attributes:@{ NSFontAttributeName: [NSFont systemFontOfSize:12],
                    NSForegroundColorAttributeName: [NSColor secondaryLabelColor] }]];
    }
    NSMutableArray *path = [NSMutableArray arrayWithObject:[self computerName]];
    if ([node parent] != nil)
        [path addObject:titleFor([[node parent] dataType])];
    [path addObject:titleFor([node dataType])];
    [_path setStringValue:[path componentsJoinedByString:@" › "]];
}

- (void)showItem:(NSInteger)row
{
    NSArray *items = [_report items];

    if (row < 0 || row >= (NSInteger)[items count])
        return;
    [self showText:[self attributedItem:items[row] withHeading:YES]];
}

/* Made key with no view taking the keyboard: the sidebar takes it. */
- (void)windowDidBecomeKey:(NSNotification *)note
{
    NSResponder *first = [[self window] firstResponder];

    if (first == nil || first == [self window])
        [[self window] makeFirstResponder:_sidebar];
}

- (void)refreshInformation:(id)sender
{
    [_reports removeAllObjects];
    [self showSelected];
}

/* The whole report as system_profiler writes it, every data type. */
- (NSString *)fullReport
{
    NSMutableString *text = [NSMutableString new];

    for (SINode *root in _roots) {
        [text appendString:[[self reportFor:[root dataType]] text]];
        for (SINode *child in [root children])
            [text appendString:[[self reportFor:[child dataType]] text]];
    }
    return text;
}

- (void)saveReport:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];

    [panel setAllowedFileTypes:@[ @"txt" ]];
    [panel setNameFieldStringValue:[NSString stringWithFormat:@"%@.txt", [self computerName]]];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    NSError *error = nil;
    if (![[self fullReport] writeToURL:[panel URL] atomically:YES encoding:NSUTF8StringEncoding error:&error])
        [NSApp presentError:error];
}

- (void)printReport:(id)sender
{
    [_text print:sender];
}

/* Command-C with the sidebar in front: what the right side shows. */
- (void)copy:(id)sender
{
    NSPasteboard *pb = [NSPasteboard generalPasteboard];

    [pb declareTypes:@[ NSStringPboardType ] owner:nil];
    [pb setString:[[_text textStorage] string] ?: @"" forType:NSStringPboardType];
}

#pragma mark Sidebar

- (NSInteger)outlineView:(NSOutlineView *)view numberOfChildrenOfItem:(id)item
{
    return item == nil ? (NSInteger)[_roots count] : (NSInteger)[[item children] count];
}

- (id)outlineView:(NSOutlineView *)view child:(NSInteger)index ofItem:(id)item
{
    return item == nil ? _roots[index] : [item children][index];
}

- (BOOL)outlineView:(NSOutlineView *)view isItemExpandable:(id)item
{
    return [[item children] count] > 0;
}

- (id)outlineView:(NSOutlineView *)view objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item
{
    return titleFor([item dataType]);
}

- (void)outlineView:(NSOutlineView *)view willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column item:(id)item
{
    [cell setFont:[item parent] == nil ? [NSFont boldSystemFontOfSize:12] : [NSFont systemFontOfSize:12]];
}

- (void)outlineViewSelectionDidChange:(NSNotification *)note
{
    [self showSelected];
}

#pragma mark Items

- (NSInteger)numberOfRowsInTableView:(NSTableView *)view
{
    return (NSInteger)[[_report items] count];
}

- (id)tableView:(NSTableView *)view objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    return [[_report items][row] name];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note
{
    [self showItem:[_items selectedRow]];
}

@end
