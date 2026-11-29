/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The bar, at the bottom of the screen in the middle: close; the whole
 * screen, a window, a region; Options (where it goes, a timer); Capture.
 * Return captures, Escape closes it. The place is the screencapture
 * domain's "location" (or the clipboard, its "target"), the one
 * Shift-Command-3 and 4 use, as on the reference. After a capture it
 * quits.
 */

#import "SSAppDelegate.h"
#include <unistd.h>

static NSString *const SSDomain = @"com.apple.screencapture";
static NSString *const SSModeKey = @"SSMode";
static NSString *const SSTimerKey = @"SSTimer";

enum { SSScreen = 0, SSWindow, SSRegion };

/* The bar takes the keyboard (Return, Escape) though it has no title. */
@interface SSBar : NSPanel
@end

@implementation SSBar
- (BOOL)canBecomeKeyWindow
{
    return YES;
}

- (void)cancelOperation:(id)sender
{
    [NSApp terminate:nil];
}

- (void)keyDown:(NSEvent *)event
{
    if ([[event charactersIgnoringModifiers] isEqualToString:@"\e"])
        [NSApp terminate:nil];
    else
        [super keyDown:event];
}
@end

@implementation SSAppDelegate {
    SSBar *_bar;
    NSSegmentedControl *_modes;
    NSPopUpButton *_options;
    NSString *_location;    /* a folder, or nil for the clipboard */
    int _timer;
}

static id domainValue(NSString *key)
{
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)SSDomain));
}

static void setDomainValue(NSString *key, id value)
{
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
        (__bridge CFStringRef)SSDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)SSDomain);
}

- (NSString *)desktop
{
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Desktop"];
}

- (NSString *)documents
{
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
}

- (void)readSettings
{
    NSString *target = domainValue(@"target");
    NSString *location = [domainValue(@"location") stringByExpandingTildeInPath];

    if ([target isEqual:@"clipboard"])
        _location = nil;
    else if ([location isEqual:[self documents]])
        _location = [self documents];
    else
        _location = [self desktop];
    _timer = (int)[[NSUserDefaults standardUserDefaults] integerForKey:SSTimerKey];
}

- (void)applicationWillFinishLaunching:(NSNotification *)note
{
    NSMenu *main = [[NSMenu alloc] initWithTitle:@"Main"];
    NSMenuItem *holder = [main addItemWithTitle:@"Screenshot" action:NULL keyEquivalent:@""];
    NSMenu *app = [[NSMenu alloc] initWithTitle:@"Screenshot"];
    NSString *name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Screenshot";

    [app addItemWithTitle:[NSString stringWithFormat:NSLocalizedString(@"Quit %@", nil), name]
        action:@selector(terminate:) keyEquivalent:@"q"];
    [holder setSubmenu:app];
    [NSApp setMainMenu:main];
    [self readSettings];
}

- (NSButton *)button:(NSString *)title action:(SEL)action frame:(NSRect)frame
{
    NSButton *b = [[NSButton alloc] initWithFrame:frame];

    [b setTitle:title];
    [b setBezelStyle:NSRoundedBezelStyle];
    [b setTarget:self];
    [b setAction:action];
    return b;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    CGFloat width = 640, height = 52;
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    NSRect frame = NSMakeRect(NSMidX(screen) - width / 2, NSMinY(screen) + 24, width, height);

    _bar = [[SSBar alloc] initWithContentRect:frame styleMask:NSBorderlessWindowMask | NSNonactivatingPanelMask
        backing:NSBackingStoreBuffered defer:NO];
    [_bar setLevel:NSStatusWindowLevel];
    [_bar setBackgroundColor:[NSColor windowBackgroundColor]];
    [_bar setHasShadow:YES];
    [_bar setReleasedWhenClosed:NO];
    NSView *content = [_bar contentView];

    NSButton *close = [self button:@"✕" action:@selector(terminate:) frame:NSMakeRect(10, 12, 32, 28)];
    [close setTarget:NSApp];
    [content addSubview:close];

    _modes = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(52, 13, 330, 26)];
    [_modes setSegmentCount:3];
    NSArray *titles = @[ NSLocalizedString(@"Entire Screen", nil), NSLocalizedString(@"Window", nil),
        NSLocalizedString(@"Selected Portion", nil) ];
    for (NSInteger i = 0; i < 3; i++) {
        [_modes setLabel:titles[i] forSegment:i];
        [_modes setWidth:108 forSegment:i];
    }
    [_modes setSelectedSegment:[[NSUserDefaults standardUserDefaults] integerForKey:SSModeKey] % 3];
    [_modes setTarget:self];
    [_modes setAction:@selector(chooseMode:)];
    [content addSubview:_modes];

    _options = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(394, 13, 120, 26) pullsDown:YES];
    [self buildOptions];
    [content addSubview:_options];

    NSButton *capture = [self button:NSLocalizedString(@"Capture", nil) action:@selector(capture:)
                               frame:NSMakeRect(526, 12, 100, 28)];
    [capture setKeyEquivalent:@"\r"];
    [content addSubview:capture];
    /* Escape closes it, through the close button's key, as Return
     * reaches Capture's (the bar is a panel with no first responder). */
    [close setKeyEquivalent:@"\e"];

    [NSApp activateIgnoringOtherApps:YES];
    [_bar makeKeyAndOrderFront:nil];
}

/* Options: Save to (Desktop, Documents, Clipboard) and Timer (None, 5
 * Seconds, 10 Seconds), the chosen ones checked. */
- (void)buildOptions
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    NSArray *places = @[ @[ NSLocalizedString(@"Desktop", nil), [self desktop] ],
        @[ NSLocalizedString(@"Documents", nil), [self documents] ], @[ NSLocalizedString(@"Clipboard", nil), @"" ] ];

    [menu addItemWithTitle:NSLocalizedString(@"Options", nil) action:NULL keyEquivalent:@""];
    [[menu addItemWithTitle:NSLocalizedString(@"Save to", nil) action:NULL keyEquivalent:@""] setEnabled:NO];
    for (NSArray *place in places) {
        NSMenuItem *i = [menu addItemWithTitle:place[0] action:@selector(choosePlace:) keyEquivalent:@""];
        [i setTarget:self];
        [i setRepresentedObject:place[1]];
        BOOL chosen = [place[1] length] ? [_location isEqual:place[1]] : _location == nil;
        [i setState:chosen ? NSOnState : NSOffState];
    }
    [menu addItem:[NSMenuItem separatorItem]];
    [[menu addItemWithTitle:NSLocalizedString(@"Timer", nil) action:NULL keyEquivalent:@""] setEnabled:NO];
    NSArray *timers = @[ @[ NSLocalizedString(@"None", nil), @0 ], @[ NSLocalizedString(@"5 Seconds", nil), @5 ],
        @[ NSLocalizedString(@"10 Seconds", nil), @10 ] ];
    for (NSArray *t in timers) {
        NSMenuItem *i = [menu addItemWithTitle:t[0] action:@selector(chooseTimer:) keyEquivalent:@""];
        [i setTarget:self];
        [i setTag:[t[1] integerValue]];
        [i setState:_timer == [t[1] intValue] ? NSOnState : NSOffState];
    }
    [_options setMenu:menu];
}

- (void)chooseMode:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setInteger:[_modes selectedSegment] forKey:SSModeKey];
}

- (void)choosePlace:(NSMenuItem *)item
{
    NSString *path = [item representedObject];

    if ([path length] == 0) {
        _location = nil;
        setDomainValue(@"target", @"clipboard");
    } else {
        _location = path;
        setDomainValue(@"target", @"file");
        setDomainValue(@"location", path);
    }
    [self buildOptions];
}

- (void)chooseTimer:(NSMenuItem *)item
{
    _timer = (int)[item tag];
    [[NSUserDefaults standardUserDefaults] setInteger:_timer forKey:SSTimerKey];
    [self buildOptions];
}

/* "Screenshot 2026-11-29 at 19.38.12.png", as Shift-Command-3 names it. */
- (NSString *)fileName
{
    NSDateFormatter *day = [NSDateFormatter new], *time = [NSDateFormatter new];
    NSDate *now = [NSDate date];

    [day setDateFormat:@"yyyy-MM-dd"];
    [time setDateFormat:@"HH.mm.ss"];
    return [[NSString stringWithFormat:NSLocalizedString(@"Screenshot %@ at %@", nil), [day stringFromDate:now],
        [time stringFromDate:now]] stringByAppendingPathExtension:@"png"];
}

- (void)capture:(id)sender
{
    NSMutableArray *args = [NSMutableArray arrayWithObject:@"-x"];
    NSInteger mode = [_modes selectedSegment];

    if (mode == SSWindow)
        [args addObject:@"-w"];
    else if (mode == SSRegion)
        [args addObject:@"-s"];
    if (_timer > 0)
        [args addObjectsFromArray:@[ @"-T", [NSString stringWithFormat:@"%d", _timer] ]];
    if (_location == nil)
        [args addObject:@"-c"];
    else
        [args addObject:[_location stringByAppendingPathComponent:[self fileName]]];
    /* The bar is not in the picture. */
    [_bar orderOut:nil];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    NSTask *task = [NSTask new];
    [task setLaunchPath:@"/usr/sbin/screencapture"];
    [task setArguments:args];
    @try {
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *e) {
        NSBeep();
    }
    [NSApp terminate:nil];
}

@end
