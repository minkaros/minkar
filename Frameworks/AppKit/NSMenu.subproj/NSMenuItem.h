/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSObject.h>
#import <AppKit/NSUserInterfaceValidation.h>
#import <AppKit/NSCell.h>

@class NSMenu, NSImage, NSAttributedString;

NS_SWIFT_UI_ACTOR
@interface NSMenuItem : NSObject <NSCopying, NSCoding, NSValidatedUserInterfaceItem, NSUserInterfaceItemIdentification> {
    NSMenu *_menu;
    NSString *_title;
    NSAttributedString *_atitle;
    id _target;
    SEL _action;
    NSString *_keyEquivalent;
    unsigned _keyEquivalentModifierMask;
    NSString *_mnemonic;
    unsigned _mnemonicLocation;
    NSMenu *_submenu;
    NSInteger _tag;
    NSInteger _indentationLevel;
    BOOL _enabled;
    BOOL _hidden;
    NSInteger _state;
    id _representedObject;
    NSImage *_image;
    NSImage *_onStateImage;
    NSImage *_offStateImage;
    NSImage *_mixedStateImage;
    int _DBusItemID;
}

+ (NSMenuItem *)separatorItem;
/* API 14.0: an item that heads a section of the menu: its title only,
   drawn small and bold, never chosen. */
+ (NSMenuItem *)sectionHeaderWithTitle:(NSString *)title API_AVAILABLE(macos(14.0));

- initWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)keyEquivalent;

@property (readonly, strong) NSMenu *menu;
@property (copy) NSString *title;
@property (strong) NSAttributedString *attributedTitle;
@property (readonly, strong) NSString *mnemonic;
@property NSUInteger mnemonicLocation;
@property (assign) id target;
@property SEL action;
@property NSInteger indentationLevel;
@property NSInteger tag;
@property NSControlStateValue state;
@property (copy) NSString *keyEquivalent;
@property NSEventModifierFlags keyEquivalentModifierMask;
@property (strong) NSImage *image;
@property (strong) NSImage *onStateImage;
@property (strong) NSImage *offStateImage;
@property (strong) NSImage *mixedStateImage;
@property int DBusItemID;

- representedObject;

@property (readonly) BOOL hasSubmenu;
@property (strong) NSMenu *submenu;

@property (readonly, getter=isSeparatorItem) BOOL separatorItem;
@property (readonly) BOOL isSectionHeader API_AVAILABLE(macos(14.0));
- (BOOL)isEnabled;
- (BOOL)isHidden;

- (void)setTitle:(NSString *)title;
- (void)setAttributedTitle:(NSAttributedString *)title;
- (void)setTitleWithMnemonic:(NSString *)mnemonic;
- (void)setMnemonicLocation:(NSUInteger)location;
- (void)setTarget:target;
- (void)setAction:(SEL)action;
- (void)setIndentationLevel:(NSInteger)indentationLevel;
- (void)setTag:(NSInteger)tag;
/* NSUserInterfaceItemIdentification. */
@property (copy) NSString *identifier;
@property (copy) NSString *userInterfaceItemIdentifier;
- (void)setState:(NSControlStateValue)state;
- (void)setKeyEquivalent:(NSString *)keyEquivalent;
- (void)setKeyEquivalentModifierMask:(NSEventModifierFlags)mask;
- (void)setImage:(NSImage *)image;
- (void)setOnStateImage:(NSImage *)image;
- (void)setOffStateImage:(NSImage *)image;
- (void)setMixedStateImage:(NSImage *)image;
- (void)setRepresentedObject:object;
- (void)setSubmenu:(NSMenu *)submenu;
- (void)setEnabled:(BOOL)flag;
- (void)setHidden:(BOOL)flag;
- (void)setDBusItemID:(int)tag;

- (NSString *)_keyEquivalentDescription;


@property (getter=isAlternate) BOOL alternate;
@property BOOL allowsKeyEquivalentWhenHidden;
@property (readonly, copy) NSString *userKeyEquivalent;
/* Minkar: as properties too, for dot syntax on id. */
@property (strong) id representedObject;
/* A tool tip, a view drawn in place of the title, and the item whose
   submenu holds this one (API 10.5). */
@property (copy) NSString *toolTip;
@property (strong) NSView *view;
@property (readonly, assign) NSMenuItem *parentItem;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isEnabled) BOOL enabled;
@property (getter=isHidden) BOOL hidden;
@end
