/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The app's menus: File (Open, Open Recent, Close, Export as PDF, Print),
 * Edit (Copy, Select All, Find), View (the sidebar, the display modes,
 * zoom), Go (the pages), Window and Help. Opened with no document, it
 * asks for one.
 */

#import "DVAppDelegate.h"
#import <PDFKit/PDFKit.h>

static NSMenuItem *item(NSMenu *menu, NSString *title, SEL action, NSString *key, NSUInteger modifiers)
{
    NSMenuItem *i = [menu addItemWithTitle:title action:action keyEquivalent:key ?: @""];

    if (key != nil)
        [i setKeyEquivalentModifierMask:modifiers];
    return i;
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
    NSMenuItem *holder = [parent addItemWithTitle:title action:NULL keyEquivalent:@""];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:title];

    [holder setSubmenu:menu];
    return menu;
}

static NSString *key(unichar c)
{
    return [NSString stringWithCharacters:&c length:1];
}

@implementation DVAppDelegate

- (void)buildMenus
{
    NSUInteger cmd = NSCommandKeyMask, shift = NSCommandKeyMask | NSShiftKeyMask;
    NSUInteger opt = NSCommandKeyMask | NSAlternateKeyMask;
    NSString *name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Document Viewer";
    NSMenu *main = [[NSMenu alloc] initWithTitle:@"Main"];

    NSMenu *app = submenu(main, name);
    item(app, [NSString stringWithFormat:NSLocalizedString(@"About %@", nil), name],
        @selector(orderFrontStandardAboutPanel:), nil, 0);
    [app addItem:[NSMenuItem separatorItem]];
    [NSApp setServicesMenu:submenu(app, NSLocalizedString(@"Services", nil))];
    [app addItem:[NSMenuItem separatorItem]];
    item(app, [NSString stringWithFormat:NSLocalizedString(@"Hide %@", nil), name], @selector(hide:), @"h", cmd);
    item(app, NSLocalizedString(@"Hide Others", nil), @selector(hideOtherApplications:), @"h", opt);
    item(app, NSLocalizedString(@"Show All", nil), @selector(unhideAllApplications:), nil, 0);
    [app addItem:[NSMenuItem separatorItem]];
    item(app, [NSString stringWithFormat:NSLocalizedString(@"Quit %@", nil), name], @selector(terminate:), @"q", cmd);

    NSMenu *file = submenu(main, NSLocalizedString(@"File", nil));
    item(file, NSLocalizedString(@"Open…", nil), @selector(openDocument:), @"o", cmd);
    NSMenu *recent = submenu(file, NSLocalizedString(@"Open Recent", nil));
    item(recent, NSLocalizedString(@"Clear Menu", nil), @selector(clearRecentDocuments:), nil, 0);
    [file addItem:[NSMenuItem separatorItem]];
    item(file, NSLocalizedString(@"Close", nil), @selector(performClose:), @"w", cmd);
    item(file, NSLocalizedString(@"Export as PDF…", nil), @selector(exportAsPDF:), @"e", shift);
    [file addItem:[NSMenuItem separatorItem]];
    item(file, NSLocalizedString(@"Print…", nil), @selector(printDocument:), @"p", cmd);

    NSMenu *edit = submenu(main, NSLocalizedString(@"Edit", nil));
    item(edit, NSLocalizedString(@"Copy", nil), @selector(copy:), @"c", cmd);
    item(edit, NSLocalizedString(@"Select All", nil), @selector(selectAll:), @"a", cmd);
    [edit addItem:[NSMenuItem separatorItem]];
    NSMenu *find = submenu(edit, NSLocalizedString(@"Find", nil));
    item(find, NSLocalizedString(@"Find…", nil), @selector(showFindBar:), @"f", cmd);
    item(find, NSLocalizedString(@"Find Next", nil), @selector(findNext:), @"g", cmd);
    item(find, NSLocalizedString(@"Find Previous", nil), @selector(findPrevious:), @"g", shift);

    NSMenu *view = submenu(main, NSLocalizedString(@"View", nil));
    item(view, NSLocalizedString(@"Hide Sidebar", nil), @selector(toggleSidebar:), @"s", opt);
    [view addItem:[NSMenuItem separatorItem]];
    NSArray *modes = @[ @[ NSLocalizedString(@"Single Page", nil), @(kPDFDisplaySinglePage) ],
        @[ NSLocalizedString(@"Continuous Scroll", nil), @(kPDFDisplaySinglePageContinuous) ],
        @[ NSLocalizedString(@"Two Pages", nil), @(kPDFDisplayTwoUp) ] ];
    for (NSArray *m in modes)
        [item(view, m[0], @selector(chooseDisplayMode:), nil, 0) setTag:[m[1] integerValue]];
    [view addItem:[NSMenuItem separatorItem]];
    item(view, NSLocalizedString(@"Actual Size", nil), @selector(actualSize:), @"0", cmd);
    item(view, NSLocalizedString(@"Zoom to Fit", nil), @selector(zoomToFit:), @"9", cmd);
    item(view, NSLocalizedString(@"Zoom In", nil), @selector(zoomIn:), @"+", cmd);
    item(view, NSLocalizedString(@"Zoom Out", nil), @selector(zoomOut:), @"-", cmd);

    NSMenu *go = submenu(main, NSLocalizedString(@"Go", nil));
    item(go, NSLocalizedString(@"Previous Page", nil), @selector(previousPage:), key(NSUpArrowFunctionKey), opt);
    item(go, NSLocalizedString(@"Next Page", nil), @selector(nextPage:), key(NSDownArrowFunctionKey), opt);
    item(go, NSLocalizedString(@"First Page", nil), @selector(firstPage:), key(NSHomeFunctionKey), 0);
    item(go, NSLocalizedString(@"Last Page", nil), @selector(lastPage:), key(NSEndFunctionKey), 0);
    [go addItem:[NSMenuItem separatorItem]];
    item(go, NSLocalizedString(@"Go to Page…", nil), @selector(goToPageNumber:), @"g", opt);

    NSMenu *window = submenu(main, NSLocalizedString(@"Window", nil));
    item(window, NSLocalizedString(@"Minimize", nil), @selector(performMiniaturize:), @"m", cmd);
    item(window, NSLocalizedString(@"Zoom", nil), @selector(performZoom:), nil, 0);
    [window addItem:[NSMenuItem separatorItem]];
    item(window, NSLocalizedString(@"Bring All to Front", nil), @selector(arrangeInFront:), nil, 0);
    [NSApp setWindowsMenu:window];

    NSMenu *help = submenu(main, NSLocalizedString(@"Help", nil));
    item(help, [NSString stringWithFormat:NSLocalizedString(@"%@ Help", nil), name], @selector(showHelp:), @"?", cmd);

    [NSApp setMainMenu:main];
}

- (void)applicationWillFinishLaunching:(NSNotification *)note
{
    [self buildMenus];
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    [self performSelector:@selector(askIfEmpty) withObject:nil afterDelay:1.0];
}

- (void)askIfEmpty
{
    if ([[[NSDocumentController sharedDocumentController] documents] count] == 0)
        [[NSDocumentController sharedDocumentController] openDocument:nil];
}

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)app
{
    return NO;
}

@end
