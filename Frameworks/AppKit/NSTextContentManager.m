/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSTextContentManager and NSTextContentStorage (NSTextContentManager.h).
 */

#import <AppKit/NSTextContentManager.h>
#import <AppKit/NSTextLayoutManager.h>
#import <AppKit/NSTextStorage.h>
#import <Foundation/NSArray.h>

@interface NSTextLayoutManager(NSTextContentManager)
-(void)_setTextContentManager:(NSTextContentManager *)manager;
@end

@implementation NSTextContentManager

-(instancetype)init {
   if((self=[super init])==nil)
    return nil;
   _textLayoutManagers=[[NSMutableArray alloc] init];
   _automaticallySynchronizesTextLayoutManagers=YES;
   _automaticallySynchronizesToBackingStore=YES;
   return self;
}

-(void)dealloc {
   for(NSTextLayoutManager *manager in _textLayoutManagers)
    [manager _setTextContentManager:nil];
   [_textLayoutManagers release];
   [super dealloc];
}

-(NSArray *)textLayoutManagers {
   return [[_textLayoutManagers copy] autorelease];
}

-(NSTextLayoutManager *)primaryTextLayoutManager {
   return _primaryTextLayoutManager;
}

-(void)setPrimaryTextLayoutManager:(NSTextLayoutManager *)manager {
   if(manager==nil || [_textLayoutManagers indexOfObjectIdenticalTo:manager]!=NSNotFound)
    _primaryTextLayoutManager=manager;
}

-(id)delegate {
   return _delegate;
}

-(void)setDelegate:(id)delegate {
   _delegate=delegate;
}

-(BOOL)automaticallySynchronizesTextLayoutManagers {
   return _automaticallySynchronizesTextLayoutManagers;
}

-(void)setAutomaticallySynchronizesTextLayoutManagers:(BOOL)value {
   _automaticallySynchronizesTextLayoutManagers=value;
}

-(BOOL)automaticallySynchronizesToBackingStore {
   return _automaticallySynchronizesToBackingStore;
}

-(void)setAutomaticallySynchronizesToBackingStore:(BOOL)value {
   _automaticallySynchronizesToBackingStore=value;
}

-(BOOL)hasEditingTransaction {
   return _editingTransactions>0;
}

/* The first one attached is the primary, as the documentation says. */
-(void)addTextLayoutManager:(NSTextLayoutManager *)manager {
   if(manager==nil || [_textLayoutManagers indexOfObjectIdenticalTo:manager]!=NSNotFound)
    return;
   [[manager textContentManager] removeTextLayoutManager:manager];
   [_textLayoutManagers addObject:manager];
   [manager _setTextContentManager:self];
   if(_primaryTextLayoutManager==nil)
    _primaryTextLayoutManager=manager;
}

-(void)removeTextLayoutManager:(NSTextLayoutManager *)manager {
   if([_textLayoutManagers indexOfObjectIdenticalTo:manager]==NSNotFound)
    return;
   [manager _setTextContentManager:nil];
   if(_primaryTextLayoutManager==manager)
    _primaryTextLayoutManager=nil;
   [_textLayoutManagers removeObjectIdenticalTo:manager];
   if(_primaryTextLayoutManager==nil && [_textLayoutManagers count]>0)
    _primaryTextLayoutManager=[_textLayoutManagers objectAtIndex:0];
}

-(void)performEditingTransactionUsingBlock:(void (^)(void))transaction {
   _editingTransactions++;
   @try {
    if(transaction!=nil)
     transaction();
   }
   @finally {
    _editingTransactions--;
   }
}

@end

@implementation NSTextContentStorage

-(instancetype)init {
   if((self=[super init])==nil)
    return nil;
   _textStorage=[[NSTextStorage alloc] init];
   return self;
}

-(void)dealloc {
   [_textStorage release];
   [super dealloc];
}

-(NSTextStorage *)textStorage {
   return _textStorage;
}

-(void)setTextStorage:(NSTextStorage *)textStorage {
   [textStorage retain];
   [_textStorage release];
   _textStorage=textStorage;
}

-(NSAttributedString *)attributedString {
   return (_textStorage!=nil)?[[[NSAttributedString alloc] initWithAttributedString:_textStorage] autorelease]:nil;
}

-(void)setAttributedString:(NSAttributedString *)string {
   if(_textStorage==nil)
    _textStorage=[[NSTextStorage alloc] init];
   if(string!=nil)
    [_textStorage setAttributedString:string];
   else
    [_textStorage deleteCharactersInRange:NSMakeRange(0,[_textStorage length])];
}

-(BOOL)includesTextListMarkers {
   return _includesTextListMarkers;
}

-(void)setIncludesTextListMarkers:(BOOL)value {
   _includesTextListMarkers=value;
}

@end
