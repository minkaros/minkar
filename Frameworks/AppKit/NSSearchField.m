/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSSearchField.h>
#import <AppKit/NSSearchFieldCell.h>
#import <AppKit/NSKeyValueBinding.h>
#import <AppKit/NSText.h>
#import <Foundation/NSPredicate.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSTimer.h>
#import <objc/runtime.h>
#import "NSKeyValueBinding/NSBinder.h"

@interface NSObject (NSSearchFieldBinders)
+(Class)_binderClassForBinding:(id)binding;
-(id)_binderForBinding:(id)binding create:(BOOL)create;
@end

/* Minkar: the predicate binding (Cocoa Bindings Reference, NSSearchField):
   what is searched for makes a predicate, from the format in the
   NSPredicateFormat option with $value the text, and that is what the bound
   object gets, an array controller's filterPredicate for one; none while
   the field is empty. Nothing comes back to the field. */
@interface _NSSearchPredicateBinder : _NSBinder
-(void)_applyText:(NSString *)text;
@end

@implementation _NSSearchPredicateBinder

-(void)bind {
}

-(void)unbind {
}

-(void)startObservingChanges {
}

-(void)stopObservingChanges {
}

-(void)_applyText:(NSString *)text {
   NSString    *format=[[self options] objectForKey:NSPredicateFormatBindingOption];
   NSPredicate *predicate=nil;

   if([text length]>0 && [format isKindOfClass:[NSString class]] && [format length]>0)
    predicate=[[NSPredicate predicateWithFormat:format] predicateWithSubstitutionVariables:[NSDictionary dictionaryWithObject:text forKey:@"value"]];
   [[self destination] setValue:predicate forKeyPath:[self keyPath]];
}

@end

@implementation NSSearchField

+(Class)_binderClassForBinding:(id)binding {
   if([binding isEqual:NSPredicateBinding])
    return [_NSSearchPredicateBinder class];
   return [super _binderClassForBinding:binding];
}

/* Its own cell when made in code (a nib names it): not its superclass's. */
+(Class)cellClass {
   return [NSSearchFieldCell class];
}


-(NSSearchFieldCell *)_searchCell {
   return [self cell];
}

-(NSArray *)recentSearches {
   return [[self _searchCell] recentSearches];
}

-(NSString *)recentsAutosaveName {
   return [[self _searchCell] recentsAutosaveName];
}

-(void)setRecentSearches:(NSArray *)searches {
   [[self _searchCell] setRecentSearches:searches];
}

-(void)setRecentsAutosaveName:(NSString *)name {
   [[self _searchCell] setRecentsAutosaveName:name];
}

/* The cell's settings, on the field too, as on the reference (API 10.10). */
-(NSMenu *)searchMenuTemplate {
   return [[self _searchCell] searchMenuTemplate];
}

-(void)setSearchMenuTemplate:(NSMenu *)menu {
   [[self _searchCell] setSearchMenuTemplate:menu];
}

-(BOOL)sendsWholeSearchString {
   return [[self _searchCell] sendsWholeSearchString];
}

-(void)setSendsWholeSearchString:(BOOL)flag {
   [[self _searchCell] setSendsWholeSearchString:flag];
}

-(NSInteger)maximumRecents {
   return [[self _searchCell] maximumRecents];
}

-(void)setMaximumRecents:(NSInteger)value {
   [[self _searchCell] setMaximumRecents:value];
}

-(BOOL)sendsSearchStringImmediately {
   return [[self _searchCell] sendsSearchStringImmediately];
}

-(void)setSendsSearchStringImmediately:(BOOL)flag {
   [[self _searchCell] setSendsSearchStringImmediately:flag];
}

/* Whether the placeholder sits in the middle when the field is empty and
   not being edited (API 10.11); YES by default, as on the reference. */
static char centersPlaceholderKey;

-(BOOL)centersPlaceholder {
   NSNumber *value=objc_getAssociatedObject(self,&centersPlaceholderKey);

   return value!=nil?[value boolValue]:YES;
}

-(void)setCentersPlaceholder:(BOOL)flag {
   objc_setAssociatedObject(self,&centersPlaceholderKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
   [self setNeedsDisplay:YES];
}

/* ---- Searching as one types ----
   The field sends its action as the text changes, a moment after the last
   change or, with sendsSearchStringImmediately, at each; with
   sendsWholeSearchString only at Return, as any field. (The class's page and
   its cell's.) How long the moment is, the documentation does not say:
   Minkar's own choice. The delegate hears a search start with the first
   text and end when there is none. */
#define SEARCH_PAUSE 0.25

static char searchingKey;

-(void)_forgetPendingSearch {
   [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_searchNow) object:nil];
}

-(void)_searchNow {
   [self _forgetPendingSearch];
   [self sendAction:[self action] to:[self target]];
}

-(void)_tellSearching {
   BOOL searching=[[[self cell] stringValue] length]>0;
   BOOL was=[objc_getAssociatedObject(self,&searchingKey) boolValue];
   id   delegate=[self delegate];

   if(searching==was)
    return;
   objc_setAssociatedObject(self,&searchingKey,[NSNumber numberWithBool:searching],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
   if(searching && [delegate respondsToSelector:@selector(searchFieldDidStartSearching:)])
    [delegate searchFieldDidStartSearching:self];
   else if(!searching && [delegate respondsToSelector:@selector(searchFieldDidEndSearching:)])
    [delegate searchFieldDidEndSearching:self];
}

-(void)textDidChange:(NSNotification *)note {
   [super textDidChange:note];
   [self _tellSearching];
   if([self sendsWholeSearchString])
    return;
   [self _forgetPendingSearch];
   if([self sendsSearchStringImmediately])
    [self _searchNow];
   else
    [self performSelector:@selector(_searchNow) withObject:nil afterDelay:SEARCH_PAUSE
        inModes:[NSArray arrayWithObject:NSRunLoopCommonModes]];
}

/* Every search goes through here: typed, sent with Return, or emptied with
   the cancel button. One that was waiting is this one. */
-(BOOL)sendAction:(SEL)action to:(id)target {
   id binder=[self _binderForBinding:NSPredicateBinding create:NO];

   [self _forgetPendingSearch];
   [self _tellSearching];
   if([binder isKindOfClass:[_NSSearchPredicateBinder class]])
    [binder _applyText:[self stringValue]];
   if(action==NULL)
    return NO;
   return [super sendAction:action to:target];
}

-(void)dealloc {
   [self _forgetPendingSearch];
   [super dealloc];
}

@end
