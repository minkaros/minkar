/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSTextLayoutManager (TextKit 2), after AppKit's documentation of the
 * class: it lays out the text of its content manager in its text
 * container. Minkar lays text out with TextKit 1 (NSLayoutManager): the
 * manager keeps its container and settings, and its layout methods are
 * noisy stubs that lay nothing out.
 */

#import <Foundation/NSObject.h>
#import <Foundation/NSGeometry.h>
#import <AppKit/AppKitExport.h>

#import <Foundation/NSArray.h>

@class NSTextContainer, NSTextContentManager;

NS_ASSUME_NONNULL_BEGIN

@interface NSTextLayoutManager : NSObject {
    NSTextContentManager *_textContentManager;
    NSTextContainer *_textContainer;
    id _delegate;
    BOOL _usesFontLeading;
    BOOL _usesHyphenation;
    BOOL _limitsLayoutForSuspiciousContents;
    NSArray *_textSelections;
}

@property (readonly, assign, nullable) NSTextContentManager *textContentManager;
@property (retain, nullable) NSTextContainer *textContainer;
@property (assign, nullable) id delegate;
@property BOOL usesFontLeading;
@property BOOL usesHyphenation;
@property BOOL limitsLayoutForSuspiciousContents;
@property (copy) NSArray *textSelections;
@property (readonly) CGRect usageBoundsForTextContainer;

- (void)ensureLayoutForRange:(id)range;
- (void)ensureLayoutForBounds:(CGRect)bounds;
- (void)invalidateLayoutForRange:(id)range;
- (nullable id)enumerateTextLayoutFragmentsFromLocation:(nullable id)location options:(NSUInteger)options usingBlock:(BOOL (NS_NOESCAPE ^)(id layoutFragment))block;
- (nullable id)textLayoutFragmentForPosition:(CGPoint)position;
- (nullable id)textLayoutFragmentForLocation:(id)location;

@end

NS_ASSUME_NONNULL_END
