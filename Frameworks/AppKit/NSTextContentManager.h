/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSTextContentManager and NSTextContentStorage (TextKit 2), after
 * AppKit's documentation of the classes: the text content of the text
 * layout managers attached to it. NSTextContentStorage keeps its text in
 * an NSTextStorage. Minkar lays text out with TextKit 1 (NSLayoutManager):
 * TextKit 2's elements and ranges are not here.
 */

#import <Foundation/NSObject.h>
#import <AppKit/AppKitExport.h>

#import <Foundation/NSArray.h>

@class NSAttributedString, NSTextStorage, NSTextLayoutManager;

NS_ASSUME_NONNULL_BEGIN

@interface NSTextContentManager : NSObject {
    NSMutableArray *_textLayoutManagers;
    NSTextLayoutManager *_primaryTextLayoutManager;
    id _delegate;
    BOOL _automaticallySynchronizesTextLayoutManagers;
    BOOL _automaticallySynchronizesToBackingStore;
    NSInteger _editingTransactions;
}

@property (readonly, copy) NSArray<NSTextLayoutManager *> *textLayoutManagers;
@property (assign, nullable) NSTextLayoutManager *primaryTextLayoutManager;
@property (assign, nullable) id delegate;
@property BOOL automaticallySynchronizesTextLayoutManagers;
@property BOOL automaticallySynchronizesToBackingStore;
@property (readonly) BOOL hasEditingTransaction;

- (void)addTextLayoutManager:(NSTextLayoutManager *)textLayoutManager;
- (void)removeTextLayoutManager:(NSTextLayoutManager *)textLayoutManager;
- (void)performEditingTransactionUsingBlock:(void (NS_NOESCAPE ^)(void))transaction;

@end

@interface NSTextContentStorage : NSTextContentManager {
    NSTextStorage *_textStorage;
    BOOL _includesTextListMarkers;
}

@property (copy, nullable) NSAttributedString *attributedString;
@property (retain, nullable) NSTextStorage *textStorage;
@property BOOL includesTextListMarkers;

@end

NS_ASSUME_NONNULL_END
