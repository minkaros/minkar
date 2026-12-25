/* SPDX-License-Identifier: BSD-2-Clause
   Copyright (c) 2026 The Minkar contributors
   Part of Minkar. */

#import "NSSubstitutionsPanelController.h"
#import <AppKit/NSApplication.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSPanel.h>
#import <AppKit/NSSpellChecker.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSViewController.h>
#import <Foundation/Foundation.h>
#include <objc/message.h>
#include <objc/runtime.h>

@class NSSpellEngine;

extern void _NSPanelSetAccessoryView(NSWindow *panel, NSView *view);

@interface NSSpellChecker (NSSubstitutionsPanelEngine)
+(NSSpellEngine *)_currentSpellEngine;
@end

/* Each box: its text (the Spelling table), the text view's getter and
   setter, and whether it needs a spell engine (Minkar has none yet). The
   choices are the text view's substitution settings (NSTextView's
   documentation); the order and texts are Minkar's own. */
static const struct {
    NSString *title;
    const char *getter;
    const char *setter;
    BOOL needsEngine;
} boxes[] = {
    { @"Copy/Paste", "smartInsertDeleteEnabled", "setSmartInsertDeleteEnabled:", NO },
    { @"Smart Quotes", "isAutomaticQuoteSubstitutionEnabled", "setAutomaticQuoteSubstitutionEnabled:", NO },
    { @"Smart Dashes", "isAutomaticDashSubstitutionEnabled", "setAutomaticDashSubstitutionEnabled:", NO },
    { @"Smart Links", "isAutomaticLinkDetectionEnabled", "setAutomaticLinkDetectionEnabled:", NO },
    { @"Data Detectors", "isAutomaticDataDetectionEnabled", "setAutomaticDataDetectionEnabled:", NO },
    { @"Text Replacement", "isAutomaticTextReplacementEnabled", "setAutomaticTextReplacementEnabled:", NO },
    { @"Correct Spelling Automatically", "isAutomaticSpellingCorrectionEnabled", "setAutomaticSpellingCorrectionEnabled:", YES },
};
#define BOX_COUNT (sizeof(boxes) / sizeof(boxes[0]))

static NSString *panelText(NSString *key) {
    return NSLocalizedStringFromTableInBundle(key, @"Spelling", [NSBundle bundleForClass:[_NSSubstitutionsPanelController class]], @"The substitutions panel");
}

@implementation _NSSubstitutionsPanelController {
    NSPanel *_panel;
    NSButton *_boxes[BOX_COUNT];
    NSTextField *_info;
    NSViewController *_accessoryViewController;
}

+(_NSSubstitutionsPanelController *)sharedController {
    static _NSSubstitutionsPanelController *shared = nil;

    if (shared == nil)
        shared = [[_NSSubstitutionsPanelController alloc] init];
    return shared;
}

-(NSPanel *)panel {
    if (_panel != nil)
        return _panel;

    CGFloat height = 40 + 24 * BOX_COUNT;
    _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 300, height)
        styleMask:NSUtilityWindowMask | NSClosableWindowMask | NSTitledWindowMask backing:NSBackingStoreBuffered defer:YES];
    [_panel setTitle:panelText(@"Substitutions")];
    [_panel setHidesOnDeactivate:YES];
    [_panel setBecomesKeyOnlyIfNeeded:YES];

    NSView *content = [_panel contentView];
    for (NSUInteger i = 0; i < BOX_COUNT; i++) {
        NSButton *box = [[[NSButton alloc] initWithFrame:NSMakeRect(20, height - 34 - 24 * i, 260, 20)] autorelease];

        [box setButtonType:NSSwitchButton];
        [box setTitle:panelText(boxes[i].title)];
        [box setTag:(NSInteger)i];
        [box setTarget:self];
        [box setAction:@selector(changeSubstitution:)];
        [content addSubview:box];
        _boxes[i] = box;
    }
    _info = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 8, 260, 17)] autorelease];
    [_info setEditable:NO];
    [_info setSelectable:NO];
    [_info setBordered:NO];
    [_info setDrawsBackground:NO];
    [_info setFont:[NSFont systemFontOfSize:10]];
    [content addSubview:_info];
    [_panel center];

    if (_accessoryViewController != nil)
        _NSPanelSetAccessoryView(_panel, [_accessoryViewController view]);

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(somethingChanged:) name:NSWindowDidBecomeMainNotification object:nil];
    [center addObserver:self selector:@selector(somethingChanged:) name:NSWindowDidBecomeKeyNotification object:_panel];
    [self update];
    return _panel;
}

/* The text view the panel acts on: the main window's first responder,
   when it has the settings. */
-(id)target {
    id responder = [[NSApp mainWindow] firstResponder];

    return [responder respondsToSelector:sel_registerName(boxes[0].setter)] ? responder : nil;
}

-(void)update {
    id target = [self target];
    BOOL engine = ([NSSpellChecker _currentSpellEngine] != nil);
    BOOL disabledForEngine = NO;

    for (NSUInteger i = 0; i < BOX_COUNT; i++) {
        SEL getter = sel_registerName(boxes[i].getter), setter = sel_registerName(boxes[i].setter);
        BOOL usable = (target != nil && [target respondsToSelector:getter] && [target respondsToSelector:setter]);

        if (usable && boxes[i].needsEngine && !engine) {
            usable = NO;
            disabledForEngine = YES;
        }
        [_boxes[i] setEnabled:usable];
        [_boxes[i] setState:(target != nil && [target respondsToSelector:getter] &&
                             ((BOOL (*)(id, SEL))objc_msgSend)(target, getter)) ? NSOnState : NSOffState];
    }
    if (target == nil)
        [_info setStringValue:panelText(@"No text is selected.")];
    else
        [_info setStringValue:disabledForEngine ? panelText(@"No spelling dictionary is installed.") : @""];
}

-(void)somethingChanged:(NSNotification *)note {
    [self update];
}

-(void)changeSubstitution:(id)sender {
    NSInteger i = [sender tag];
    id target = [self target];

    if (i < 0 || (NSUInteger)i >= BOX_COUNT || target == nil)
        return;
    SEL setter = sel_registerName(boxes[i].setter);
    if ([target respondsToSelector:setter])
        ((void (*)(id, SEL, BOOL))objc_msgSend)(target, setter, [sender state] == NSOnState);
    [self update];
}

-(NSViewController *)accessoryViewController {
    return _accessoryViewController;
}

-(void)setAccessoryViewController:(NSViewController *)controller {
    controller = [controller retain];
    [_accessoryViewController release];
    _accessoryViewController = controller;
    if (_panel != nil)
        _NSPanelSetAccessoryView(_panel, [controller view]);
}

@end
