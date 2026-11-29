/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "CLTapeController.h"

static NSString *const CLTapeVisibleKey = @"PaperTapeVisible";

@implementation CLTapeController {
    NSTextView *_textView;
    BOOL _placed;
}

- (instancetype)init
{
    NSRect contentRect = NSMakeRect(0, 0, 227, 326);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:contentRect
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window])) {
        NSView *content = [window contentView];

        [window setTitle:NSLocalizedString(@"Paper Tape", nil)];
        [window setReleasedWhenClosed:NO];
        [window setMinSize:NSMakeSize(180, 160)];

        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 36, 227, 290)];
        [scroll setHasVerticalScroller:YES];
        [scroll setBorderType:NSNoBorder];
        [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        _textView = [[NSTextView alloc] initWithFrame:[[scroll contentView] bounds]];
        [_textView setEditable:NO];
        [_textView setSelectable:YES];
        [_textView setFont:[NSFont systemFontOfSize:13]];
        [_textView setTextContainerInset:NSMakeSize(16, 12)];
        [_textView setAutoresizingMask:NSViewWidthSizable];
        [scroll setDocumentView:_textView];
        [content addSubview:scroll];

        NSButton *clear = [[NSButton alloc] initWithFrame:NSMakeRect(227 - 12 - 70, 8, 70, 22)];
        [clear setTitle:NSLocalizedString(@"Clear", nil)];
        [clear setBezelStyle:NSRoundedBezelStyle];
        [[clear cell] setControlSize:NSSmallControlSize];
        [clear setFont:[NSFont systemFontOfSize:11]];
        [clear setTarget:self];
        [clear setAction:@selector(clearTape:)];
        [clear setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
        [content addSubview:clear];
        /* Placed already when a frame was saved (before the autosave
         * name, which saves the frame at once). */
        _placed = [window setFrameUsingName:@"PaperTape"];
        [window setFrameAutosaveName:@"PaperTape"];
    }
    return self;
}

/* The first time, beside the calculator's window, their tops level. */
- (void)placeBeside:(NSWindow *)calculator
{
    if (_placed)
        return;
    NSRect c = [calculator frame], t = [[self window] frame];
    [[self window] setFrameOrigin:NSMakePoint(NSMaxX(c) + 8, NSMaxY(c) - NSHeight(t))];
    _placed = YES;
}

- (NSString *)text
{
    return [[_textView textStorage] string] ?: @"";
}

- (void)appendExpression:(NSString *)expression result:(NSString *)result
{
    NSString *line = [NSString stringWithFormat:@"%@%@\n= %@\n", [[self text] length] ? @"\n" : @"", expression, result];
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:13],
        NSForegroundColorAttributeName: [NSColor textColor] };

    [[_textView textStorage] appendAttributedString:[[NSAttributedString alloc] initWithString:line attributes:attrs]];
    [_textView scrollRangeToVisible:NSMakeRange([[self text] length], 0)];
}

- (void)showWindowIfVisibleBefore
{
    if ([[NSUserDefaults standardUserDefaults] boolForKey:CLTapeVisibleKey])
        [self showWindow:nil];
}

- (void)toggleTape:(id)sender
{
    BOOL visible = [[self window] isVisible];

    if (visible)
        [[self window] orderOut:nil];
    else
        [self showWindow:nil];
    [[NSUserDefaults standardUserDefaults] setBool:!visible forKey:CLTapeVisibleKey];
}

- (void)clearTape:(id)sender
{
    [[_textView textStorage] setAttributedString:[[NSAttributedString alloc] initWithString:@""]];
}

- (void)saveTapeAs:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];

    [panel setAllowedFileTypes:@[ @"txt" ]];
    [panel setNameFieldStringValue:NSLocalizedString(@"Paper Tape.txt", nil)];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    NSError *error = nil;
    if (![[self text] writeToURL:[panel URL] atomically:YES encoding:NSUTF8StringEncoding error:&error])
        [NSApp presentError:error];
}

- (void)printTape:(id)sender
{
    [_textView print:sender];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    if ([item action] == @selector(toggleTape:))
        [item setTitle:[[self window] isVisible] ? NSLocalizedString(@"Hide Paper Tape", nil)
                                                 : NSLocalizedString(@"Show Paper Tape", nil)];
    return YES;
}

@end
