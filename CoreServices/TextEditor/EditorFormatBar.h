/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/* The bar under the title bar's tabs. */
static const CGFloat EditorFormatBarHeight = 36;
/* Its colour, the tab shown's too. */
NSColor *EditorFormatBarColor(void);

/* A 36-point bar under the title bar, with the text's formatting in it: paragraph
 * styles, bold, italic, underline and strikethrough, the text's colour
 * and its highlight, the font's family, typeface and size, the alignment,
 * lists and line spacing. Its controls are 23 points high, from its
 * left edge; those that do not fit the window's width are hidden.
 * Plain text has no formatting: the controls are dimmed. */
@interface EditorFormatBar : NSView
@property (nonatomic, weak, nullable) NSTextView *textView;
@property (nonatomic) BOOL formattingEnabled;
/* The controls show what the selection (or the typing) has. */
- (void)updateFromSelection;
/* Return in a list's item: the next item, or the list's end after an
 * empty one. NO when the paragraph is not a list's. */
- (BOOL)insertNewlineInList;
@end

NS_ASSUME_NONNULL_END
