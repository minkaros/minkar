/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The app's menus: File (New Blank Image, Open Disk Image, Mount or
 * Unmount, Eject, Close), Edit (First Aid, Erase, Refresh), Window and
 * Help. Its one window; closing it quits the app, as the reference's.
 */

#import "DKAppDelegate.h"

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

@implementation DKAppDelegate

- (void)buildMenus
{
    NSUInteger cmd = NSCommandKeyMask, shift = NSCommandKeyMask | NSShiftKeyMask;
    NSUInteger opt = NSCommandKeyMask | NSAlternateKeyMask;
    NSString *name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Disks";
    NSMenu *main = [[NSMenu alloc] initWithTitle:@"Main"];
    DKWindowController *wc = self.windowController;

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
    [item(file, NSLocalizedString(@"New Blank Image…", nil), @selector(newBlankImage:), @"n", cmd) setTarget:wc];
    [item(file, NSLocalizedString(@"Open Disk Image…", nil), @selector(openDiskImage:), @"o", opt) setTarget:wc];
    [file addItem:[NSMenuItem separatorItem]];
    [item(file, NSLocalizedString(@"Unmount", nil), @selector(mountOrUnmount:), @"u", shift) setTarget:wc];
    [item(file, NSLocalizedString(@"Eject", nil), @selector(eject:), @"e", cmd) setTarget:wc];
    [file addItem:[NSMenuItem separatorItem]];
    item(file, NSLocalizedString(@"Close", nil), @selector(performClose:), @"w", cmd);

    NSMenu *edit = submenu(main, NSLocalizedString(@"Edit", nil));
    item(edit, NSLocalizedString(@"Copy", nil), @selector(copy:), @"c", cmd);
    [edit addItem:[NSMenuItem separatorItem]];
    [item(edit, NSLocalizedString(@"First Aid…", nil), @selector(firstAid:), @"f", opt) setTarget:wc];
    [item(edit, NSLocalizedString(@"Erase…", nil), @selector(erase:), @"e", shift) setTarget:wc];
    [edit addItem:[NSMenuItem separatorItem]];
    [item(edit, NSLocalizedString(@"Refresh", nil), @selector(refresh:), @"r", cmd) setTarget:wc];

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
    _windowController = [DKWindowController new];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(windowWillClose:)
        name:NSWindowWillCloseNotification object:[_windowController window]];
    [self buildMenus];
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    [self.windowController showWindow:nil];
}

/* Its window closed, it quits (the save and open panels' closing is
 * not it). */
- (void)windowWillClose:(NSNotification *)note
{
    [NSApp performSelector:@selector(terminate:) withObject:nil afterDelay:0];
}

@end
