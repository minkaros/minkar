/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The app's menus, as the reference's Calculator's: File with the paper
 * tape's Save, Page Setup and Print; View with the three modes; Window
 * with Show Paper Tape. Its one window, shown again from the Dock.
 */

#import "CLAppDelegate.h"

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

@implementation CLAppDelegate

- (void)buildMenus
{
    NSUInteger cmd = NSCommandKeyMask, opt = NSCommandKeyMask | NSAlternateKeyMask;
    NSUInteger shift = NSCommandKeyMask | NSShiftKeyMask;
    NSString *name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Calculator";
    NSMenu *main = [[NSMenu alloc] initWithTitle:@"Main"];
    CLTapeController *tape = self.tapeController;
    CLWindowController *calculator = self.windowController;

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
    item(file, NSLocalizedString(@"Close", nil), @selector(performClose:), @"w", cmd);
    [item(file, NSLocalizedString(@"Save Tape As…", nil), @selector(saveTapeAs:), @"s", shift) setTarget:tape];
    [file addItem:[NSMenuItem separatorItem]];
    item(file, NSLocalizedString(@"Page Setup…", nil), @selector(runPageLayout:), @"p", shift);
    [item(file, NSLocalizedString(@"Print Tape…", nil), @selector(printTape:), @"p", cmd) setTarget:tape];

    NSMenu *edit = submenu(main, NSLocalizedString(@"Edit", nil));
    item(edit, NSLocalizedString(@"Copy", nil), @selector(copy:), @"c", cmd);
    item(edit, NSLocalizedString(@"Paste", nil), @selector(paste:), @"v", cmd);
    item(edit, NSLocalizedString(@"Select All", nil), @selector(selectAll:), @"a", cmd);

    NSMenu *view = submenu(main, NSLocalizedString(@"View", nil));
    NSArray *modes = @[ NSLocalizedString(@"Basic", nil), NSLocalizedString(@"Scientific", nil),
        NSLocalizedString(@"Programmer", nil) ];
    for (NSInteger i = 0; i < 3; i++) {
        NSMenuItem *mode = item(view, modes[i], @selector(chooseMode:), [NSString stringWithFormat:@"%ld", (long)i + 1], cmd);
        [mode setTag:i];
        [mode setTarget:calculator];
    }
    [view addItem:[NSMenuItem separatorItem]];
    [item(view, NSLocalizedString(@"Show Thousands Separators", nil), @selector(toggleThousandsSeparators:), nil, 0)
        setTarget:calculator];

    NSMenu *window = submenu(main, NSLocalizedString(@"Window", nil));
    item(window, NSLocalizedString(@"Minimize", nil), @selector(performMiniaturize:), @"m", cmd);
    item(window, NSLocalizedString(@"Zoom", nil), @selector(performZoom:), nil, 0);
    [window addItem:[NSMenuItem separatorItem]];
    [item(window, NSLocalizedString(@"Show Paper Tape", nil), @selector(toggleTape:), @"t", cmd) setTarget:tape];
    [window addItem:[NSMenuItem separatorItem]];
    item(window, NSLocalizedString(@"Bring All to Front", nil), @selector(arrangeInFront:), nil, 0);
    [NSApp setWindowsMenu:window];

    NSMenu *help = submenu(main, NSLocalizedString(@"Help", nil));
    item(help, [NSString stringWithFormat:NSLocalizedString(@"%@ Help", nil), name], @selector(showHelp:), @"?", cmd);

    [NSApp setMainMenu:main];
}

- (void)applicationWillFinishLaunching:(NSNotification *)note
{
    _windowController = [CLWindowController new];
    _tapeController = [CLTapeController new];
    [_windowController setTape:_tapeController];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(calculatorWindowWillClose:)
        name:NSWindowWillCloseNotification object:[_windowController window]];
    [self buildMenus];
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    [self showMainWindow:nil];
    [self.tapeController placeBeside:[self.windowController window]];
    [self.tapeController showWindowIfVisibleBefore];
    [[self.windowController window] makeKeyAndOrderFront:nil];
}

- (void)showMainWindow:(id)sender
{
    [[self.windowController window] makeKeyAndOrderFront:nil];
}

/* As the reference's: closing the calculator's window quits it, the
 * paper tape open or not. */
- (void)calculatorWindowWillClose:(NSNotification *)note
{
    [NSApp performSelector:@selector(terminate:) withObject:nil afterDelay:0];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible
{
    if (!visible)
        [self showMainWindow:nil];
    return visible;
}

@end
