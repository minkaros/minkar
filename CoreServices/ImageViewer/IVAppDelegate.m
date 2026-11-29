/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The app's menus: File (Open, Open Recent, Close, Export, Print), Edit
 * (Copy), View (the sizes, the slideshow), Tools (the inspector, the turns
 * and flips), Go (the folder's images), Window and Help. Opened with no
 * image, it asks for one.
 */

#import "IVAppDelegate.h"
#import "IVInspector.h"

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

@implementation IVAppDelegate

- (void)buildMenus
{
    NSUInteger cmd = NSCommandKeyMask, shift = NSCommandKeyMask | NSShiftKeyMask;
    NSUInteger opt = NSCommandKeyMask | NSAlternateKeyMask;
    NSString *name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Image Viewer";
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
    item(file, NSLocalizedString(@"Export…", nil), @selector(exportImage:), @"e", shift);
    [file addItem:[NSMenuItem separatorItem]];
    item(file, NSLocalizedString(@"Print…", nil), @selector(printDocument:), @"p", cmd);

    NSMenu *edit = submenu(main, NSLocalizedString(@"Edit", nil));
    item(edit, NSLocalizedString(@"Copy", nil), @selector(copy:), @"c", cmd);

    NSMenu *view = submenu(main, NSLocalizedString(@"View", nil));
    item(view, NSLocalizedString(@"Actual Size", nil), @selector(actualSize:), @"0", cmd);
    item(view, NSLocalizedString(@"Zoom to Fit", nil), @selector(zoomToFit:), @"9", cmd);
    item(view, NSLocalizedString(@"Zoom In", nil), @selector(zoomIn:), @"+", cmd);
    item(view, NSLocalizedString(@"Zoom Out", nil), @selector(zoomOut:), @"-", cmd);
    [view addItem:[NSMenuItem separatorItem]];
    item(view, NSLocalizedString(@"Slideshow", nil), @selector(startSlideshow:), @"f", shift);

    NSMenu *tools = submenu(main, NSLocalizedString(@"Tools", nil));
    [item(tools, NSLocalizedString(@"Show Inspector", nil), @selector(toggleInspector:), @"i", cmd)
        setTarget:[IVInspector sharedInspector]];
    [tools addItem:[NSMenuItem separatorItem]];
    item(tools, NSLocalizedString(@"Rotate Left", nil), @selector(rotateLeft:), @"l", cmd);
    item(tools, NSLocalizedString(@"Rotate Right", nil), @selector(rotateRight:), @"r", cmd);
    item(tools, NSLocalizedString(@"Flip Horizontal", nil), @selector(flipHorizontal:), nil, 0);
    item(tools, NSLocalizedString(@"Flip Vertical", nil), @selector(flipVertical:), nil, 0);

    NSMenu *go = submenu(main, NSLocalizedString(@"Go", nil));
    item(go, NSLocalizedString(@"Previous Image", nil), @selector(previousImage:), @"[", cmd);
    item(go, NSLocalizedString(@"Next Image", nil), @selector(nextImage:), @"]", cmd);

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

/* Opened with no image: it asks for one, once its files (if any) have come. */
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
