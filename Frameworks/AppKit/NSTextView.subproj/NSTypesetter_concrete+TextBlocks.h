// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/* The typesetter's part in text blocks and tables
   (NSTypesetterTextBlocks.m). Private to AppKit. */

#import "NSTypesetter_concrete.h"

@interface NSTypesetter_concrete (NSTextBlocks)
/* A new layout: no block open. */
- (void)_beginTextBlocks;
/* At the start of a paragraph: closes the blocks the paragraph is not in
   and opens those it is in, moving the next line to where they start. */
- (void)_layOutTextBlocksAtGlyphIndex:(NSUInteger)glyphIndex;
/* The end of the text: closes every block open, the next line below them. */
- (void)_endTextBlocks;
/* The container's line fragment rect for the proposed rect, inside the
   content of the innermost block open. */
- (NSRect)_lineFragmentRectForProposedRect:(NSRect)proposedRect remainingRect:(NSRectPointer)remainingRect;
@end
