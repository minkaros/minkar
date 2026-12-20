/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "LGWindowController.h"
#import "FilesColors.h"

@interface NSWindow (MinkarTitlebar)
- (void)_setTitlebarHeight:(CGFloat)height;
@end

#define MAX_MESSAGES 50000
#define SIDEBAR 200
/* The bar at the top (the title bar, with the window's buttons, the
   source's name and count, the buttons and the search in it): 39 points
   high, its buttons 18 and its search field 23, as decided on 20 Dec 2026. */
#define BAR 39
#define BAR_BUTTON 18
#define BAR_FIELD 23
#define TABS 30         /* the messages' tabs under it */
#define DETAIL 150      /* the selected message in full, with Info */

/* ---- The sidebar: headings and items ---- */

typedef struct {
    NSString *title;    /* English; localized as shown */
    NSInteger source;   /* an LGSource, or -1 for a heading */
} LGSidebarRow;

static NSString *deviceName(void)
{
    NSString *name = [[NSHost currentHost] localizedName];

    if ([name length] == 0)
        name = [[NSProcessInfo processInfo] hostName];
    return [name length] ? name : NSLocalizedString(@"This Computer", nil);
}

static NSArray<NSArray *> *sidebarRows(void)
{
    return @[ @[ NSLocalizedString(@"Devices", nil), @(-1) ],
              @[ deviceName(), @(LGSourceMessages) ],
              @[ NSLocalizedString(@"Reports", nil), @(-1) ],
              @[ NSLocalizedString(@"Crash Reports", nil), @(LGSourceCrashReports) ],
              @[ NSLocalizedString(@"Spin Reports", nil), @(LGSourceSpinReports) ],
              @[ NSLocalizedString(@"Log Reports", nil), @(LGSourceLogReports) ],
              @[ NSLocalizedString(@"Diagnostic Reports", nil), @(LGSourceDiagnosticReports) ],
              @[ @"system.log", @(LGSourceSystemLog) ] ];
}

static NSArray *diagnosticFolders(void)
{
    return @[ @"/Library/Logs/DiagnosticReports",
              [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/DiagnosticReports"] ];
}

static NSArray *sourceFolders(LGSource source)
{
    switch (source) {
    case LGSourceCrashReports:
    case LGSourceSpinReports:
    case LGSourceDiagnosticReports:
        return diagnosticFolders();
    case LGSourceLogReports:
        return @[ @"/var/log", @"/Library/Logs", [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs"] ];
    default:
        return @[];
    }
}

/* A file a source lists: crash reports (.crash, .ips that are not spins),
   spin and hang reports, or any file. */
static BOOL sourceTakes(LGSource source, NSString *name)
{
    NSString *ext = [[name pathExtension] lowercaseString];
    BOOL spin = [ext isEqual:@"spin"] || [ext isEqual:@"hang"] ||
                [name rangeOfString:@".spin" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [name rangeOfString:@".hang" options:NSCaseInsensitiveSearch].location != NSNotFound;

    switch (source) {
    case LGSourceCrashReports:
        return !spin && ([ext isEqual:@"crash"] || [ext isEqual:@"ips"]);
    case LGSourceSpinReports:
        return spin;
    default:
        return YES;
    }
}

/* ---- The bar's symbols: drawn here, black on clear (templates) ---- */

typedef NS_ENUM(NSInteger, LGSymbol) {
    LGSymbolStart, LGSymbolPause, LGSymbolNow, LGSymbolClear, LGSymbolReload, LGSymbolInfo,
};

static NSImage *symbol(LGSymbol which)
{
    NSImage *image = [NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1.2, 1.2, 13.6, 13.6)];
        NSBezierPath *p = [NSBezierPath bezierPath];

        [[NSColor blackColor] set];
        [ring setLineWidth:1.3];
        switch (which) {
        case LGSymbolStart:
            [ring stroke];
            [p moveToPoint:NSMakePoint(6.3, 4.8)];
            [p lineToPoint:NSMakePoint(11.4, 8)];
            [p lineToPoint:NSMakePoint(6.3, 11.2)];
            [p closePath];
            [p fill];
            break;
        case LGSymbolPause:
            [ring stroke];
            [[NSBezierPath bezierPathWithRect:NSMakeRect(5.6, 5, 1.8, 6)] fill];
            [[NSBezierPath bezierPathWithRect:NSMakeRect(8.6, 5, 1.8, 6)] fill];
            break;
        case LGSymbolNow:
            /* A clock at the present: its hands. */
            [ring stroke];
            [p moveToPoint:NSMakePoint(8, 8)];
            [p lineToPoint:NSMakePoint(8, 12)];
            [p moveToPoint:NSMakePoint(8, 8)];
            [p lineToPoint:NSMakePoint(10.8, 6.4)];
            [p setLineWidth:1.4];
            [p setLineCapStyle:NSRoundLineCapStyle];
            [p stroke];
            break;
        case LGSymbolClear:
            [ring stroke];
            [p moveToPoint:NSMakePoint(5.6, 5.6)];
            [p lineToPoint:NSMakePoint(10.4, 10.4)];
            [p moveToPoint:NSMakePoint(5.6, 10.4)];
            [p lineToPoint:NSMakePoint(10.4, 5.6)];
            [p setLineWidth:1.4];
            [p setLineCapStyle:NSRoundLineCapStyle];
            [p stroke];
            break;
        case LGSymbolReload: {
            /* Most of a circle, its arrowhead at the open end. */
            [p appendBezierPathWithArcWithCenter:NSMakePoint(8, 8) radius:5.4 startAngle:60 endAngle:350];
            [p setLineWidth:1.4];
            [p setLineCapStyle:NSRoundLineCapStyle];
            [p stroke];
            NSBezierPath *head = [NSBezierPath bezierPath];
            [head moveToPoint:NSMakePoint(10.1, 14.4)];
            [head lineToPoint:NSMakePoint(11.6, 10.6)];
            [head lineToPoint:NSMakePoint(7.6, 10.7)];
            [head closePath];
            [head fill];
            break;
        }
        case LGSymbolInfo:
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1, 1, 14, 14)] fill];
            [[NSGraphicsContext currentContext] setCompositingOperation:NSCompositingOperationDestinationOut];
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(7, 10.4, 2, 2)] fill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(7.1, 3.6, 1.8, 5.6) xRadius:0.6 yRadius:0.6] fill];
            break;
        }
        return YES;
    }];
    [image setTemplate:YES];
    return image;
}

static NSTextField *label(NSString *text, NSRect frame, NSFont *font, NSColor *color)
{
    NSTextField *f = [[NSTextField alloc] initWithFrame:frame];

    [f setStringValue:text];
    [f setBezeled:NO];
    [f setDrawsBackground:NO];
    [f setEditable:NO];
    [f setSelectable:NO];
    [f setFont:font];
    [f setTextColor:color];
    return f;
}

static NSTextView *textView(NSScrollView **scrollOut, NSRect frame)
{
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    NSTextView *text = [[NSTextView alloc] initWithFrame:[[scroll contentView] bounds]];

    [text setEditable:NO];
    [text setSelectable:YES];
    [text setFont:[NSFont userFixedPitchFontOfSize:12]];
    [text setTextContainerInset:NSMakeSize(6, 6)];
    [text setAutoresizingMask:NSViewWidthSizable];
    [scroll setDocumentView:text];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    *scrollOut = scroll;
    return text;
}

/* The bar: Files' grey, and a line under it. */
@interface LGBarView : NSView
@end

@implementation LGBarView
- (void)drawRect:(NSRect)dirty
{
    /* With an appearance theme, the theme's title bar and lines. */
    BOOL theme = _NSAppearanceThemeActive();
    [(theme ? [NSColor windowFrameColor] : FilesDark() ? [NSColor colorWithGenericGamma22White:0.17 alpha:1]
                                                        : FilesGray(0.82, 1)) set];
    NSRectFill(dirty);
    [(theme ? [NSColor separatorColor] : FilesDark() ? [NSColor colorWithGenericGamma22White:0.09 alpha:1]
                                                      : FilesGray(0.74, 1)) set];
    NSRectFill(NSMakeRect(0, 0, NSWidth([self bounds]), 1));
}
@end

/* A thin line across (between the bar, the tabs and the list). */
@interface LGRule : NSView
@end

@implementation LGRule
- (void)drawRect:(NSRect)dirty
{
    [[NSColor separatorColor] set];
    NSRectFill([self bounds]);
}
@end

/* The sidebar's background: the window's, a shade darker, its edge a line. */
static NSColor *LGSidebarColor(void)
{
    return [[NSColor windowBackgroundColor] blendedColorWithFraction:0.04 ofColor:[NSColor blackColor]];
}

/* The sidebar's list: the chosen row a rounded shape inside the row, as
   Files' sidebar (asked for on 20 Dec 2026). */
@interface LGSidebarTable : NSTableView
@end

@implementation LGSidebarTable
- (void)highlightSelectionInClipRect:(NSRect)clip
{
    BOOL emphasized = [[self window] isKeyWindow] && [[self window] firstResponder] == self;
    /* Without the keyboard: a grey that stands out from the sidebar's
       (darker in the light appearance; asked for on 20 Dec 2026). */
    [(emphasized ? [NSColor alternateSelectedControlColor]
                 : FilesDark() ? [NSColor unemphasizedSelectedContentBackgroundColor]
                               : [NSColor colorWithGenericGamma22White:0.76 alpha:1]) setFill];
    NSIndexSet *rows = [self selectedRowIndexes];
    for (NSUInteger row = [rows firstIndex]; row != NSNotFound; row = [rows indexGreaterThanIndex:row]) {
        NSRect r = NSInsetRect([self rectOfRow:(NSInteger)row], 8, 1);
        if (NSIntersectsRect(r, clip))
            [[NSBezierPath bezierPathWithRoundedRect:r xRadius:5 yRadius:5] fill];
    }
}
@end

/* The sidebar's text in the middle of its row (and so of the chosen
   row's shape), not at its top. */
@interface LGSidebarCell : NSTextFieldCell
@end

@implementation LGSidebarCell
- (NSRect)titleRectForBounds:(NSRect)bounds
{
    NSRect r = [super titleRectForBounds:bounds];
    CGFloat h = ceil([[self attributedStringValue] size].height);
    if (h > 0 && h < NSHeight(r)) {
        r.origin.y += floor((NSHeight(r) - h) / 2);
        r.size.height = h;
    }
    return r;
}

- (void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)view
{
    [super drawInteriorWithFrame:[self titleRectForBounds:frame] inView:view];
}
@end

@interface LGSidebarBackground : NSView
@end

@implementation LGSidebarBackground
- (void)drawRect:(NSRect)dirty
{
    [LGSidebarColor() set];
    NSRectFill(dirty);
    [[NSColor separatorColor] set];
    NSRectFill(NSMakeRect(NSMaxX([self bounds]) - 1, 0, 1, NSHeight([self bounds])));
}
@end

@implementation LGWindowController {
    NSTableView *_sidebar, *_table, *_fileTable;
    NSView *_messagesView, *_filesView, *_placeholder, *_tabs;
    NSScrollView *_tableScroll, *_detailScroll;
    NSTextField *_title, *_countLabel;
    NSButton *_startButton, *_nowButton, *_clearButton, *_reloadButton, *_infoButton;
    NSSegmentedControl *_tabControl;
    NSSearchField *_searchField;
    NSTextView *_detail, *_fileText;
    NSMutableArray<LGMessage *> *_all;
    NSArray<LGMessage *> *_visible;
    NSArray<NSString *> *_files;
    NSArray<NSArray *> *_rows;
    BOOL _started, _paused, _showInfo, _errorsOnly;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 640)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask |
                  NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    /* As Files and System Preferences: one bar, the window's buttons and
       the app's controls in it; the source's name says where one is. */
    [window setTitleVisibility:NSWindowTitleHidden];
    [window setTitlebarAppearsTransparent:YES];
    if ([window respondsToSelector:@selector(_setTitlebarHeight:)])
        [window _setTitlebarHeight:BAR];

    /* Kept when closed: the Dock's icon shows it again. */
    [window setReleasedWhenClosed:NO];
    if ((self = [super initWithWindow:window]) == nil)
        return nil;
    _all = [NSMutableArray array];
    _visible = @[];
    _files = @[];
    _rows = sidebarRows();
    _processFilter = _subsystemFilter = _searchString = @"";
    _reader = [LGLogReader new];
    __weak LGWindowController *weakSelf = self;
    _reader.handler = ^(NSArray *messages) {
        [weakSelf addMessages:messages];
    };
    [self makeViews];
    /* Nothing is read until Start: streaming costs the system (as the
       reference says too). */
    [self setSource:LGSourceMessages];
    return self;
}

- (NSTableColumn *)column:(NSString *)identifier title:(NSString *)title width:(CGFloat)width
{
    NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier:identifier];

    [[c headerCell] setStringValue:title];
    [c setWidth:width];
    [c setEditable:NO];
    return c;
}

- (NSTableView *)tableIn:(NSView *)parent frame:(NSRect)frame autoresizing:(NSUInteger)mask
{
    return [self tableIn:parent frame:frame autoresizing:mask class:[NSTableView class]];
}

- (NSTableView *)tableIn:(NSView *)parent frame:(NSRect)frame autoresizing:(NSUInteger)mask class:(Class)tableClass
{
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    NSTableView *table = [[tableClass alloc] initWithFrame:[[scroll contentView] bounds]];

    [table setDataSource:self];
    [table setDelegate:self];
    [scroll setDocumentView:table];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setAutoresizingMask:mask];
    [parent addSubview:scroll];
    return table;
}

/* A bar button: its symbol, no border, its name as its tip. */
- (NSButton *)barButton:(LGSymbol)which title:(NSString *)title action:(SEL)action x:(CGFloat)x top:(CGFloat)top
{
    NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x, top, 28, BAR_BUTTON)];

    [b setImage:symbol(which)];
    [b setTitle:@""];
    [b setToolTip:title];
    [b setImagePosition:NSImageOnly];
    [b setBordered:NO];
    [b setFont:[NSFont systemFontOfSize:10]];
    [b setTarget:self];
    [b setAction:action];
    [b setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    return b;
}

- (void)makeViews
{
    NSWindow *window = [self window];
    NSView *content = [window contentView];
    NSRect bounds = [content bounds];
    CGFloat w = NSWidth(bounds) - SIDEBAR, h = NSHeight(bounds);
    NSScrollView *scroll;

    [window setTitle:NSLocalizedString(@"Logs", nil)];
    [window setMinSize:NSMakeSize(880, 440)];

    /* The sidebar. */
    LGSidebarBackground *side = [[LGSidebarBackground alloc] initWithFrame:NSMakeRect(0, 0, SIDEBAR, h - BAR)];
    [side setAutoresizingMask:NSViewHeightSizable];
    [content addSubview:side];
    _sidebar = [self tableIn:side frame:NSMakeRect(0, 0, SIDEBAR - 1, h - BAR - 8) autoresizing:NSViewHeightSizable
                       class:[LGSidebarTable class]];
    [[_sidebar enclosingScrollView] setDrawsBackground:NO];
    [[[_sidebar enclosingScrollView] contentView] setDrawsBackground:NO];
    [[_sidebar enclosingScrollView] setHasVerticalScroller:NO];
    NSTableColumn *source = [self column:@"source" title:@"" width:SIDEBAR - 6];
    [source setDataCell:[LGSidebarCell new]];
    [_sidebar addTableColumn:source];
    [_sidebar setHeaderView:nil];
    [_sidebar setRowHeight:24];
    [_sidebar setBackgroundColor:LGSidebarColor()];
    [_sidebar setIntercellSpacing:NSMakeSize(0, 0)];

    /* The bar, across the window: the window's buttons over the sidebar;
       the source's name and count over the list; the buttons; the search. */
    CGFloat W = NSWidth(bounds);
    LGBarView *bar = [[LGBarView alloc] initWithFrame:NSMakeRect(0, h - BAR, W, BAR)];
    [bar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [content addSubview:bar];
    _title = label(@"", NSMakeRect(SIDEBAR + 14, floor(BAR / 2) - 9, 200, 18), [NSFont boldSystemFontOfSize:13], [NSColor labelColor]);
    _countLabel = label(@"", NSMakeRect(SIDEBAR + 120, floor(BAR / 2) - 9, 200, 16), [NSFont systemFontOfSize:11], [NSColor secondaryLabelColor]);
    [bar addSubview:_title];
    [bar addSubview:_countLabel];
    CGFloat x = W - 12 - 210 - 12 - 5 * 30, by = floor((BAR - BAR_BUTTON) / 2);
    _startButton = [self barButton:LGSymbolStart title:NSLocalizedString(@"Start", nil)
                            action:@selector(startStreaming:) x:x top:by];
    _nowButton = [self barButton:LGSymbolNow title:NSLocalizedString(@"Now", nil)
                          action:@selector(showNow:) x:x + 30 top:by];
    _clearButton = [self barButton:LGSymbolClear title:NSLocalizedString(@"Clear", nil)
                            action:@selector(clear:) x:x + 60 top:by];
    _reloadButton = [self barButton:LGSymbolReload title:NSLocalizedString(@"Reload", nil)
                             action:@selector(reload:) x:x + 90 top:by];
    _infoButton = [self barButton:LGSymbolInfo title:NSLocalizedString(@"Info", nil)
                           action:@selector(toggleInfo:) x:x + 120 top:by];
    for (NSButton *b in @[ _startButton, _nowButton, _clearButton, _reloadButton, _infoButton ])
        [bar addSubview:b];
    _searchField = [[NSSearchField alloc] initWithFrame:NSMakeRect(W - 222, floor((BAR - BAR_FIELD) / 2), 210, BAR_FIELD)];
    [[_searchField cell] setPlaceholderString:NSLocalizedString(@"Search", nil)];
    [_searchField setTarget:self];
    [_searchField setAction:@selector(searchChanged:)];
    [_searchField setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [bar addSubview:_searchField];

    /* The messages: the tabs, the list (or, empty, how to start), the
       selected one in full. */
    CGFloat mh = h - BAR;
    _messagesView = [[NSView alloc] initWithFrame:NSMakeRect(SIDEBAR, 0, w, mh)];
    [_messagesView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [content addSubview:_messagesView];
    _tabs = [[NSView alloc] initWithFrame:NSMakeRect(0, mh - TABS, w, TABS)];
    [_tabs setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [_messagesView addSubview:_tabs];
    _tabControl = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(12, 4, 250, 22)];
    [_tabControl setSegmentCount:2];
    [_tabControl setLabel:NSLocalizedString(@"All Messages", nil) forSegment:0];
    [_tabControl setLabel:NSLocalizedString(@"Errors and Faults", nil) forSegment:1];
    [_tabControl setWidth:116 forSegment:0];
    [_tabControl setWidth:130 forSegment:1];
    [_tabControl setFont:[NSFont systemFontOfSize:11]];
    [_tabControl setTarget:self];
    [_tabControl setAction:@selector(tabChanged:)];
    [_tabControl setAutoresizingMask:NSViewMinYMargin];
    [_tabs addSubview:_tabControl];
    LGRule *rule = [[LGRule alloc] initWithFrame:NSMakeRect(0, 0, w, 1)];
    [rule setAutoresizingMask:NSViewWidthSizable];
    [_tabs addSubview:rule];

    _table = [self tableIn:_messagesView frame:NSMakeRect(0, 0, w, mh - TABS)
        autoresizing:NSViewWidthSizable | NSViewHeightSizable];
    _tableScroll = [_table enclosingScrollView];
    /* A mark for errors and faults, the time of day (the date and the
       rest in the detail), the process; the message takes what is left. */
    [_table addTableColumn:[self column:@"type" title:@"" width:18]];
    [_table addTableColumn:[self column:@"timestamp" title:NSLocalizedString(@"Time", nil) width:96]];
    [_table addTableColumn:[self column:@"process" title:NSLocalizedString(@"Process", nil) width:140]];
    [_table addTableColumn:[self column:@"message" title:NSLocalizedString(@"Message", nil) width:300]];
    [_table setColumnAutoresizingStyle:NSTableViewLastColumnOnlyAutoresizingStyle];
    [_table setUsesAlternatingRowBackgroundColors:YES];
    [self fitMessageColumn];

    _detail = textView(&scroll, NSMakeRect(0, 0, w, DETAIL));
    _detailScroll = scroll;
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];
    [scroll setHidden:YES];
    [_messagesView addSubview:scroll];

    /* Empty and not streaming: what the list will show, and Start. */
    _placeholder = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w, mh - TABS)];
    [_placeholder setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    CGFloat cy = floor((mh - TABS) / 2);
    NSTextField *none = label(NSLocalizedString(@"No Messages", nil), NSMakeRect(0, cy + 14, w, 24),
                              [NSFont boldSystemFontOfSize:17], [NSColor secondaryLabelColor]);
    NSTextField *cost = label(NSLocalizedString(@"Streaming log messages affects the system's performance.", nil),
                              NSMakeRect(0, cy - 8, w, 18), [NSFont systemFontOfSize:12], [NSColor secondaryLabelColor]);
    for (NSTextField *f in @[ none, cost ]) {
        [f setAlignment:NSCenterTextAlignment];
        [f setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin | NSViewMaxYMargin];
        [_placeholder addSubview:f];
    }
    NSButton *start = [[NSButton alloc] initWithFrame:NSMakeRect(floor(w / 2) - 90, cy - 38, 180, 20)];
    [start setBordered:NO];
    [start setImage:symbol(LGSymbolStart)];
    [start setImagePosition:NSImageLeft];
    [start setAttributedTitle:[[NSAttributedString alloc] initWithString:NSLocalizedString(@"Start streaming", nil)
        attributes:@{ NSForegroundColorAttributeName: [NSColor controlAccentColor],
                      NSFontAttributeName: [NSFont systemFontOfSize:12] }]];
    [start setTarget:self];
    [start setAction:@selector(startStreaming:)];
    [start setAutoresizingMask:NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin | NSViewMaxYMargin];
    [_placeholder addSubview:start];
    [_messagesView addSubview:_placeholder];

    /* A report source: its files, the selected one's text. */
    _filesView = [[NSView alloc] initWithFrame:NSMakeRect(SIDEBAR, 0, w, mh)];
    [_filesView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [content addSubview:_filesView];
    _fileTable = [self tableIn:_filesView frame:NSMakeRect(0, floor(mh * 0.6), w, mh - floor(mh * 0.6))
        autoresizing:NSViewWidthSizable | NSViewMinYMargin];
    [_fileTable addTableColumn:[self column:@"name" title:NSLocalizedString(@"Name", nil) width:360]];
    [_fileTable addTableColumn:[self column:@"date" title:NSLocalizedString(@"Date Modified", nil) width:170]];
    [_fileTable addTableColumn:[self column:@"size" title:NSLocalizedString(@"Size", nil) width:80]];
    [_fileTable addTableColumn:[self column:@"folder" title:NSLocalizedString(@"Folder", nil) width:220]];
    [_fileTable setUsesAlternatingRowBackgroundColors:YES];
    rule = [[LGRule alloc] initWithFrame:NSMakeRect(0, floor(mh * 0.6) - 1, w, 1)];
    [rule setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [_filesView addSubview:rule];
    _fileText = textView(&scroll, NSMakeRect(0, 0, w, floor(mh * 0.6) - 1));
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_filesView addSubview:scroll];

    /* Centered the first time; then where it was left (the frame saved as
       it moves and resizes), as on the reference. Last: the views follow
       the saved size. */
    [window center];
    [window setFrameAutosaveName:@"Logs"];
}

/* ---- The bar's state ---- */

- (BOOL)isStreaming
{
    return _started && !_paused;
}

/* The bar and the tabs as the source and the stream are. */
- (void)updateBar
{
    BOOL messages = _source == LGSourceMessages;
    NSInteger row = [self rowForSource:_source];

    [_title setStringValue:row >= 0 ? _rows[row][0] : @""];
    /* The count after the name, on its line. */
    NSRect t = [_title frame];
    t.size.width = MIN(ceil([[_title cell] cellSize].width), 220);
    [_title setFrame:t];
    NSRect c = [_countLabel frame];
    c.origin.x = NSMaxX(t) + 8;
    [_countLabel setFrame:c];
    if (messages) {
        NSString *count = [_visible count] == 1 ? NSLocalizedString(@"1 message", nil)
            : [NSString stringWithFormat:NSLocalizedString(@"%lu messages", nil), (unsigned long)[_visible count]];
        if (_paused)
            count = [count stringByAppendingString:NSLocalizedString(@" — paused", nil)];
        [_countLabel setStringValue:count];
    } else
        [_countLabel setStringValue:[_files count] == 1 ? NSLocalizedString(@"1 report", nil)
            : [NSString stringWithFormat:NSLocalizedString(@"%lu reports", nil), (unsigned long)[_files count]]];
    [_startButton setImage:symbol(self.streaming ? LGSymbolPause : LGSymbolStart)];
    [_startButton setToolTip:self.streaming ? NSLocalizedString(@"Pause", nil) : NSLocalizedString(@"Start", nil)];
    [_startButton setEnabled:messages];
    [_nowButton setEnabled:messages && _started];
    [_clearButton setEnabled:messages && [_all count] > 0];
    [_reloadButton setEnabled:YES];
    [_infoButton setEnabled:messages];
    [_infoButton setState:_showInfo ? NSOnState : NSOffState];
    [_searchField setEnabled:messages];
    [_tabControl setSelectedSegment:_errorsOnly ? 1 : 0];
    [_placeholder setHidden:!messages || [_visible count] > 0 || _started];
    [_tableScroll setHidden:messages && [_visible count] == 0 && !_started];
}

/* The list over the detail when Info shows it. */
- (void)layoutMessages
{
    NSRect area = [_messagesView bounds];
    CGFloat listTop = NSHeight(area) - TABS, bottom = _showInfo ? DETAIL + 1 : 0;

    [_detailScroll setHidden:!_showInfo];
    [_detailScroll setFrame:NSMakeRect(0, 0, NSWidth(area), DETAIL)];
    [_tableScroll setFrame:NSMakeRect(0, bottom, NSWidth(area), listTop - bottom)];
    [self fitMessageColumn];
}

/* ---- The messages ---- */

/* The message column takes the width the others leave (at least its
   own minimum); the others keep theirs. */
- (void)fitMessageColumn
{
    NSArray *columns = [_table tableColumns];
    CGFloat others = [_table intercellSpacing].width * [columns count];
    CGFloat width = NSWidth([[_table enclosingScrollView] documentVisibleRect]);

    for (NSUInteger i = 0; i + 1 < [columns count]; i++)
        others += [columns[i] width];
    if ([columns count] > 0)
        [[columns lastObject] setWidth:MAX(200, floor(width - others))];
    [_table tile];
}

/* New messages: only they go through the filters, and the table grows
   by them (filtering every message kept again for each new group cost
   more the longer the window stayed open). */
- (void)addMessages:(NSArray *)messages
{
    BOOL atEnd = [self isAtEnd];
    NSMutableArray *visible = [_visible mutableCopy];

    [_all addObjectsFromArray:messages];
    for (LGMessage *m in messages)
        if ([self passes:m])
            [visible addObject:m];
    if ([_all count] > MAX_MESSAGES) {
        NSRange gone = NSMakeRange(0, [_all count] - MAX_MESSAGES);
        NSSet *dropped = [NSSet setWithArray:[_all subarrayWithRange:gone]];
        [_all removeObjectsInRange:gone];
        NSUInteger keep = 0;
        while (keep < [visible count] && [dropped containsObject:visible[keep]])
            keep++;
        [visible removeObjectsInRange:NSMakeRange(0, keep)];
    }
    _visible = visible;
    [self showVisibleScrollingToEnd:atEnd];
}

/* Following the newest: nothing selected and the last row in sight (a
   look further up is not pulled back down by each new message). */
- (BOOL)isAtEnd
{
    NSInteger rows = [_table numberOfRows];
    NSRect visible = [[_table enclosingScrollView] documentVisibleRect];

    return rows == 0 || ([_table selectedRow] < 0 && NSMaxY(visible) >= NSMaxY([_table rectOfRow:rows - 1]) - 1);
}

- (void)showVisibleScrollingToEnd:(BOOL)atEnd
{
    [_table noteNumberOfRowsChanged];
    [_table setNeedsDisplay:YES];
    if (atEnd && [_visible count])
        [_table scrollRowToVisible:[_visible count] - 1];
    [self updateBar];
}

- (NSArray *)messages
{
    return [_all copy];
}

- (NSArray *)visibleMessages
{
    return _visible;
}

static BOOL has(NSString *text, NSString *part)
{
    return [part length] == 0 || [text rangeOfString:part options:NSCaseInsensitiveSearch].location != NSNotFound;
}

/* The search: words that each must be found in the message, its process,
   subsystem or category; "process:", "subsystem:" and "category:" before
   a word look only there. */
- (BOOL)matchesSearch:(LGMessage *)m
{
    for (NSString *word in [_searchString componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if ([word length] == 0)
            continue;
        NSRange colon = [word rangeOfString:@":"];
        if (colon.location != NSNotFound && colon.location > 0) {
            NSString *key = [[word substringToIndex:colon.location] lowercaseString];
            NSString *value = [word substringFromIndex:colon.location + 1];
            NSString *field = [key isEqual:@"process"] ? m.process : [key isEqual:@"subsystem"] ? m.subsystem
                            : [key isEqual:@"category"] ? m.category : nil;
            if (field != nil) {
                if (!has(field, value))
                    return NO;
                continue;
            }
        }
        if (!has(m.message, word) && !has(m.process, word) && !has(m.subsystem, word) && !has(m.category, word))
            return NO;
    }
    return YES;
}

- (BOOL)passes:(LGMessage *)m
{
    if (_errorsOnly && ![m.type isEqual:@"Error"] && ![m.type isEqual:@"Fault"])
        return NO;
    return has(m.process, _processFilter) && has(m.subsystem, _subsystemFilter) && [self matchesSearch:m];
}

/* Every message through the filters again (when they change). */
- (void)applyFilters
{
    BOOL atEnd = [self isAtEnd];
    NSMutableArray *visible = [NSMutableArray array];

    for (LGMessage *m in _all)
        if ([self passes:m])
            [visible addObject:m];
    _visible = visible;
    [_table reloadData];
    [self showVisibleScrollingToEnd:atEnd];
}

- (void)setProcessFilter:(NSString *)value
{
    _processFilter = [value copy] ?: @"";
    [self applyFilters];
}

- (void)setSubsystemFilter:(NSString *)value
{
    _subsystemFilter = [value copy] ?: @"";
    [self applyFilters];
}

- (void)setSearchString:(NSString *)value
{
    _searchString = [value copy] ?: @"";
    [_searchField setStringValue:_searchString];
    [self applyFilters];
}

- (void)searchChanged:(id)sender
{
    _searchString = [_searchField stringValue] ?: @"";
    [self applyFilters];
}

/* ---- Level, tabs, streaming ---- */

- (LGLevel)readLevel
{
    return _includeDebug ? LGLevelDebug : _includeInfo ? LGLevelInfo : LGLevelDefault;
}

/* Read at the level now chosen: again from now on, if streaming. */
- (void)readLevelChanged
{
    if (_started && [self readLevel] != _reader.level) {
        [_reader streamAtLevel:[self readLevel]];
        if (_paused)
            [_reader pause];
    }
}

- (LGLevelChoice)level
{
    return _errorsOnly ? LGChoiceErrors : _includeDebug ? LGChoiceDebug : _includeInfo ? LGChoiceInfo : LGChoiceDefault;
}

- (void)setLevel:(LGLevelChoice)level
{
    if (level == LGChoiceErrors)
        _errorsOnly = YES;
    else {
        _errorsOnly = NO;
        _includeInfo = level == LGChoiceInfo || level == LGChoiceDebug;
        _includeDebug = level == LGChoiceDebug;
        [self readLevelChanged];
    }
    [self applyFilters];
}

- (void)setIncludeInfo:(BOOL)on
{
    _includeInfo = on;
    if (!on)
        _includeDebug = NO;
    [self readLevelChanged];
}

- (void)setIncludeDebug:(BOOL)on
{
    _includeDebug = on;
    if (on)
        _includeInfo = YES;
    [self readLevelChanged];
}

- (IBAction)toggleIncludeInfo:(id)sender
{
    self.includeInfo = !_includeInfo;
}

- (IBAction)toggleIncludeDebug:(id)sender
{
    self.includeDebug = !_includeDebug;
}

- (void)tabChanged:(id)sender
{
    _errorsOnly = [_tabControl selectedSegment] == 1;
    [self applyFilters];
}

- (IBAction)showAllMessages:(id)sender
{
    _errorsOnly = NO;
    [self applyFilters];
}

- (IBAction)showErrorsAndFaults:(id)sender
{
    _errorsOnly = YES;
    [self applyFilters];
}

/* Start: streams from now on; then Pause and Resume. */
- (IBAction)startStreaming:(id)sender
{
    if (!_started) {
        _started = YES;
        _paused = NO;
        [_reader streamAtLevel:[self readLevel]];
        [self updateBar];
    } else
        [self togglePause:sender];
}

- (IBAction)togglePause:(id)sender
{
    if (!_started) {
        [self startStreaming:sender];
        return;
    }
    _paused = !_paused;
    if (_paused)
        [_reader pause];
    else
        [_reader resume];
    [self updateBar];
}

/* Now: the newest message in sight, the list following again. */
- (IBAction)showNow:(id)sender
{
    [_table deselectAll:nil];
    if ([_visible count])
        [_table scrollRowToVisible:[_visible count] - 1];
}

- (IBAction)clear:(id)sender
{
    [_all removeAllObjects];
    [_detail setString:@""];
    [self applyFilters];
}

/* Reload: the messages read again, the last hour's first, then the
   stream; a report source's files listed again. */
- (IBAction)reload:(id)sender
{
    if (_source != LGSourceMessages) {
        [self loadFiles];
        return;
    }
    [_all removeAllObjects];
    [_detail setString:@""];
    _started = YES;
    _paused = NO;
    [_reader startAtLevel:[self readLevel]];
    [self applyFilters];
}

- (IBAction)toggleInfo:(id)sender
{
    _showInfo = !_showInfo;
    [self layoutMessages];
    [self updateBar];
}

/* ---- The sources ---- */

- (NSInteger)rowForSource:(LGSource)source
{
    for (NSUInteger i = 0; i < [_rows count]; i++)
        if ([_rows[i][1] integerValue] == source)
            return (NSInteger)i;
    return -1;
}

- (void)setSource:(LGSource)source
{
    NSInteger row = [self rowForSource:source];

    _source = source;
    if (row >= 0 && [_sidebar selectedRow] != row)
        [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [_messagesView setHidden:source != LGSourceMessages];
    [_filesView setHidden:source == LGSourceMessages];
    if (source != LGSourceMessages)
        [self loadFiles];
    else
        [self layoutMessages];
    [self updateBar];
}

- (void)loadFiles
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray *files = [NSMutableArray array];

    if (_source == LGSourceSystemLog) {
        if ([fm fileExistsAtPath:@"/var/log/system.log"])
            [files addObject:@"/var/log/system.log"];
    } else
        for (NSString *folder in sourceFolders(_source))
            for (NSString *name in [fm contentsOfDirectoryAtPath:folder error:NULL]) {
                NSString *path = [folder stringByAppendingPathComponent:name];
                BOOL dir = NO;
                if ([name hasPrefix:@"."] || ![fm fileExistsAtPath:path isDirectory:&dir] || dir ||
                    !sourceTakes(_source, name))
                    continue;
                [files addObject:path];
            }
    [files sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSDate *da = [[fm attributesOfItemAtPath:a error:NULL] fileModificationDate];
        NSDate *db = [[fm attributesOfItemAtPath:b error:NULL] fileModificationDate];
        return [db compare:da];
    }];
    _files = files;
    [_fileTable reloadData];
    [_fileText setString:([files count] ? @"" : NSLocalizedString(@"There are no reports here.", nil))];
    /* One file (system.log): shown at once. */
    if ([files count] == 1) {
        [_fileTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [self showFile:files[0]];
    }
    [self updateBar];
}

- (NSArray *)files
{
    return _files;
}

- (void)showFile:(NSString *)path
{
    NSData *data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:NULL];
    NSString *text = nil;

    /* Large logs: their last megabyte. */
    if ([data length] > (1 << 20))
        data = [data subdataWithRange:NSMakeRange([data length] - (1 << 20), 1 << 20)];
    if (data != nil)
        text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?:
            [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    [_fileText setString:text ?: NSLocalizedString(@"This file could not be read.", nil)];
    [_fileText scrollRangeToVisible:NSMakeRange([[_fileText string] length], 0)];
}

- (NSString *)shownText
{
    return _source == LGSourceMessages ? [_detail string] : [_fileText string];
}

- (IBAction)reveal:(id)sender
{
    NSInteger row = [_fileTable selectedRow];

    if (_source != LGSourceMessages && row >= 0 && row < (NSInteger)[_files count])
        [[NSWorkspace sharedWorkspace] selectFile:_files[row] inFileViewerRootedAtPath:@""];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    SEL action = [item action];

    if (action == @selector(startStreaming:) || action == @selector(togglePause:)) {
        [item setTitle:self.streaming ? NSLocalizedString(@"Pause", nil)
                      : _started ? NSLocalizedString(@"Resume", nil) : NSLocalizedString(@"Start Streaming", nil)];
        return _source == LGSourceMessages;
    }
    if (action == @selector(toggleIncludeInfo:)) {
        [item setState:_includeInfo ? NSOnState : NSOffState];
        return YES;
    }
    if (action == @selector(toggleIncludeDebug:)) {
        [item setState:_includeDebug ? NSOnState : NSOffState];
        return YES;
    }
    if (action == @selector(toggleInfo:)) {
        [item setState:_showInfo ? NSOnState : NSOffState];
        return _source == LGSourceMessages;
    }
    if (action == @selector(showAllMessages:) || action == @selector(showErrorsAndFaults:)) {
        BOOL errors = action == @selector(showErrorsAndFaults:);
        [item setState:errors == _errorsOnly ? NSOnState : NSOffState];
        return _source == LGSourceMessages;
    }
    if (action == @selector(showNow:))
        return _source == LGSourceMessages && _started;
    if (action == @selector(clear:))
        return _source == LGSourceMessages && [_all count] > 0;
    if (action == @selector(reveal:))
        return _source != LGSourceMessages && [_fileTable selectedRow] >= 0;
    return YES;
}

/* ---- The tables ---- */

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
    if (table == _sidebar)
        return (NSInteger)[_rows count];
    if (table == _table)
        return (NSInteger)[_visible count];
    return (NSInteger)[_files count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    NSString *key = [column identifier];

    if (table == _sidebar) {
        BOOL heading = [_rows[row][1] integerValue] < 0;
        return heading ? _rows[row][0] : [@"   " stringByAppendingString:_rows[row][0]];
    }
    if (table == _table) {
        LGMessage *m = _visible[row];
        /* "2026-11-28 07:14:14.678097+0000": 07:14:14.678 */
        if ([key isEqual:@"timestamp"] && [m.timestamp length] >= 23)
            return [m.timestamp substringWithRange:NSMakeRange(11, 12)];
        /* Errors and faults marked with a dot, the others not. */
        if ([key isEqual:@"type"])
            return [m.type isEqual:@"Error"] || [m.type isEqual:@"Fault"] ? @"●" : @"";
        return [m valueForKey:key];
    }

    NSString *path = _files[row];
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    if ([key isEqual:@"name"])
        return [path lastPathComponent];
    if ([key isEqual:@"folder"])
        return [path stringByDeletingLastPathComponent];
    if ([key isEqual:@"size"])
        return [NSByteCountFormatter stringFromByteCount:(long long)[attributes fileSize]
            countStyle:NSByteCountFormatterCountStyleFile];
    NSDateFormatter *when = [NSDateFormatter new];
    [when setDateStyle:NSDateFormatterShortStyle];
    [when setTimeStyle:NSDateFormatterMediumStyle];
    return [when stringFromDate:[attributes fileModificationDate]];
}

- (BOOL)tableView:(NSTableView *)table shouldSelectRow:(NSInteger)row
{
    return table != _sidebar || [_rows[row][1] integerValue] >= 0;
}

/* The sidebar's headings small and grey; the messages' marks yellow for
   errors and red for faults, as the reference's. */
- (void)tableView:(NSTableView *)table willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    if (![cell respondsToSelector:@selector(setTextColor:)])
        return;
    if (table == _sidebar) {
        BOOL heading = [_rows[row][1] integerValue] < 0;
        [cell setFont:heading ? [NSFont boldSystemFontOfSize:11] : [NSFont systemFontOfSize:13]];
        [cell setTextColor:heading ? [NSColor secondaryLabelColor] : [NSColor labelColor]];
        return;
    }
    if (table != _table)
        return;
    if ([[column identifier] isEqual:@"type"]) {
        NSString *type = _visible[row].type;
        [cell setTextColor:[type isEqual:@"Fault"] ? [NSColor systemRedColor] : [NSColor systemYellowColor]];
        [cell setAlignment:NSCenterTextAlignment];
    } else
        [cell setTextColor:[NSColor controlTextColor]];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note
{
    NSTableView *table = [note object];
    NSInteger row = [table selectedRow];

    if (table == _sidebar) {
        if (row >= 0 && row < (NSInteger)[_rows count]) {
            NSInteger source = [_rows[row][1] integerValue];
            if (source >= 0 && source != _source)
                [self setSource:source];
        }
    } else if (table == _table) {
        if (row >= 0 && row < (NSInteger)[_visible count]) {
            LGMessage *m = _visible[row];
            [_detail setString:[NSString stringWithFormat:@"%@\n%@: %@\n%@: %@ [%d]\n%@: %@\n%@: %@\n\n%@",
                m.timestamp, NSLocalizedString(@"Type", nil), m.type,
                NSLocalizedString(@"Process", nil), m.process, m.pid,
                NSLocalizedString(@"Subsystem", nil), [m.subsystem length] ? m.subsystem : @"—",
                NSLocalizedString(@"Category", nil), [m.category length] ? m.category : @"—", m.message]];
        }
    } else if (table == _fileTable) {
        if (row >= 0 && row < (NSInteger)[_files count])
            [self showFile:_files[row]];
    }
}

@end
