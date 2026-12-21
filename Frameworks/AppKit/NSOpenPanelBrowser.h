/* Copyright (c) 2026 The Minkar contributors
   SPDX-License-Identifier: BSD-2-Clause

   Private to AppKit: the open panel's browser. */

#import <Foundation/Foundation.h>
#import <AppKit/NSOpenPanel.h>
#import <AppKit/NSSavePanel.h>

@class NSView, NSResponder, NSButton, NSColor;

/* What the browser asks of the panel (the open panel's, or the save
   panel's when it is expanded). */
@interface NSSavePanel (NSOpenPanelBrowser)
-(BOOL)_canChoosePath:(NSString *)path folder:(BOOL)folder;
-(BOOL)_isFolderToBrowse:(NSString *)path;
-(void)_selectionChanged;
-(void)_activateEntry:(NSDictionary *)entry;
-(void)_open:(id)sender;
-(void)_cancelOpen:(id)sender;
@end

/* The open panel's window contents: a 39-point bar with no window buttons
 * (back and forward, the view's menu, the grouping's menu, the folder and
 * a search field), a sidebar of the usual folders and the volumes, the
 * folder's items as icons, a list or columns (grouped or not), and Cancel
 * and Open. Entries are dictionaries: name, path, folder (one to go into),
 * enabled (one that can be chosen, or gone into). */
@interface NSOpenPanelBrowser : NSObject
-(instancetype)initWithPanel:(NSSavePanel *)panel;
-(NSView *)contentViewWithMessage:(NSString *)message prompt:(NSString *)prompt multiple:(BOOL)multiple;
/* The same, for the save panel: its fields (header) above the bar, a
   button at the bar's end (barButton), one at the bottom's left
   (leftButton) and the app's accessory view above the bottom. */
-(NSView *)contentViewWithHeader:(NSView *)header barButton:(NSButton *)barButton leftButton:(NSButton *)leftButton
   accessory:(NSView *)accessory message:(NSString *)message prompt:(NSString *)prompt multiple:(BOOL)multiple;
/* Shows a folder (added to the history unless it is the one shown). */
-(BOOL)goToFolder:(NSString *)folder;
-(NSString *)folder;
-(NSArray *)selectedEntries;
-(NSResponder *)firstResponder;
-(void)setOpenEnabled:(BOOL)enabled;
@end

/* The panels' surface: the title bar's grey. */
NSColor *_NSOpenPanelBarColor(void);

