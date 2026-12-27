/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "DVWindowController.h"
#import "DVDocument.h"
#import <PDFKit/PDFKit.h>

static const CGFloat kSidebarWidth = 150, kFindBarHeight = 34, kThumbHeight = 120;

/* A page's thumbnail with its label below, the chosen one framed. */
@interface DVThumbCell : NSCell
@property (nonatomic, strong) NSImage *thumb;
@property (nonatomic, copy) NSString *label;
@end

@implementation DVThumbCell

- (id)copyWithZone:(NSZone *)zone
{
    DVThumbCell *copy = [super copyWithZone:zone];
    copy->_thumb = _thumb;
    copy->_label = [_label copy];
    return copy;
}

- (void)drawWithFrame:(NSRect)frame inView:(NSView *)view
{
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:11],
        NSForegroundColorAttributeName: [NSColor textColor] };
    NSSize labelSize = [_label sizeWithAttributes:attrs];
    NSSize t = [_thumb size];
    CGFloat room = NSHeight(frame) - labelSize.height - 12;
    CGFloat fit = t.height > 0 ? MIN((NSWidth(frame) - 20) / t.width, room / t.height) : 1;
    CGFloat scale = MIN(1, fit);
    NSRect image = NSMakeRect(NSMidX(frame) - t.width * scale / 2, NSMinY(frame) + 4, t.width * scale,
        t.height * scale);

    if (_thumb != nil) {
        [_thumb drawInRect:image fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1
            respectFlipped:YES hints:nil];
        [[NSColor colorWithCalibratedWhite:0.6 alpha:1] setStroke];
        NSFrameRectWithWidth(image, 1);
    }
    [_label drawAtPoint:NSMakePoint(NSMidX(frame) - labelSize.width / 2, NSMaxY(image) + 3) withAttributes:attrs];
}

@end

@interface DVWindowController () <NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate,
    NSSearchFieldDelegate>
@end

@implementation DVWindowController {
    PDFView *_pdfView;
    NSScrollView *_thumbScroll;
    NSTableView *_thumbs;
    NSView *_findBar;
    NSSearchField *_search;
    NSTextField *_findStatus;
    NSMutableDictionary<NSNumber *, NSImage *> *_thumbCache;
    BOOL _sidebarShown;
    BOOL _syncing;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 760, 640)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window])) {
        [window setMinSize:NSMakeSize(360, 260)];
        [window setDelegate:self];
        _thumbCache = [NSMutableDictionary new];
        _sidebarShown = YES;
        [self buildViews];
    }
    return self;
}

- (PDFDocument *)pdf
{
    return [(DVDocument *)[self document] pdf];
}

- (void)buildViews
{
    NSView *content = [[self window] contentView];
    NSRect b = [content bounds];

    _thumbs = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, kSidebarWidth, 100)];
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"page"];
    [col setWidth:kSidebarWidth - 4];
    [col setEditable:NO];
    [col setDataCell:[DVThumbCell new]];
    [_thumbs addTableColumn:col];
    [_thumbs setHeaderView:nil];
    [_thumbs setRowHeight:kThumbHeight + 22];
    [_thumbs setDataSource:self];
    [_thumbs setDelegate:self];
    _thumbScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, kSidebarWidth, NSHeight(b))];
    [_thumbScroll setHasVerticalScroller:YES];
    [_thumbScroll setDocumentView:_thumbs];
    [_thumbScroll setAutoresizingMask:NSViewHeightSizable];
    [content addSubview:_thumbScroll];

    _pdfView = [[PDFView alloc] initWithFrame:NSMakeRect(kSidebarWidth + 1, 0, NSWidth(b) - kSidebarWidth - 1, NSHeight(b))];
    [_pdfView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_pdfView setDisplayMode:kPDFDisplaySinglePageContinuous];
    [_pdfView setAutoScales:YES];
    [content addSubview:_pdfView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pageChanged:)
        name:PDFViewPageChangedNotification object:_pdfView];

    _findBar = [[NSView alloc] initWithFrame:NSMakeRect(0, NSHeight(b) - kFindBarHeight, NSWidth(b), kFindBarHeight)];
    [_findBar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    _search = [[NSSearchField alloc] initWithFrame:NSMakeRect(NSWidth(b) - 260, 6, 248, 22)];
    [_search setAutoresizingMask:NSViewMinXMargin];
    [_search setTarget:self];
    [_search setAction:@selector(findNext:)];
    /* Each search goes on to the next place: at Return, not as one types. */
    [_search setSendsWholeSearchString:YES];
    [_search setDelegate:self];
    [_findBar addSubview:_search];
    _findStatus = [[NSTextField alloc] initWithFrame:NSMakeRect(12, 9, NSWidth(b) - 290, 16)];
    [_findStatus setEditable:NO];
    [_findStatus setBordered:NO];
    [_findStatus setDrawsBackground:NO];
    [_findStatus setFont:[NSFont systemFontOfSize:11]];
    [_findStatus setAutoresizingMask:NSViewWidthSizable];
    [_findBar addSubview:_findStatus];
}

- (void)setDocument:(NSDocument *)document
{
    [super setDocument:document];
    if (document == nil)
        return;
    [_pdfView setDocument:[self pdf]];
    [_thumbs reloadData];
    [_thumbs selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    [[self window] center];
    [[self window] makeFirstResponder:_pdfView];
}

#pragma mark Layout

- (void)layoutPanes
{
    NSRect b = [[[self window] contentView] bounds];
    BOOL finding = [_findBar superview] != nil;
    CGFloat top = finding ? kFindBarHeight : 0;
    CGFloat left = _sidebarShown ? kSidebarWidth + 1 : 0;

    [_thumbScroll setHidden:!_sidebarShown];
    [_thumbScroll setFrame:NSMakeRect(0, 0, kSidebarWidth, NSHeight(b) - top)];
    [_pdfView setFrame:NSMakeRect(left, 0, NSWidth(b) - left, NSHeight(b) - top)];
    [_findBar setFrame:NSMakeRect(0, NSHeight(b) - kFindBarHeight, NSWidth(b), kFindBarHeight)];
}

- (void)toggleSidebar:(id)sender
{
    _sidebarShown = !_sidebarShown;
    [self layoutPanes];
}

#pragma mark Thumbnails

- (NSInteger)numberOfRowsInTableView:(NSTableView *)view
{
    return (NSInteger)[[self pdf] pageCount];
}

- (id)tableView:(NSTableView *)view objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    return nil;
}

/* Each row draws its page small, its label below. */
- (void)tableView:(NSTableView *)view willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    NSImage *thumb = _thumbCache[@(row)];
    PDFPage *page = [[self pdf] pageAtIndex:(NSUInteger)row];

    if (thumb == nil && page != nil) {
        thumb = [page thumbnailOfSize:NSMakeSize(kSidebarWidth - 30, kThumbHeight) forBox:kPDFDisplayBoxCropBox];
        if (thumb != nil)
            _thumbCache[@(row)] = thumb;
    }
    [(DVThumbCell *)cell setThumb:thumb];
    [(DVThumbCell *)cell setLabel:[page label] ?: [NSString stringWithFormat:@"%ld", (long)row + 1]];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note
{
    NSInteger row = [_thumbs selectedRow];

    if (_syncing || row < 0)
        return;
    PDFPage *page = [[self pdf] pageAtIndex:(NSUInteger)row];
    if (page != nil && page != [_pdfView currentPage])
        [_pdfView goToPage:page];
}

- (void)pageChanged:(NSNotification *)note
{
    NSUInteger index = [[self pdf] indexForPage:[_pdfView currentPage]];

    if (index == NSNotFound)
        return;
    _syncing = YES;
    [_thumbs selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
    [_thumbs scrollRowToVisible:(NSInteger)index];
    _syncing = NO;
}

#pragma mark Finding

- (void)showFindBar:(id)sender
{
    if ([_findBar superview] == nil)
        [[[self window] contentView] addSubview:_findBar];
    [self layoutPanes];
    [[self window] makeFirstResponder:_search];
}

- (void)hideFindBar
{
    [_findBar removeFromSuperview];
    [self layoutPanes];
    [[self window] makeFirstResponder:_pdfView];
}

- (void)find:(BOOL)backwards
{
    NSString *text = [_search stringValue];

    if ([text length] == 0)
        return;
    NSStringCompareOptions options = NSCaseInsensitiveSearch | (backwards ? NSBackwardsSearch : 0);
    PDFSelection *found = [[self pdf] findString:text fromSelection:[_pdfView currentSelection] withOptions:options];
    if (found == nil)  /* past the end: again from the start (or the end) */
        found = [[self pdf] findString:text fromSelection:nil withOptions:options];
    if (found == nil) {
        [_findStatus setStringValue:NSLocalizedString(@"Not found", nil)];
        NSBeep();
        return;
    }
    NSUInteger count = [[[self pdf] findString:text withOptions:NSCaseInsensitiveSearch] count];
    [_findStatus setStringValue:[NSString stringWithFormat:NSLocalizedString(@"%lu matches", nil),
        (unsigned long)count]];
    [_pdfView setCurrentSelection:found];
    [_pdfView goToSelection:found];
    /* The document takes the keyboard: Copy copies what was found and
     * Command-G finds the next. */
    [[self window] makeFirstResponder:_pdfView];
}

- (void)findNext:(id)sender
{
    if ([_findBar superview] == nil) {
        [self showFindBar:sender];
        return;
    }
    [self find:NO];
}

- (void)findPrevious:(id)sender
{
    [self find:YES];
}

/* Escape in the search field closes the bar. */
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)command
{
    if (command == @selector(cancelOperation:)) {
        [self hideFindBar];
        return YES;
    }
    return NO;
}

#pragma mark Zoom, modes and pages

- (void)actualSize:(id)sender
{
    [_pdfView setAutoScales:NO];
    [_pdfView setScaleFactor:1];
}

- (void)zoomToFit:(id)sender
{
    [_pdfView setAutoScales:YES];
}

- (void)zoomIn:(id)sender
{
    [_pdfView zoomIn:sender];
}

- (void)zoomOut:(id)sender
{
    [_pdfView zoomOut:sender];
}

- (void)chooseDisplayMode:(id)sender
{
    [_pdfView setDisplayMode:(PDFDisplayMode)[sender tag]];
}

- (void)previousPage:(id)sender
{
    [_pdfView goToPreviousPage:sender];
}

- (void)nextPage:(id)sender
{
    [_pdfView goToNextPage:sender];
}

- (void)firstPage:(id)sender
{
    [_pdfView goToFirstPage:sender];
}

- (void)lastPage:(id)sender
{
    [_pdfView goToLastPage:sender];
}

- (void)goToPageNumber:(id)sender
{
    NSAlert *alert = [NSAlert new];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 80, 22)];

    [alert setMessageText:NSLocalizedString(@"Go to Page", nil)];
    [alert setInformativeText:[NSString stringWithFormat:NSLocalizedString(@"A page from 1 to %lu:", nil),
        (unsigned long)[[self pdf] pageCount]]];
    [alert setAccessoryView:field];
    [alert addButtonWithTitle:NSLocalizedString(@"OK", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];
    if ([alert runModal] != NSAlertFirstButtonReturn)
        return;
    NSInteger n = [field integerValue];
    if (n >= 1 && n <= (NSInteger)[[self pdf] pageCount])
        [_pdfView goToPage:[[self pdf] pageAtIndex:(NSUInteger)n - 1]];
    else
        NSBeep();
}

#pragma mark Export and print

- (void)exportAsPDF:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];

    [panel setAllowedFileTypes:@[ @"pdf" ]];
    [panel setNameFieldStringValue:[[[self document] fileURL] lastPathComponent] ?: @"Document.pdf"];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    if (![[self pdf] writeToURL:[panel URL]])
        [self presentError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError
            userInfo:@{ NSLocalizedDescriptionKey: NSLocalizedString(@"The document could not be exported.", nil) }]];
}

- (void)printDocument:(id)sender
{
    [_pdfView print:sender];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    SEL a = [item action];

    if (a == @selector(previousPage:) || a == @selector(firstPage:))
        return [_pdfView canGoToPreviousPage];
    if (a == @selector(nextPage:) || a == @selector(lastPage:))
        return [_pdfView canGoToNextPage];
    if (a == @selector(chooseDisplayMode:))
        [item setState:[item tag] == [_pdfView displayMode] ? NSOnState : NSOffState];
    if (a == @selector(toggleSidebar:))
        [item setTitle:_sidebarShown ? NSLocalizedString(@"Hide Sidebar", nil) : NSLocalizedString(@"Show Sidebar", nil)];
    if (a == @selector(findPrevious:))
        return [[_search stringValue] length] > 0;
    return YES;
}

@end
