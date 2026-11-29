/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Renaming an item in place, as the reference's file manager does, in
 * every view that shows items (icons, list, columns, the Desktop): a
 * field over the item's name, the name without its extension selected;
 * Return or Enter takes it, Escape gives up, a click elsewhere takes it;
 * Tab takes it and goes on to the next item's name, Shift-Tab to the one
 * before. A name refused (taken, reserved, not usable) is edited again.
 */

#import <Cocoa/Cocoa.h>
#import "FilesItem.h"

NS_ASSUME_NONNULL_BEGIN

/* The name as it is edited: the file's name, an app's without ".app"
   (the reference hides it); and the file's name for what was typed. */
NSString *FilesEditableName(FilesItem *item);
NSString *FilesFileNameForEditedName(FilesItem *item, NSString *typed);

/* Items that keep their names: the system's folders, the home folder and
   those in it the system made (Desktop, Documents...), volumes, the
   startup disk. */
BOOL FilesCanRename(FilesItem *item);

/* How editing ended: a move to the next or previous item (Tab,
   Shift-Tab), or none. */
typedef NS_ENUM(NSInteger, FilesRenameMove) {
    FilesRenameMovePrevious = -1,
    FilesRenameMoveNone = 0,
    FilesRenameMoveNext = 1,
};

@interface FilesRenameEditor : NSObject
/* Begins editing item's name in view; rect is where the name is drawn
   (the view's coordinates), the field fitted to the text, centred under
   an icon or from the left in a list. text: what the field starts with
   (the name typed before, when it was refused), or nil for the name.
   done: the name typed (as a file name), or nil when given up. */
+ (BOOL)beginIn:(NSView *)view item:(FilesItem *)item nameRect:(NSRect)rect centred:(BOOL)centred
           text:(nullable NSString *)text
           done:(void (^)(NSString *_Nullable fileName, FilesRenameMove move))done;
+ (BOOL)isEditingIn:(NSView *)view;
/* Takes what is typed (another click, the view going away). */
+ (void)endEditing;
@end

/* A click on a selected item's name, then a pause, edits it (as on the
   reference): scheduled here, given up when anything else happens first. */
void FilesScheduleRenameOnClick(NSView *view, SEL begin);
void FilesCancelRenameOnClick(NSView *view, SEL begin);

NS_ASSUME_NONNULL_END
