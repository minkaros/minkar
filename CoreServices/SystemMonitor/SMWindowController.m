/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "SMWindowController.h"
#import "SMGraphView.h"
#import "FilesColors.h"
#include <signal.h>

@interface NSWindow (MinkarTitlebar)
- (void)_setTitlebarHeight:(CGFloat)height;
@end

/* The bar (the title bar, with the controls in it) 39 points high, its
   controls 23, as Files' and System Preferences' (decided 20 Dec 2026). */
static const CGFloat kBarHeight = 39, kControlHeight = 23;

static NSString *const SMUpdateIntervalKey = @"UpdateInterval";
static NSString *const SMProcessFilterKey = @"ProcessFilter";

static NSString *bytes(double value)
{
    static NSString *const units[] = { @"bytes", @"KB", @"MB", @"GB", @"TB" };
    int u = 0;

    while (value >= 1000 && u < 4) {
        value /= 1000;
        u++;
    }
    if (u == 0)
        return [NSString stringWithFormat:@"%.0f %@", value, NSLocalizedString(units[0], nil)];
    return [NSString stringWithFormat:value < 10 ? @"%.1f %@" : @"%.0f %@", value, units[u]];
}

static NSString *rate(double value)
{
    return [NSString stringWithFormat:NSLocalizedString(@"%@/s", nil), bytes(value)];
}

/* The columns of each tab: identifier (the SMProcess key), title, width. */
static NSArray *columnsForTab(SMTab tab)
{
    NSArray *name = @[ @"name", NSLocalizedString(@"Process Name", nil), @220 ];
    NSArray *pid = @[ @"pid", NSLocalizedString(@"PID", nil), @60 ];
    NSArray *user = @[ @"user", NSLocalizedString(@"User", nil), @90 ];

    switch (tab) {
    case SMTabCPU:
        return @[ name, @[ @"cpuPercent", NSLocalizedString(@"% CPU", nil), @70 ],
            @[ @"cpuTime", NSLocalizedString(@"CPU Time", nil), @80 ],
            @[ @"threads", NSLocalizedString(@"Threads", nil), @60 ], pid, user ];
    case SMTabMemory:
        return @[ name, @[ @"memory", NSLocalizedString(@"Memory", nil), @90 ],
            @[ @"threads", NSLocalizedString(@"Threads", nil), @60 ], pid, user ];
    case SMTabDisk:
        return @[ name, @[ @"bytesWritten", NSLocalizedString(@"Bytes Written", nil), @100 ],
            @[ @"bytesRead", NSLocalizedString(@"Bytes Read", nil), @100 ], pid, user ];
    case SMTabNetwork:
        return @[ @[ @"name", NSLocalizedString(@"Interface", nil), @120 ],
            @[ @"bytesIn", NSLocalizedString(@"Bytes Received", nil), @120 ],
            @[ @"bytesOut", NSLocalizedString(@"Bytes Sent", nil), @120 ],
            @[ @"inRate", NSLocalizedString(@"Received/s", nil), @100 ],
            @[ @"outRate", NSLocalizedString(@"Sent/s", nil), @100 ] ];
    }
    return @[];
}

/* The bar: Files' grey, and a line under it. */
@interface SMBarView : NSView
@end

@implementation SMBarView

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

@implementation SMWindowController {
    NSSegmentedControl *_tabs;
    NSSearchField *_search;
    NSTableView *_table;
    SMGraphView *_graph;
    NSTextField *_summary;
    NSTimer *_timer;
    NSMutableArray *_histories[4];
    NSString *_sortKey[4];
    BOOL _ascending[4];
    NSArray *_rows;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 780, 580)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask |
                  NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    /* As Files and System Preferences: one bar, the window's buttons and
       the app's controls in it; the tabs say where one is, so no title. */
    [window setTitleVisibility:NSWindowTitleHidden];
    [window setTitlebarAppearsTransparent:YES];
    if ([window respondsToSelector:@selector(_setTitlebarHeight:)])
        [window _setTitlebarHeight:kBarHeight];

    /* Kept when closed: the Dock's icon shows it again. */
    [window setReleasedWhenClosed:NO];
    if ((self = [super initWithWindow:window]) == nil)
        return nil;
    _sampler = [SMSampler new];
    _sortKey[SMTabCPU] = @"cpuPercent";
    _sortKey[SMTabMemory] = @"memory";
    _sortKey[SMTabDisk] = @"bytesWritten";
    _sortKey[SMTabNetwork] = @"name";
    _ascending[SMTabNetwork] = YES;
    _searchString = @"";
    for (int i = 0; i < 4; i++)
        _histories[i] = [NSMutableArray array];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    double interval = [defaults doubleForKey:SMUpdateIntervalKey];
    _updateInterval = (interval == 1 || interval == 5) ? interval : 2;
    _processFilter = (SMProcessFilter)MAX(0, MIN(3, [defaults integerForKey:SMProcessFilterKey]));
    [self makeViews];
    [self setTab:SMTabCPU];
    [_sampler sample];
    [self refresh];
    [self startTimer];
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
}

/* Samples at the same pace while a menu is open, a window is moved or
   resized, or an alert waits (common modes): the history's points stay
   one interval apart. The timer holds the controller weakly. */
- (void)startTimer
{
    __weak SMWindowController *weakSelf = self;

    [_timer invalidate];
    _timer = [NSTimer timerWithTimeInterval:_updateInterval repeats:YES block:^(NSTimer *timer) {
        [weakSelf tick:timer];
    }];
    [_timer setTolerance:_updateInterval / 10];
    [[NSRunLoop currentRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)setUpdateInterval:(NSTimeInterval)interval
{
    _updateInterval = (interval == 1 || interval == 5) ? interval : 2;
    [[NSUserDefaults standardUserDefaults] setDouble:_updateInterval forKey:SMUpdateIntervalKey];
    [self startTimer];
}

- (void)setProcessFilter:(SMProcessFilter)filter
{
    _processFilter = filter;
    [[NSUserDefaults standardUserDefaults] setInteger:filter forKey:SMProcessFilterKey];
    [self refresh];
}

- (IBAction)chooseUpdateInterval:(id)sender
{
    [self setUpdateInterval:[sender tag]];
}

- (IBAction)chooseProcessFilter:(id)sender
{
    [self setProcessFilter:[sender tag]];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    if ([item action] == @selector(chooseUpdateInterval:))
        [item setState:[item tag] == (NSInteger)_updateInterval ? NSOnState : NSOffState];
    else if ([item action] == @selector(chooseProcessFilter:))
        [item setState:[item tag] == _processFilter ? NSOnState : NSOffState];
    else if ([item action] == @selector(chooseTab:))
        [item setState:[item tag] == _tab ? NSOnState : NSOffState];
    else if ([item action] == @selector(stopSelectedProcess:) || [item action] == @selector(showProcessInfo:))
        return [self selectedProcess] != nil;
    return YES;
}

- (NSArray *)historyForTab:(SMTab)tab
{
    return [_histories[tab] copy];
}

/* Each sample adds a point to every tab's history. */
- (void)recordHistories
{
    SMSampler *s = _sampler;
    NSArray *points[4] = {
        @[ @(s.userPercent + s.systemPercent), @(s.systemPercent) ],
        @[ @(s.usedMemory) ],
        @[ @(s.readRate), @(s.writeRate) ],
        @[ @(s.inRate), @(s.outRate) ],
    };
    for (int i = 0; i < 4; i++) {
        [_histories[i] addObject:points[i]];
        while ([_histories[i] count] > [SMGraphView capacity])
            [_histories[i] removeObjectAtIndex:0];
    }
    [_graph setNeedsDisplay:YES];
}

/* The toolbar's two symbols, drawn here as template images (the button
   gives them the controls' text color): a stop sign with a cross, to quit
   a process, and an "i" in a circle, to inspect it. */
static NSImage *SMSymbol(BOOL stop)
{
    NSImage *image = [NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [[NSColor blackColor] set];
        if (stop) {
            NSBezierPath *octagon = [NSBezierPath bezierPath];
            for (int i = 0; i < 8; i++) {
                CGFloat a = M_PI / 8 + i * M_PI / 4;
                NSPoint p = NSMakePoint(8 + 7.2 * cos(a), 8 + 7.2 * sin(a));
                if (i == 0) [octagon moveToPoint:p]; else [octagon lineToPoint:p];
            }
            [octagon closePath];
            [octagon setLineWidth:1.4];
            [octagon stroke];
            NSBezierPath *cross = [NSBezierPath bezierPath];
            [cross moveToPoint:NSMakePoint(5.3, 5.3)];
            [cross lineToPoint:NSMakePoint(10.7, 10.7)];
            [cross moveToPoint:NSMakePoint(5.3, 10.7)];
            [cross lineToPoint:NSMakePoint(10.7, 5.3)];
            [cross setLineWidth:1.6];
            [cross setLineCapStyle:NSRoundLineCapStyle];
            [cross stroke];
        } else {
            NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1.2, 1.2, 13.6, 13.6)];
            [circle setLineWidth:1.4];
            [circle stroke];
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(7, 10.2, 2, 2)] fill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(7.1, 3.8, 1.8, 5.4) xRadius:0.6 yRadius:0.6] fill];
        }
        return YES;
    }];
    [image setTemplate:YES];
    return image;
}

- (NSButton *)toolButton:(NSImage *)image action:(SEL)action tip:(NSString *)tip frame:(NSRect)frame
{
    NSButton *button = [[NSButton alloc] initWithFrame:frame];

    [button setBezelStyle:NSRoundedBezelStyle];
    [button setImage:image];
    [button setImagePosition:NSImageOnly];
    [button setToolTip:tip];
    [button setTarget:self];
    [button setAction:action];
    [button setAutoresizingMask:NSViewMinYMargin];
    return button;
}

- (void)makeViews
{
    NSWindow *window = [self window];
    NSView *content = [window contentView];
    NSRect bounds = [content bounds];
    /* The bar's controls, 23 points high, in the middle of it. */
    CGFloat bar = NSHeight(bounds) - kBarHeight, top = bar + floor((kBarHeight - kControlHeight) / 2);

    [window setTitle:NSLocalizedString(@"System Monitor", nil)];
    [window setDelegate:self];
    [window setMinSize:NSMakeSize(680, 440)];
    /* Centered the first time; then where it was left (the frame saved as
       it moves and resizes), as on the reference. */
    [window center];
    [window setFrameAutosaveName:@"SystemMonitor"];

    SMBarView *barView = [[SMBarView alloc] initWithFrame:NSMakeRect(0, bar, NSWidth(bounds), kBarHeight)];
    [barView setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [content addSubview:barView];

    /* After the window's buttons, as Files' back and forward. */
    [content addSubview:[self toolButton:SMSymbol(YES) action:@selector(stopSelectedProcess:)
        tip:NSLocalizedString(@"Quit the selected process", nil) frame:NSMakeRect(92, top, 36, kControlHeight)]];
    [content addSubview:[self toolButton:SMSymbol(NO) action:@selector(showProcessInfo:)
        tip:NSLocalizedString(@"Show information about the selected process", nil) frame:NSMakeRect(132, top, 36, kControlHeight)]];

    _tabs = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(NSMidX(bounds) - 152, top, 304, kControlHeight)];
    [_tabs setSegmentCount:4];
    NSArray *labels = @[ NSLocalizedString(@"CPU", nil), NSLocalizedString(@"Memory", nil),
        NSLocalizedString(@"Disk", nil), NSLocalizedString(@"Network", nil) ];
    for (NSInteger i = 0; i < 4; i++) {
        [_tabs setLabel:labels[i] forSegment:i];
        [_tabs setWidth:76 forSegment:i];
    }
    [_tabs setTarget:self];
    [_tabs setAction:@selector(chooseTab:)];
    [_tabs setAutoresizingMask:NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin];
    [content addSubview:_tabs];

    _search = [[NSSearchField alloc] initWithFrame:NSMakeRect(NSMaxX(bounds) - 172, top, 160, kControlHeight)];
    [[_search cell] setPlaceholderString:NSLocalizedString(@"Search", nil)];
    [_search setTarget:self];
    [_search setAction:@selector(searchChanged:)];
    [_search setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [content addSubview:_search];

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 150, NSWidth(bounds), bar - 150)];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    _table = [[NSTableView alloc] initWithFrame:[[scroll contentView] bounds]];
    /* The name takes the width the others leave, as on the reference. */
    [_table setColumnAutoresizingStyle:NSTableViewFirstColumnOnlyAutoresizingStyle];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setUsesAlternatingRowBackgroundColors:YES];
    [_table setDoubleAction:@selector(showProcessInfo:)];
    [_table setTarget:self];
    [scroll setDocumentView:_table];
    [content addSubview:scroll];

    _graph = [[SMGraphView alloc] initWithFrame:NSMakeRect(NSWidth(bounds) - 312, 12, 300, 126)];
    [_graph setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
    [content addSubview:_graph];

    _summary = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 12, NSWidth(bounds) - 344, 126)];
    [_summary setBezeled:NO];
    [_summary setDrawsBackground:NO];
    [_summary setEditable:NO];
    [_summary setSelectable:YES];
    [_summary setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];
    [content addSubview:_summary];
}

- (void)tick:(NSTimer *)timer
{
    [_sampler sample];
    [self recordHistories];
    [self refresh];
}

/* The columns at their widths, the name's taking what is left (at least
   its own): columns added one by one could leave the first as wide as
   the table, the others out of sight. */
- (void)fitColumns
{
    NSArray *specs = columnsForTab(_tab);
    NSArray *columns = [_table tableColumns];
    CGFloat others = 0, spacing = [_table intercellSpacing].width;
    CGFloat width = NSWidth([[_table enclosingScrollView] documentVisibleRect]);

    for (NSUInteger i = 0; i < [columns count] && i < [specs count]; i++) {
        [columns[i] setWidth:[specs[i][2] doubleValue]];
        if (i > 0)
            others += [specs[i][2] doubleValue];
    }
    others += spacing * [columns count];
    if ([columns count] > 0)
        [columns[0] setWidth:MAX([specs[0][2] doubleValue], floor(width - others))];
    [_table tile];
}

- (void)windowDidResize:(NSNotification *)note
{
    [self fitColumns];
}

- (void)setTab:(SMTab)tab
{
    _tab = tab;
    [_tabs setSelectedSegment:tab];
    for (NSTableColumn *c in [[_table tableColumns] copy])
        [_table removeTableColumn:c];
    for (NSArray *spec in columnsForTab(tab)) {
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:spec[0]];
        [[column headerCell] setStringValue:spec[1]];
        [column setWidth:[spec[2] doubleValue]];
        [column setEditable:NO];
        [_table addTableColumn:column];
    }
    [self fitColumns];
    _graph.history = _histories[tab];
    _graph.maximum = (tab == SMTabCPU) ? 100 : (tab == SMTabMemory ? _sampler.physicalMemory : 0);
    _graph.colors = (tab == SMTabMemory) ? @[ [NSColor systemGreenColor] ] :
        @[ [NSColor controlAccentColor], [NSColor systemRedColor] ];
    [self refresh];
}

- (IBAction)chooseTab:(id)sender
{
    if ([sender isKindOfClass:[NSSegmentedControl class]])
        [self setTab:[(NSSegmentedControl *)sender selectedSegment]];
    else if ([sender isKindOfClass:[NSMenuItem class]])
        [self setTab:[(NSMenuItem *)sender tag]];
}

- (void)searchChanged:(id)sender
{
    [self setSearchString:[_search stringValue]];
}

- (void)setSearchString:(NSString *)string
{
    _searchString = [string copy] ?: @"";
    [self refresh];
}

- (void)sortByKey:(NSString *)key ascending:(BOOL)ascending
{
    _sortKey[_tab] = [key copy];
    _ascending[_tab] = ascending;
    [self refresh];
}

/* A click on a column's header sorts by it; again, the other way. */
- (void)tableView:(NSTableView *)table didClickTableColumn:(NSTableColumn *)column
{
    NSString *key = [column identifier];
    BOOL textual = [key isEqual:@"name"] || [key isEqual:@"user"];

    if ([key isEqual:_sortKey[_tab]])
        [self sortByKey:key ascending:!_ascending[_tab]];
    else
        [self sortByKey:key ascending:textual];
}

- (NSArray *)rows
{
    return _rows;
}

- (void)refresh
{
    NSArray *source = (_tab == SMTabNetwork) ? _sampler.interfaces : _sampler.processes;
    NSString *key = _sortKey[_tab];
    BOOL ascending = _ascending[_tab];
    NSInteger selected = [_table selectedRow];
    id selectedObject = (selected >= 0 && selected < (NSInteger)[_rows count]) ? _rows[selected] : nil;
    pid_t selectedPID = [selectedObject isKindOfClass:[SMProcess class]] ? [(SMProcess *)selectedObject pid] : -1;

    if (_tab != SMTabNetwork && _processFilter != SMFilterAll) {
        uid_t me = getuid();
        NSMutableSet *windowed = [NSMutableSet set];
        if (_processFilter == SMFilterWindowed)
            for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications])
                if ([app activationPolicy] == NSApplicationActivationPolicyRegular)
                    [windowed addObject:@([app processIdentifier])];
        SMProcessFilter filter = _processFilter;
        source = [source filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SMProcess *p, NSDictionary *b) {
            switch (filter) {
            case SMFilterMine: return p.uid == me;
            case SMFilterSystem: return p.uid != me && p.uid < 500;
            case SMFilterWindowed: return [windowed containsObject:@(p.pid)];
            default: return YES;
            }
        }]];
    }
    if ([_searchString length])
        source = [source filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id row, NSDictionary *b) {
            return [[row name] rangeOfString:_searchString options:NSCaseInsensitiveSearch].location != NSNotFound;
        }]];
    _rows = [source sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        id va = [a valueForKey:key], vb = [b valueForKey:key];
        NSComparisonResult r = [va isKindOfClass:[NSString class]] ?
            [va localizedCaseInsensitiveCompare:vb] : [va compare:vb];
        return ascending ? r : -r;
    }];
    [_table reloadData];
    if (selectedPID > 0)
        for (NSUInteger i = 0; i < [_rows count]; i++)
            if ([_rows[i] isKindOfClass:[SMProcess class]] && [(SMProcess *)_rows[i] pid] == selectedPID) {
                [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
                break;
            }
    [self updateSummary];
}

- (void)updateSummary
{
    SMSampler *s = _sampler;
    NSString *text = @"";

    switch (_tab) {
    case SMTabCPU:
        text = [NSString stringWithFormat:NSLocalizedString(@"System: %.1f %%\nUser: %.1f %%\nIdle: %.1f %%\nProcessors: %d\nProcesses: %lu", nil),
            s.systemPercent, s.userPercent, s.idlePercent, s.processors, (unsigned long)[s.processes count]];
        break;
    case SMTabMemory:
        text = [NSString stringWithFormat:NSLocalizedString(@"Physical memory: %@\nMemory used: %@\nCached files: %@\nWired memory: %@\nCompressed: %@\nSwap used: %@", nil),
            bytes(s.physicalMemory), bytes(s.usedMemory), bytes(s.cachedMemory), bytes(s.wiredMemory),
            bytes(s.compressedMemory), bytes(s.swapUsed)];
        _graph.maximum = s.physicalMemory;
        break;
    case SMTabDisk:
        text = [NSString stringWithFormat:NSLocalizedString(@"Data read: %@\nData written: %@", nil),
            rate(s.readRate), rate(s.writeRate)];
        break;
    case SMTabNetwork:
        text = [NSString stringWithFormat:NSLocalizedString(@"Data received: %@\nData sent: %@", nil),
            rate(s.inRate), rate(s.outRate)];
        break;
    }
    [_summary setStringValue:text];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
    return [_rows count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    id object = _rows[row];
    NSString *key = [column identifier];
    id value = [object valueForKey:key];

    if ([key isEqual:@"cpuPercent"])
        return [NSString stringWithFormat:@"%.1f", [value doubleValue]];
    if ([key isEqual:@"cpuTime"]) {
        double t = [value doubleValue];
        return [NSString stringWithFormat:@"%d:%05.2f", (int)(t / 60), fmod(t, 60)];
    }
    if ([key isEqual:@"memory"] || [key hasPrefix:@"bytes"])
        return bytes([value doubleValue]);
    if ([key hasSuffix:@"Rate"])
        return rate([value doubleValue]);
    return value;
}

- (SMProcess *)selectedProcess
{
    NSInteger row = [_table selectedRow];

    if (_tab == SMTabNetwork || row < 0 || row >= (NSInteger)[_rows count])
        return nil;
    return _rows[row];
}

- (BOOL)stopProcess:(pid_t)pid force:(BOOL)force
{
    if (!force) {
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app != nil && [app terminate])
            return YES;
    }
    return kill(pid, force ? SIGKILL : SIGTERM) == 0;
}

- (IBAction)stopSelectedProcess:(id)sender
{
    SMProcess *process = [self selectedProcess];

    if (process == nil) {
        NSBeep();
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:[NSString stringWithFormat:NSLocalizedString(@"Are you sure you want to quit “%@”?", nil),
        process.name]];
    [alert setInformativeText:NSLocalizedString(@"Force Quit ends it at once: changes it has not saved are lost.", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Quit", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Force Quit", nil)];
    NSInteger answer = [alert runModal];
    BOOL done = YES;
    if (answer == NSAlertFirstButtonReturn)
        done = [self stopProcess:process.pid force:NO];
    else if (answer == NSAlertThirdButtonReturn)
        done = [self stopProcess:process.pid force:YES];
    else
        return;
    if (!done) {
        NSAlert *failed = [[NSAlert alloc] init];
        [failed setMessageText:[NSString stringWithFormat:NSLocalizedString(@"“%@” could not be quit.", nil), process.name]];
        [failed setInformativeText:[NSString stringWithUTF8String:strerror(errno)]];
        [failed runModal];
    }
    [_sampler sample];
    [self refresh];
}

- (IBAction)showProcessInfo:(id)sender
{
    SMProcess *p = [self selectedProcess];

    if (p == nil) {
        NSBeep();
        return;
    }
    SMProcess *parent = [_sampler processWithPID:p.parentPID];
    NSDateFormatter *when = [[NSDateFormatter alloc] init];
    [when setDateStyle:NSDateFormatterMediumStyle];
    [when setTimeStyle:NSDateFormatterMediumStyle];
    NSString *info = [NSString stringWithFormat:NSLocalizedString(
        @"Process: %@ (%d)\nParent process: %@ (%d)\nUser: %@\nPath: %@\nStarted: %@\nCPU time: %.2f s\nMemory: %@\nThreads: %d\nData read: %@\nData written: %@", nil),
        p.name, p.pid, parent.name ?: @"—", p.parentPID, p.user, [p.path length] ? p.path : @"—",
        [when stringFromDate:p.startDate], p.cpuTime, bytes(p.memory), p.threads, bytes(p.bytesRead), bytes(p.bytesWritten)];

    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 440, 240)
        styleMask:NSTitledWindowMask | NSClosableWindowMask backing:NSBackingStoreBuffered defer:NO];
    [panel setTitle:p.name];
    [panel setReleasedWhenClosed:NO];
    NSTextField *text = [[NSTextField alloc] initWithFrame:NSInsetRect([[panel contentView] bounds], 16, 12)];
    [text setStringValue:info];
    [text setBezeled:NO];
    [text setDrawsBackground:NO];
    [text setEditable:NO];
    [text setSelectable:YES];
    [[panel contentView] addSubview:text];
    [panel center];
    [panel makeKeyAndOrderFront:nil];
    static NSMutableArray *panels;
    if (panels == nil)
        panels = [NSMutableArray array];
    [panels addObject:panel];
}

@end
