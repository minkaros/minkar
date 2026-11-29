/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSComboBox.h>
#import <objc/runtime.h>
#import <AppKit/NSComboBoxCell.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSTextView.h>

NSString * const NSComboBoxSelectionDidChangeNotification=@"NSComboBoxSelectionDidChangeNotification";
NSString * const NSComboBoxSelectionIsChangingNotification=@"NSComboBoxSelectionIsChangingNotification";
NSString * const NSComboBoxWillDismissNotification=@"NSComboBoxWillDismissNotification";
NSString * const NSComboBoxWillPopUpNotification=@"NSComboBoxWillPopUpNotification";

@implementation NSComboBox

/* Minkar: as an editable text field's, no width of its own and its
   control's height; the cell's size was the frame's less its insets, so a
   combo box with no frame yet asked for a negative size. */
-(NSSize)intrinsicContentSize {
   CGFloat height=[[self cell] respondsToSelector:@selector(controlSize)] && [(NSCell *)[self cell] controlSize]==NSControlSizeSmall?19:22;

   return NSMakeSize(NSViewNoIntrinsicMetric,height);
}

/* Its own cell when made in code (a nib names it): not its superclass's. */
+(Class)cellClass {
   return [NSComboBoxCell class];
}


-dataSource {
   return [[self cell] dataSource];
}

-(BOOL)usesDataSource {
   return [[self cell] usesDataSource];
}

-(BOOL)isButtonBordered {
   return [[self cell] isButtonBordered];
}

-(CGFloat)itemHeight {
   return [[self cell] itemHeight];
}

-(BOOL)hasVerticalScroller {
   return [[self cell] hasVerticalScroller];
}

-(NSSize)intercellSpacing {
   return [[self cell] intercellSpacing];
}

-(BOOL)completes {
   return [[self cell] completes];
}

-(NSInteger)numberOfVisibleItems {
   return [[self cell] numberOfVisibleItems];
}

-(void)setDataSource:value {
   [[self cell] setDataSource:value];
   [self setNeedsDisplay:YES];
}

-(void)setUsesDataSource:(BOOL)value {
   [[self cell] setUsesDataSource:value];
   [self setNeedsDisplay:YES];
}

-(void)setButtonBordered:(BOOL)value {
   [[self cell] setButtonBordered:value];
   [self setNeedsDisplay:YES];
}

-(void)setItemHeight:(CGFloat)value {
   [[self cell] setItemHeight:value];
   [self setNeedsDisplay:YES];
}

-(void)setHasVerticalScroller:(BOOL)value {
   [[self cell] setHasVerticalScroller:value];
   [self setNeedsDisplay:YES];
}

-(void)setIntercellSpacing:(NSSize)value {
   [[self cell] setIntercellSpacing:value];
   [self setNeedsDisplay:YES];
}

-(void)setCompletes:(BOOL)completes {
   [[self cell] setCompletes:completes];
}

-(void)setNumberOfVisibleItems:(NSInteger)value {
   [[self cell] setNumberOfVisibleItems:value];
   [self setNeedsDisplay:YES];
}

-(NSInteger)numberOfItems {
   return [[self cell] numberOfItems];
}

-(NSArray *)objectValues {
   return [[self cell] objectValues];
}

-itemObjectValueAtIndex:(NSInteger)index {
   return [[self cell] itemObjectValueAtIndex:index];
}

-(NSInteger)indexOfItemWithObjectValue:(id)object {
   return [[self cell] indexOfItemWithObjectValue:object];
}

-(void)addItemWithObjectValue:(id)object {
   [[self cell] addItemWithObjectValue:object];
}

-(void)addItemsWithObjectValues:(NSArray *)objects {
   [[self cell] addItemsWithObjectValues:objects];
}

-(void)removeAllItems {
   [[self cell] removeAllItems];
}

-(void)removeItemAtIndex:(NSInteger)index {
   [[self cell] removeItemAtIndex:index];
}

-(void)removeItemWithObjectValue:value {
   [[self cell] removeItemWithObjectValue:value];
}

-(void)insertItemWithObjectValue:value atIndex:(NSInteger)index {
   [[self cell] insertItemWithObjectValue:value atIndex:index];
}

-(NSInteger)indexOfSelectedItem {
   return [[self cell] indexOfSelectedItem];
}

-objectValueOfSelectedItem {
   return [[self cell] objectValueOfSelectedItem];
}

-(void)selectItemAtIndex:(NSInteger)index {
   [[self cell] selectItemAtIndex:index];
}

-(void)selectItemWithObjectValue:value {
   [[self cell] selectItemWithObjectValue:value];
}

-(void)deselectItemAtIndex:(NSInteger)index {
   [[self cell] deselectItemAtIndex:index];
}

-(void)scrollItemAtIndexToTop:(NSInteger)index {
   [[self cell] scrollItemAtIndexToTop:index];
}

-(void)scrollItemAtIndexToVisible:(NSInteger)index {
   [[self cell] scrollItemAtIndexToVisible:index];
}

-(void)noteNumberOfItemsChanged {
   [[self cell] noteNumberOfItemsChanged];
}

-(void)reloadData {
   [[self cell] reloadData];
}

-(void)mouseDown:(NSEvent *)event {
   if(![[self cell] trackMouse:event inRect:[self bounds] ofView:self untilMouseUp:YES])
    [super mouseDown:event];
}

// hrm.. since the field editor has focus, we can use this delegate method to effect keyboard
// navigation.
// ...i also thought it might be fun to preserve the half-typed text in objectValue index 0...
- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)selector {
    int index = [[self cell] indexOfItemWithObjectValue:[self objectValue]];
    id objectCache = nil;

    if ([textView rangeForUserCompletion].location != NSNotFound)
        return NO;

    if (index == NSNotFound) {
        objectCache = [[self objectValue] retain];
        index = -1;
    }
    
    if (selector == @selector(moveUp:)) {
        [[self cell] selectItemAtIndex:index-1];
        [_currentEditor setString:[[self cell] objectValue]];
        if (objectCache != nil)
            [[self cell] insertItemWithObjectValue:[objectCache autorelease] atIndex:0];
        return YES;
    }
    else if (selector == @selector(moveDown:)) {
        [[self cell] selectItemAtIndex:index+1];
        [_currentEditor setString:[[self cell] objectValue]];
        if (objectCache != nil)
            [[self cell] insertItemWithObjectValue:[objectCache autorelease] atIndex:0];
        return YES;
    }

    return [super textView:textView doCommandBySelector:selector];
}

- (NSArray *)textView:(NSTextView *)textView completions:(NSArray *)words forPartialWordRange:(NSRange)range indexOfSelectedItem:(NSInteger *)index {
    NSString *string = [[self cell] completedString:[[textView string] substringWithRange:range]];

//    NSLog(@"NSComboBox delegate OK: %@", string);

    if (string != nil) {
        *index = 0;
        return [NSArray arrayWithObject:string];
    }
    else {
        *index = -1;
        return nil;
    }
}

/* Minkar: completing as the user types, as on the reference: each
   character typed at the end asks for a completion (completedString:), and
   the editor shows it with the part added selected, which more typing
   replaces and a backspace removes (no completion then). */
static char typedLengthKey;
static BOOL completing;

-(void)textDidChange:(NSNotification *)note {
   NSText  *editor=[note object];

   if(completing){
    [super textDidChange:note];
    return;
   }
   NSString *typed=[[[editor string] copy] autorelease];	/* the editor's own string changes with it */
   NSRange  selection=[editor selectedRange];
   NSUInteger previous=[objc_getAssociatedObject(self,&typedLengthKey) unsignedIntegerValue];

   objc_setAssociatedObject(self,&typedLengthKey,[NSNumber numberWithUnsignedInteger:[typed length]],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
   if([self completes] && [typed length]>previous && selection.length==0 && selection.location==[typed length]){
    NSString *completed=[[self cell] completedString:typed];

    if([completed length]>[typed length] &&
       [[completed substringToIndex:[typed length]] caseInsensitiveCompare:typed]==NSOrderedSame){
     completing=YES;
     [editor setString:completed];
     [editor setSelectedRange:NSMakeRange([typed length],[completed length]-[typed length])];
     completing=NO;
    }
   }
   [super textDidChange:note];
}

@end
