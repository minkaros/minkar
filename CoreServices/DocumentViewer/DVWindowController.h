/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A PDF's window: the pages' thumbnails in a sidebar, the document in a
 * PDFView; a find bar; zoom, the display modes, the pages one by one;
 * copy, export as PDF and print.
 */

#import <Cocoa/Cocoa.h>

@interface DVWindowController : NSWindowController

- (void)toggleSidebar:(id)sender;
- (void)showFindBar:(id)sender;
- (void)findNext:(id)sender;
- (void)findPrevious:(id)sender;
- (void)actualSize:(id)sender;
- (void)zoomToFit:(id)sender;
- (void)zoomIn:(id)sender;
- (void)zoomOut:(id)sender;
- (void)chooseDisplayMode:(id)sender;   /* the tag: a PDFDisplayMode */
- (void)previousPage:(id)sender;
- (void)nextPage:(id)sender;
- (void)firstPage:(id)sender;
- (void)lastPage:(id)sender;
- (void)goToPageNumber:(id)sender;
- (void)exportAsPDF:(id)sender;
- (void)printDocument:(id)sender;

@end
