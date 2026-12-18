/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSCandidateListTouchBarItem, after AppKit's documentation of the class:
 * a Touch Bar item that shows text candidates. Minkar shows no Touch Bar:
 * the item keeps what it is given and is never shown.
 */

#import <AppKit/NSTouchBar.h>
#import <Foundation/NSRange.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>

@class NSAttributedString, NSView, NSCandidateListTouchBarItem;
@protocol NSTextInputClient;

NS_ASSUME_NONNULL_BEGIN

@protocol NSCandidateListTouchBarItemDelegate <NSObject>
@optional
- (void)candidateListTouchBarItem:(NSCandidateListTouchBarItem *)anItem beginSelectingCandidateAtIndex:(NSInteger)index;
- (void)candidateListTouchBarItem:(NSCandidateListTouchBarItem *)anItem changeSelectionFromCandidateAtIndex:(NSInteger)previousIndex toIndex:(NSInteger)index;
- (void)candidateListTouchBarItem:(NSCandidateListTouchBarItem *)anItem endSelectingCandidateAtIndex:(NSInteger)index;
- (void)candidateListTouchBarItem:(NSCandidateListTouchBarItem *)anItem changedCandidateListVisibility:(BOOL)isVisible;
@end

@interface NSCandidateListTouchBarItem<CandidateType> : NSTouchBarItem {
    NSView *_client;
    id _delegate;
    BOOL _collapsed;
    BOOL _allowsCollapsing;
    BOOL _allowsTextInputContextCandidates;
    id _attributedStringForCandidate;
    NSArray *_candidates;
    NSString *_itemCustomizationLabel;
}

@property (assign, nullable) NSView *client;
@property (assign, nullable) id<NSCandidateListTouchBarItemDelegate> delegate;
@property (getter=isCollapsed) BOOL collapsed;
@property BOOL allowsCollapsing;
@property (readonly, getter=isCandidateListVisible) BOOL candidateListVisible;
@property BOOL allowsTextInputContextCandidates;
@property (copy, nullable) NSAttributedString *(^attributedStringForCandidate)(CandidateType candidate, NSInteger index);
@property (readonly, copy) NSArray<CandidateType> *candidates;
@property (readwrite, copy, null_resettable) NSString *customizationLabel;

- (void)updateWithInsertionPointVisibility:(BOOL)isVisible;
- (void)setCandidates:(NSArray<CandidateType> *)candidates forSelectedRange:(NSRange)selectedRange inString:(nullable NSString *)originalString;

@end

NS_ASSUME_NONNULL_END
