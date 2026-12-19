/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSPageController: see the header. What each method does is taken from
 * the class's documentation, as the header says.
 */

#import <AppKit/NSPageController.h>
#import <AppKit/NSView.h>
#import <Foundation/Foundation.h>

@implementation NSPageController {
    id _pageDelegate;
    NSArray *_arrangedObjects;
    NSInteger _selectedIndex;
    NSPageControllerTransitionStyle _transitionStyle;
    NSViewController *_selectedViewController;
    NSMutableDictionary *_viewControllers;   /* identifier: view controller */
}

-(void)dealloc {
   [_arrangedObjects release];
   [_selectedViewController release];
   [_viewControllers release];
   [super dealloc];
}

-(id)delegate {
   return _pageDelegate;
}

-(void)setDelegate:(id)delegate {
   _pageDelegate=delegate;
}

-(NSPageControllerTransitionStyle)transitionStyle {
   return _transitionStyle;
}

/* Kept: the pages change at once in every style. */
-(void)setTransitionStyle:(NSPageControllerTransitionStyle)style {
   _transitionStyle=style;
}

-(NSArray *)arrangedObjects {
   return (_arrangedObjects!=nil)?_arrangedObjects:[NSArray array];
}

/* The selected index stays where it can; past the new last object it
   becomes that object's. */
-(void)setArrangedObjects:(NSArray *)objects {
   objects=[objects copy];
   [_arrangedObjects release];
   _arrangedObjects=objects;
   if(_selectedIndex>=(NSInteger)[_arrangedObjects count])
    _selectedIndex=MAX((NSInteger)[_arrangedObjects count]-1,0);
   [self _showSelectedObject];
}

-(NSInteger)selectedIndex {
   return _selectedIndex;
}

/* An index outside the arranged objects changes nothing. */
-(void)setSelectedIndex:(NSInteger)index {
   if(index<0 || index>=(NSInteger)[_arrangedObjects count])
    return;
   _selectedIndex=index;
   [self _showSelectedObject];
}

-(NSViewController *)selectedViewController {
   return _selectedViewController;
}

/* The objects after the selected one are dropped, the object added after
   it and selected (a browser's history). */
-(void)navigateForwardToObject:(id)object {
   NSMutableArray *objects=[NSMutableArray array];

   if(object==nil)
    return;
   if([_arrangedObjects count]>0)
    [objects addObjectsFromArray:[_arrangedObjects subarrayWithRange:NSMakeRange(0,_selectedIndex+1)]];
   [objects addObject:object];
   [_arrangedObjects release];
   _arrangedObjects=[objects copy];
   _selectedIndex=(NSInteger)[_arrangedObjects count]-1;
   [self _showSelectedObject];
}

/* Nothing is in a live transition: there is nothing to complete. */
-(void)completeTransition {
}

-(void)navigateBack:(id)sender {
   if(_selectedIndex>0)
    [self setSelectedIndex:_selectedIndex-1];
}

-(void)navigateForward:(id)sender {
   if(_selectedIndex+1<(NSInteger)[_arrangedObjects count])
    [self setSelectedIndex:_selectedIndex+1];
}

-(void)takeSelectedIndexFrom:(id)sender {
   if([sender respondsToSelector:@selector(integerValue)])
    [self setSelectedIndex:[sender integerValue]];
}

/* Book mode when the delegate names a view controller for each object:
   one view controller for each identifier, made once, prepared with the
   object (by the delegate, or given it as its represented object), its
   view in this controller's view, in the delegate's frame or the whole
   view. The delegate is then told of the object. */
-(void)_showSelectedObject {
   id delegate=_pageDelegate;
   id object;

   if([_arrangedObjects count]==0)
    return;
   object=[_arrangedObjects objectAtIndex:_selectedIndex];

   if([delegate respondsToSelector:@selector(pageController:identifierForObject:)] &&
      [delegate respondsToSelector:@selector(pageController:viewControllerForIdentifier:)]){
    NSPageControllerObjectIdentifier identifier=[delegate pageController:self identifierForObject:object];
    NSViewController *controller=(identifier!=nil)?[_viewControllers objectForKey:identifier]:nil;
    NSView *container=[self view];
    NSView *page;

    if(controller==nil && identifier!=nil){
     controller=[delegate pageController:self viewControllerForIdentifier:identifier];
     if(controller!=nil){
      if(_viewControllers==nil)
       _viewControllers=[[NSMutableDictionary alloc] init];
      [_viewControllers setObject:controller forKey:identifier];
     }
    }
    if(controller!=nil){
     if([delegate respondsToSelector:@selector(pageController:prepareViewController:withObject:)])
      [delegate pageController:self prepareViewController:controller withObject:object];
     else
      [controller setRepresentedObject:object];
     page=[controller view];
     if(_selectedViewController!=controller)
      [[_selectedViewController view] removeFromSuperview];
     if([delegate respondsToSelector:@selector(pageController:frameForObject:)])
      [page setFrame:[delegate pageController:self frameForObject:object]];
     else {
      [page setFrame:[container bounds]];
      [page setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
     }
     if([page superview]!=container)
      [container addSubview:page];
    }
    [controller retain];
    [_selectedViewController release];
    _selectedViewController=controller;
   }
   if([delegate respondsToSelector:@selector(pageController:didTransitionToObject:)])
    [delegate pageController:self didTransitionToObject:object];
}

@end
