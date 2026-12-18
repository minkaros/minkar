/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSTextLayoutManager (NSTextLayoutManager.h): what it is given is kept;
 * laying out is a noisy stub that makes no fragments.
 */

#import <AppKit/NSTextLayoutManager.h>
#import <AppKit/NSTextContentManager.h>
#import <AppKit/NSTextContainer.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>

@implementation NSTextLayoutManager

-(instancetype)init {
   if((self=[super init])==nil)
    return nil;
   _usesFontLeading=YES;
   _textSelections=[[NSArray alloc] init];
   return self;
}

-(void)dealloc {
   [_textContainer release];
   [_textSelections release];
   [super dealloc];
}

-(NSTextContentManager *)textContentManager {
   return _textContentManager;
}

-(void)_setTextContentManager:(NSTextContentManager *)manager {
   _textContentManager=manager;
}

-(NSTextContainer *)textContainer {
   return _textContainer;
}

-(void)setTextContainer:(NSTextContainer *)container {
   [container retain];
   [_textContainer release];
   _textContainer=container;
}

-(id)delegate {
   return _delegate;
}

-(void)setDelegate:(id)delegate {
   _delegate=delegate;
}

-(BOOL)usesFontLeading {
   return _usesFontLeading;
}

-(void)setUsesFontLeading:(BOOL)value {
   _usesFontLeading=value;
}

-(BOOL)usesHyphenation {
   return _usesHyphenation;
}

-(void)setUsesHyphenation:(BOOL)value {
   _usesHyphenation=value;
}

-(BOOL)limitsLayoutForSuspiciousContents {
   return _limitsLayoutForSuspiciousContents;
}

-(void)setLimitsLayoutForSuspiciousContents:(BOOL)value {
   _limitsLayoutForSuspiciousContents=value;
}

-(NSArray *)textSelections {
   return [[_textSelections copy] autorelease];
}

-(void)setTextSelections:(NSArray *)selections {
   selections=(selections!=nil)?[selections copy]:[[NSArray alloc] init];
   [_textSelections release];
   _textSelections=selections;
}

-(CGRect)usageBoundsForTextContainer {
   NSUnimplementedMethod();
   return CGRectZero;
}

-(void)ensureLayoutForRange:(id)range {
   NSUnimplementedMethod();
}

-(void)ensureLayoutForBounds:(CGRect)bounds {
   NSUnimplementedMethod();
}

-(void)invalidateLayoutForRange:(id)range {
   NSUnimplementedMethod();
}

-(id)enumerateTextLayoutFragmentsFromLocation:(id)location options:(NSUInteger)options usingBlock:(BOOL (^)(id))block {
   NSUnimplementedMethod();
   return nil;
}

-(id)textLayoutFragmentForPosition:(CGPoint)position {
   NSUnimplementedMethod();
   return nil;
}

-(id)textLayoutFragmentForLocation:(id)location {
   NSUnimplementedMethod();
   return nil;
}

@end
