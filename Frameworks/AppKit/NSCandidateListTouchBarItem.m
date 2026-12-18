/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSCandidateListTouchBarItem: it keeps its candidates and settings;
 * Minkar shows no Touch Bar, so the list is never visible.
 */

#import <AppKit/NSCandidateListTouchBarItem.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>

@implementation NSCandidateListTouchBarItem

-(instancetype)initWithIdentifier:(NSTouchBarItemIdentifier)identifier {
   if((self=[super initWithIdentifier:identifier])==nil)
    return nil;
   _allowsCollapsing=YES;
   _allowsTextInputContextCandidates=YES;
   _candidates=[[NSArray alloc] init];
   return self;
}

-(void)dealloc {
   [_attributedStringForCandidate release];
   [_candidates release];
   [_itemCustomizationLabel release];
   [super dealloc];
}

-(NSView *)client {
   return _client;
}

-(void)setClient:(NSView *)client {
   _client=client;
}

-(id<NSCandidateListTouchBarItemDelegate>)delegate {
   return _delegate;
}

-(void)setDelegate:(id<NSCandidateListTouchBarItemDelegate>)delegate {
   _delegate=delegate;
}

-(BOOL)isCollapsed {
   return _collapsed;
}

-(void)setCollapsed:(BOOL)collapsed {
   _collapsed=collapsed;
}

-(BOOL)allowsCollapsing {
   return _allowsCollapsing;
}

-(void)setAllowsCollapsing:(BOOL)allows {
   _allowsCollapsing=allows;
}

-(BOOL)isCandidateListVisible {
   return NO;
}

-(BOOL)allowsTextInputContextCandidates {
   return _allowsTextInputContextCandidates;
}

-(void)setAllowsTextInputContextCandidates:(BOOL)allows {
   _allowsTextInputContextCandidates=allows;
}

-(NSAttributedString *(^)(id,NSInteger))attributedStringForCandidate {
   return _attributedStringForCandidate;
}

-(void)setAttributedStringForCandidate:(NSAttributedString *(^)(id,NSInteger))block {
   id copy=[block copy];

   [_attributedStringForCandidate release];
   _attributedStringForCandidate=copy;
}

-(NSArray *)candidates {
   return [[_candidates copy] autorelease];
}

-(void)setCandidates:(NSArray *)candidates forSelectedRange:(NSRange)selectedRange inString:(NSString *)originalString {
   candidates=(candidates!=nil)?[candidates copy]:[[NSArray alloc] init];
   [_candidates release];
   _candidates=candidates;
}

-(void)updateWithInsertionPointVisibility:(BOOL)isVisible {
}

-(NSString *)customizationLabel {
   return (_itemCustomizationLabel!=nil)?_itemCustomizationLabel:@"";
}

-(void)setCustomizationLabel:(NSString *)label {
   label=[label copy];
   [_itemCustomizationLabel release];
   _itemCustomizationLabel=label;
}

@end
