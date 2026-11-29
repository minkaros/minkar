/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A PDF document read through PDFKit; never written over (Export as PDF
 * writes a copy).
 */

#import <Cocoa/Cocoa.h>
#import <PDFKit/PDFKit.h>

@interface DVDocument : NSDocument
@property (nonatomic, readonly) PDFDocument *pdf;
@end
