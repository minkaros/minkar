/* Copyright (c) 2009 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSCollectionViewItem.h>
#import <objc/runtime.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSCell.h>
#import <AppKit/NSNib.h>
#import <AppKit/NSKeyValueBinding.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSBundle.h>

/* Minkar: the binders of a view (NSKeyValueBinding/NSObject+BindingSupport.m). */
@interface NSObject (NSCollectionViewItemBindings)
- (NSArray *)_allUsedBinders;
@end

@interface NSObject (NSCollectionViewItemBinder)
- (NSString *)binding;
- (id)destination;
- (NSString *)keyPath;
- (id)options;
@end

@implementation NSCollectionViewItem

/* Minkar: what NSViewController reads back (its nib's name and title);
   the view is not archived. */
-(void)encodeWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];
   [coder encodeObject:[self nibName] forKey:@"NSNibName"];
   [coder encodeObject:[self title] forKey:@"NSTitle"];
   if([[self nibBundle] bundleIdentifier]!=nil)
    [coder encodeObject:[[self nibBundle] bundleIdentifier] forKey:@"NSNibBundleIdentifier"];
}

-initWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];
   return [super initWithCoder:coder];
}

/* Whether a new item of the class finds a view of its own: in its nib,
   from loadView, or in a nib of its class's name. */
static BOOL loadsItsOwnView(NSCollectionViewItem *self) {
   NSString *name=NSStringFromClass([self class]);
   NSBundle *bundle=[self nibBundle];

   if([self nibName]!=nil)
    return YES;
   if([[self class] instanceMethodForSelector:@selector(loadView)]!=[NSCollectionViewItem instanceMethodForSelector:@selector(loadView)])
    return YES;
   if(bundle==nil)
    bundle=[NSBundle bundleForClass:[self class]];
   if([name rangeOfString:@"."].location!=NSNotFound)
    name=[[name componentsSeparatedByString:@"."] lastObject];
   return [bundle pathForResource:name ofType:@"nib"]!=nil || [[NSBundle mainBundle] pathForResource:name ofType:@"nib"]!=nil;
}

/* A copy of a view and of the views in it: their class, frame, the
   settings every view and control has, a control's cell, and their
   bindings, those to the prototype bound to the new item. The reference
   copies the view by archiving it; Minkar's views are not archived yet,
   so what a view keeps beyond these is not copied (said once). */
static NSView *copyOfView(NSView *view,NSCollectionViewItem *prototype,NSCollectionViewItem *item,BOOL *partial) {
   NSView *copy=[[[[view class] alloc] initWithFrame:[view frame]] autorelease];

   [copy setAutoresizingMask:[view autoresizingMask]];
   [copy setHidden:[view isHidden]];
   [copy setAlphaValue:[view alphaValue]];
   [copy setToolTip:[view toolTip]];
   if([view isKindOfClass:[NSControl class]]){
    NSCell *cell=[[[(NSControl *)view cell] copy] autorelease];

    if(cell!=nil)
     [(NSControl *)copy setCell:cell];
    [(NSControl *)copy setEnabled:[(NSControl *)view isEnabled]];
    [(NSControl *)copy setTarget:[(NSControl *)view target]];
    [(NSControl *)copy setAction:[(NSControl *)view action]];
   }
   else if([view class]!=[NSView class])
    *partial=YES;
   if([view respondsToSelector:@selector(_allUsedBinders)])
    for(id binder in [view _allUsedBinders]){
     id destination=[binder destination];

     if([binder binding]==nil || destination==nil)
      continue;
     [copy bind:[binder binding] toObject:(destination==prototype)?item:destination withKeyPath:[binder keyPath] options:[binder options]];
    }
   for(NSView *subview in [view subviews])
    [copy addSubview:copyOfView(subview,prototype,item,partial)];
   return copy;
}

/* The view in copy that is where view is in original. */
static NSView *viewAtSamePlace(NSView *view,NSView *original,NSView *copy) {
   NSMutableArray *path=[NSMutableArray array];
   NSView *walk;

   if(view==nil)
    return nil;
   for(walk=view;walk!=nil && walk!=original;walk=[walk superview])
    [path insertObject:[NSNumber numberWithUnsignedInteger:[[[walk superview] subviews] indexOfObjectIdenticalTo:walk]] atIndex:0];
   if(walk==nil)
    return nil;
   for(NSNumber *index in path){
    if([index unsignedIntegerValue]>=[[copy subviews] count])
     return nil;
    copy=[[copy subviews] objectAtIndex:[index unsignedIntegerValue]];
   }
   return copy;
}

/* An item of the same class showing the same object: its view comes from
   its nib (or loadView) when it has one, else is a copy of this item's. */
-copyWithZone:(NSZone *)zone {
   NSCollectionViewItem *copy=[[[self class] allocWithZone:zone] initWithNibName:[self nibName] bundle:[self nibBundle]];

   [copy setTitle:[self title]];
   [copy setRepresentedObject:[self representedObject]];
   if(!loadsItsOwnView(self) && [self view]!=nil){
    BOOL    partial=NO;
    NSView *view=copyOfView([self view],self,copy,&partial);

    [copy setView:view];
    [copy setImageView:(id)viewAtSamePlace((NSView *)[self imageView],[self view],view)];
    [copy setTextField:(id)viewAtSamePlace((NSView *)[self textField],[self view],view)];
    if(partial)
     NSLog(@"-[NSCollectionViewItem copyWithZone:]: the prototype's views are copied by class, frame, cell and bindings; what else a view of class %@ keeps is not copied yet",[[self view] class]);
   }
   return copy;
}

-(NSCollectionView *)collectionView {
   return _collectionView;
}

-(BOOL)isSelected {
   return _isSelected;
}

-(void)setSelected:(BOOL)value {
   _isSelected=value;
}

/* Minkar: the collection view showing it (not retained). */
-(void)_setCollectionView:(NSCollectionView *)view {
   _collectionView=view;
}

/* Minkar: the outlets and the highlight, kept beside the instance
   variables (whose layout subclasses may know). */
static char imageViewKey, textFieldKey, highlightKey;

-(NSImageView *)imageView {
   return objc_getAssociatedObject(self,&imageViewKey);
}

-(void)setImageView:(NSImageView *)view {
   objc_setAssociatedObject(self,&imageViewKey,view,OBJC_ASSOCIATION_ASSIGN);
}

-(NSTextField *)textField {
   return objc_getAssociatedObject(self,&textFieldKey);
}

-(void)setTextField:(NSTextField *)field {
   objc_setAssociatedObject(self,&textFieldKey,field,OBJC_ASSOCIATION_ASSIGN);
}

-(NSCollectionViewItemHighlightState)highlightState {
   return [objc_getAssociatedObject(self,&highlightKey) integerValue];
}

-(void)setHighlightState:(NSCollectionViewItemHighlightState)state {
   objc_setAssociatedObject(self,&highlightKey,[NSNumber numberWithInteger:state],OBJC_ASSOCIATION_RETAIN);
}

@end
