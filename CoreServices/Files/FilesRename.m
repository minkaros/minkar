/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Renaming an item in place (FilesRename.h).
 */

#import "FilesRename.h"

NSString *FilesEditableName(FilesItem *item)
{
    NSString *name = [item.URL lastPathComponent];
    if (item.isApplication && [[[name pathExtension] lowercaseString] isEqualToString:@"app"])
        return [name stringByDeletingPathExtension];
    return name;
}

NSString *FilesFileNameForEditedName(FilesItem *item, NSString *typed)
{
    if (item.isApplication && ![[[typed pathExtension] lowercaseString] isEqualToString:@"app"])
        return [typed stringByAppendingPathExtension:@"app"];
    return typed;
}

BOOL FilesCanRename(FilesItem *item)
{
    NSString *path = [[item.URL URLByStandardizingPath] path];
    NSString *home = [NSHomeDirectory() stringByStandardizingPath];
    NSString *parent = [path stringByDeletingLastPathComponent];

    if ([path isEqualToString:@"/"] || [path isEqualToString:home] || [parent isEqualToString:@"/Volumes"])
        return NO;
    /* The startup disk's own folders (Applications, Library, System,
       Users...). */
    if ([parent isEqualToString:@"/"])
        return NO;
    if ([parent isEqualToString:home]) {
        static NSSet *system;
        if (system == nil)
            system = [NSSet setWithArray:@[ @"Applications", @"Desktop", @"Documents", @"Downloads", @"Library",
                                            @"Movies", @"Music", @"Pictures", @"Public" ]];
        if ([system containsObject:[path lastPathComponent]])
            return NO;
    }
    /* A folder shown under another name (in the user's language). */
    if (item.isFolder && ![item.name isEqualToString:[path lastPathComponent]])
        return NO;
    return YES;
}

/* -- The field -- */

@interface FilesRenameEditor () <NSTextFieldDelegate>
@end

static FilesRenameEditor *current;

@implementation FilesRenameEditor {
    NSTextField *_field;
    NSView *_view;
    FilesItem *_item;
    NSRect _nameRect;
    BOOL _centred, _cancelled, _ended;
    FilesRenameMove _move;
    void (^_done)(NSString *, FilesRenameMove);
}

+ (BOOL)beginIn:(NSView *)view item:(FilesItem *)item nameRect:(NSRect)rect centred:(BOOL)centred
           text:(NSString *)text done:(void (^)(NSString *, FilesRenameMove))done
{
    if (current != nil || !FilesCanRename(item))
        return NO;
    FilesRenameEditor *editor = [[self alloc] init];
    editor->_view = view;
    editor->_item = item;
    editor->_nameRect = rect;
    editor->_centred = centred;
    editor->_done = [done copy];
    current = editor;
    [editor show:text ?: FilesEditableName(item)];
    return YES;
}

+ (BOOL)isEditingIn:(NSView *)view
{
    return current != nil && current->_view == view;
}

+ (void)endEditing
{
    [current finish];
}

- (void)show:(NSString *)text
{
    _field = [[NSTextField alloc] initWithFrame:_nameRect];
    [_field setFont:[NSFont systemFontOfSize:12]];
    [_field setAlignment:_centred ? NSCenterTextAlignment : NSLeftTextAlignment];
    [_field setBezeled:NO];
    [_field setBordered:YES];
    [_field setDrawsBackground:YES];
    [_field setBackgroundColor:[NSColor textBackgroundColor]];
    [_field setTextColor:[NSColor textColor]];
    [_field setStringValue:text];
    [_field setDelegate:self];
    [self fit];
    [_view addSubview:_field];
    [[_view window] makeFirstResponder:_field];
    /* The name without its extension selected (all of a folder's). */
    NSString *stem = [text stringByDeletingPathExtension];
    NSText *editor = [_field currentEditor];
    if (!_item.isFolder && !_item.isApplication && [stem length] > 0 && [stem length] < [text length])
        [editor setSelectedRange:NSMakeRange(0, [stem length])];
    else
        [editor setSelectedRange:NSMakeRange(0, [text length])];
}

/* The field as wide as its text (a little more), within reason: up to
   half again the name's room under an icon, the room there is in a list. */
- (void)fit
{
    NSDictionary *attributes = @{ NSFontAttributeName : [_field font] };
    CGFloat width = ceil([[_field stringValue] sizeWithAttributes:attributes].width) + 14;
    CGFloat most = _centred ? NSWidth(_nameRect) * 1.5 : NSWidth(_nameRect);
    width = MAX(MIN(width, most), 40);
    NSRect frame = _nameRect;
    frame.size.width = width;
    frame.size.height = MAX(NSHeight(_nameRect), 18);
    if (_centred)
        frame.origin.x = NSMidX(_nameRect) - width / 2;
    NSRect bounds = [_view bounds];
    frame.origin.x = MAX(NSMinX(bounds), MIN(NSMinX(frame), NSMaxX(bounds) - width));
    [_field setFrame:NSIntegralRect(frame)];
    [_view setNeedsDisplay:YES];
}

- (void)controlTextDidChange:(NSNotification *)note
{
    [self fit];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)selector
{
    /* Escape: cancel: in the key bindings (cancelOperation: on the
       reference). */
    if (selector == @selector(cancelOperation:) || selector == @selector(cancel:) || selector == @selector(complete:)) {
        _cancelled = YES;
        [self finish];
        return YES;
    }
    if (selector == @selector(insertTab:) || selector == @selector(insertBacktab:)) {
        _move = selector == @selector(insertTab:) ? FilesRenameMoveNext : FilesRenameMovePrevious;
        [self finish];
        return YES;
    }
    if (selector == @selector(insertNewline:) || selector == @selector(insertNewlineIgnoringFieldEditor:)) {
        [self finish];
        return YES;
    }
    return NO;
}

/* A click elsewhere (the field gives up the keyboard). */
- (void)controlTextDidEndEditing:(NSNotification *)note
{
    [self finish];
}

- (void)finish
{
    /* Kept alive to the end: current held the only reference. */
    __attribute__((objc_precise_lifetime)) FilesRenameEditor *keep = self;

    if (_ended)
        return;
    _ended = YES;
    NSString *typed = [_field stringValue];
    NSView *view = _view;
    BOOL key = [[view window] firstResponder] == [_field currentEditor] ||
               [[view window] firstResponder] == _field;
    current = nil;
    [_field setDelegate:nil];
    [_field removeFromSuperview];
    if (key)
        [[view window] makeFirstResponder:view];
    [view setNeedsDisplay:YES];
    NSString *name = nil;
    if (!_cancelled && [typed length] > 0 && ![typed isEqualToString:FilesEditableName(_item)])
        name = FilesFileNameForEditedName(_item, typed);
    _done(name, _cancelled ? FilesRenameMoveNone : _move);
}

@end

/* -- A click, then a pause -- */

void FilesScheduleRenameOnClick(NSView *view, SEL begin)
{
    FilesCancelRenameOnClick(view, begin);
    /* Longer than a double click's interval: a double click opens. */
    [view performSelector:begin withObject:nil afterDelay:MAX([NSEvent doubleClickInterval], 0.5) + 0.3];
}

void FilesCancelRenameOnClick(NSView *view, SEL begin)
{
    [NSObject cancelPreviousPerformRequestsWithTarget:view selector:begin object:nil];
}
