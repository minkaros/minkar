/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The archives opened (from Files, or File > Expand Archive) are expanded
 * one after another off the main thread; a small window shows which one
 * when it takes more than a moment, and says so when one cannot be. Opened
 * only to expand them, it quits when they are done, as the reference's.
 */

#import "AMAppDelegate.h"
#import "AMExpander.h"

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

@implementation AMAppDelegate {
    NSMutableArray<NSURL *> *_queue;
    BOOL _working;
    BOOL _openedForFiles;
    BOOL _launched;
    NSPanel *_progress;
    NSTextField *_progressText;
    NSProgressIndicator *_spinner;
}

- (instancetype)init
{
    if ((self = [super init]))
        _queue = [NSMutableArray new];
    return self;
}

- (void)buildMenus
{
    NSUInteger cmd = NSCommandKeyMask, opt = NSCommandKeyMask | NSAlternateKeyMask;
    NSUInteger shift = NSCommandKeyMask | NSShiftKeyMask;
    NSString *name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Archive Manager";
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
    [item(file, NSLocalizedString(@"Expand Archive…", nil), @selector(expandArchive:), @"o", cmd) setTarget:self];
    [item(file, NSLocalizedString(@"Create Archive…", nil), @selector(createArchive:), @"c", shift) setTarget:self];
    [file addItem:[NSMenuItem separatorItem]];
    item(file, NSLocalizedString(@"Close", nil), @selector(performClose:), @"w", cmd);

    NSMenu *window = submenu(main, NSLocalizedString(@"Window", nil));
    item(window, NSLocalizedString(@"Minimize", nil), @selector(performMiniaturize:), @"m", cmd);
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
    _launched = YES;
    /* Opened by itself (not with archives): it asks for one. */
    if (!_openedForFiles)
        [self performSelector:@selector(askIfIdle) withObject:nil afterDelay:0.5];
}

- (void)askIfIdle
{
    if (!_openedForFiles && !_working && [_queue count] == 0)
        [self expandArchive:nil];
}

- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)paths
{
    if (!_launched)
        _openedForFiles = YES;
    for (NSString *path in paths)
        [_queue addObject:[NSURL fileURLWithPath:path]];
    [app replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
    [self next];
}

- (BOOL)application:(NSApplication *)app openFile:(NSString *)path
{
    [self application:app openFiles:@[ path ]];
    return YES;
}

#pragma mark Expanding

- (void)next
{
    if (_working)
        return;
    if ([_queue count] == 0) {
        [_progress orderOut:nil];
        if (_openedForFiles)
            [NSApp terminate:nil];
        return;
    }
    NSURL *archive = _queue[0];
    [_queue removeObjectAtIndex:0];
    _working = YES;
    [self performSelector:@selector(showProgressFor:) withObject:archive afterDelay:0.7];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *error = nil;
        NSURL *made = [AMExpander expand:archive error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(showProgressFor:) object:archive];
            self->_working = NO;
            if (made == nil) {
                NSAlert *alert = [NSAlert new];
                [alert setMessageText:[error localizedDescription] ?: NSLocalizedString(@"Unable to expand the archive.", nil)];
                [alert addButtonWithTitle:NSLocalizedString(@"OK", nil)];
                [NSApp activateIgnoringOtherApps:YES];
                [alert runModal];
            }
            [self next];
        });
    });
}

- (void)showProgressFor:(NSURL *)archive
{
    if (_progress == nil) {
        _progress = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 380, 72)
            styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
        [_progress setTitle:NSLocalizedString(@"Archive Manager", nil)];
        [_progress setReleasedWhenClosed:NO];
        _spinner = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(20, 18, 340, 14)];
        [_spinner setIndeterminate:YES];
        [_spinner setStyle:NSProgressIndicatorBarStyle];
        [[_progress contentView] addSubview:_spinner];
        _progressText = [[NSTextField alloc] initWithFrame:NSMakeRect(18, 40, 344, 18)];
        [_progressText setEditable:NO];
        [_progressText setBordered:NO];
        [_progressText setDrawsBackground:NO];
        [[_progress contentView] addSubview:_progressText];
        [_progress center];
    }
    [_progressText setStringValue:[NSString stringWithFormat:NSLocalizedString(@"Expanding “%@”…", nil),
        [archive lastPathComponent]]];
    [_spinner startAnimation:nil];
    [_progress orderFront:nil];
}

- (void)expandArchive:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];

    [panel setAllowsMultipleSelection:YES];
    [panel setCanChooseDirectories:NO];
    [panel setAllowedFileTypes:@[ @"zip", @"tar", @"gz", @"tgz", @"bz2", @"tbz", @"tbz2", @"xz", @"txz" ]];
    [panel setTitle:NSLocalizedString(@"Expand Archive", nil)];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    [_queue addObjectsFromArray:[panel URLs]];
    [self next];
}

- (void)createArchive:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];

    [panel setAllowsMultipleSelection:YES];
    [panel setCanChooseDirectories:YES];
    [panel setTitle:NSLocalizedString(@"Create Archive", nil)];
    [panel setPrompt:NSLocalizedString(@"Archive", nil)];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    NSError *error = nil;
    if ([AMExpander compress:[panel URLs] error:&error] == nil)
        [NSApp presentError:error];
}

@end
