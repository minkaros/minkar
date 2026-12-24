#import <AppKit/NSRuleEditor.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSPopUpButton.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSFont.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSRaise.h>
#import <objc/runtime.h>

/* MINKAR-INTERFACE-UNSOURCED: the string of
   NSRuleEditorRowsDidChangeNotification; the documentation gives the name,
   not the string. It holds its own name. */
NSString * const NSRuleEditorRowsDidChangeNotification=@"NSRuleEditorRowsDidChangeNotification";

/* Minkar: a rule editor's rows, in an associated object (NSRuleEditor's
   instance variables do not change). A row is its type, its parent row
   (-1 at the top), its criteria (one for each level, the delegate's) and
   their display values, and the view that shows them. */
@interface NSRuleEditorMinkarRow : NSObject {
@public
   NSRuleEditorRowType _type;
   NSInteger           _parent;
   NSMutableArray     *_criteria;
   NSMutableArray     *_displayValues;
   NSView             *_view;
}
@end

@implementation NSRuleEditorMinkarRow
-(void)dealloc {
   [_criteria release];
   [_displayValues release];
   [_view removeFromSuperview];
   [_view release];
   [super dealloc];
}
@end

@interface NSRuleEditorMinkarState : NSObject {
@public
   id              _delegate;   // not retained, as a delegate is not
   NSMutableArray *_rows;
}
@end

@implementation NSRuleEditorMinkarState
-init {
   _rows=[[NSMutableArray alloc] init];
   return self;
}
-(void)dealloc {
   [_rows release];
   [super dealloc];
}
@end

static char stateKey;

/* The height of a row: Minkar's own measure (a control's 23 points and a
   little room), as nothing reads it. */
#define kMinkarRuleEditorRowHeight 26.0

@implementation NSRuleEditor

static NSRuleEditorMinkarState *stateOf(NSRuleEditor *self) {
   NSRuleEditorMinkarState *state=objc_getAssociatedObject(self,&stateKey);

   if(state==nil){
    state=[[[NSRuleEditorMinkarState alloc] init] autorelease];
    objc_setAssociatedObject(self,&stateKey,state,OBJC_ASSOCIATION_RETAIN);
   }
   return state;
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   return self;
}

-(void)encodeWithCoder:(NSCoder*)coder {
}

-(NSRuleEditorNestingMode)nestingMode {
   return _nestingMode;
}

-(void)setNestingMode:(NSRuleEditorNestingMode)mode {
   _nestingMode=mode;
}

-(BOOL)canRemoveAllRows {
   return _canRemoveAllRows;
}

-(void)setCanRemoveAllRows:(BOOL)value {
   _canRemoveAllRows=value;
}

-(id<NSRuleEditorDelegate>)delegate {
   return stateOf(self)->_delegate;
}

-(void)setDelegate:(id<NSRuleEditorDelegate>)delegate {
   stateOf(self)->_delegate=delegate;
}

-(NSInteger)numberOfRows {
   return [stateOf(self)->_rows count];
}

-(NSRuleEditorMinkarRow *)_row:(NSInteger)index {
   NSMutableArray *rows=stateOf(self)->_rows;

   if(index<0 || index>=(NSInteger)[rows count])
    [NSException raise:NSRangeException format:@"-[NSRuleEditor %@]: row %ld out of range (%lu rows)",
       NSStringFromSelector(_cmd),(long)index,(unsigned long)[rows count]];
   return [rows objectAtIndex:index];
}

-(NSRuleEditorRowType)rowTypeForRow:(NSInteger)rowIndex {
   return [self _row:rowIndex]->_type;
}

-(NSInteger)parentRowForRow:(NSInteger)rowIndex {
   return [self _row:rowIndex]->_parent;
}

-(NSArray *)criteriaForRow:(NSInteger)row {
   return [[[self _row:row]->_criteria copy] autorelease];
}

-(NSArray *)displayValuesForRow:(NSInteger)row {
   return [[[self _row:row]->_displayValues copy] autorelease];
}

/* The criteria from the given level down, as the delegate gives them:
   below each criterion its first child, until one has no children. */
-(void)_fillRow:(NSRuleEditorMinkarRow *)row atIndex:(NSInteger)rowIndex fromLevel:(NSUInteger)level {
   id delegate=stateOf(self)->_delegate;

   while([row->_criteria count]>level)
    [row->_criteria removeLastObject];
   while([row->_displayValues count]>level)
    [row->_displayValues removeLastObject];
   if(delegate==nil)
    return;
   for(;level<64;level++){
    id        parent=(level==0)?nil:[row->_criteria objectAtIndex:level-1];
    NSInteger count=[delegate ruleEditor:self numberOfChildrenForCriterion:parent withRowType:row->_type];
    id        child,value;

    if(count<=0)
     break;
    child=[delegate ruleEditor:self child:0 forCriterion:parent withRowType:row->_type];
    if(child==nil)
     break;
    [row->_criteria addObject:child];
    value=[delegate ruleEditor:self displayValueForCriterion:child inRow:rowIndex];
    [row->_displayValues addObject:(value!=nil)?value:@""];
   }
}

-(NSString *)_titleOfDisplayValue:(id)value {
   if([value isKindOfClass:[NSMenuItem class]])
    return [value title];
   if([value isKindOfClass:[NSString class]])
    return value;
   return [value description];
}

/* A row's view: its display values left to right. A level whose
   criterion has alternatives is a pop-up menu of them. */
-(void)_layOutRow:(NSRuleEditorMinkarRow *)row atIndex:(NSInteger)rowIndex {
   id      delegate=stateOf(self)->_delegate;
   NSRect  bounds=[self bounds];
   NSRect  frame=NSMakeRect(0,[self isFlipped]?rowIndex*kMinkarRuleEditorRowHeight:NSMaxY(bounds)-(rowIndex+1)*kMinkarRuleEditorRowHeight,
                            NSWidth(bounds),kMinkarRuleEditorRowHeight);
   CGFloat x=4;

   if(row->_view==nil){
    row->_view=[[NSView alloc] initWithFrame:frame];
    [row->_view setAutoresizingMask:NSViewWidthSizable|([self isFlipped]?NSViewMaxYMargin:NSViewMinYMargin)];
    [self addSubview:row->_view];
   }
   [row->_view setFrame:frame];
   for(NSView *old in [[[row->_view subviews] copy] autorelease])
    [old removeFromSuperview];

   for(NSUInteger level=0;level<[row->_displayValues count];level++){
    id        value=[row->_displayValues objectAtIndex:level];
    id        parent=(level==0)?nil:[row->_criteria objectAtIndex:level-1];
    NSInteger count=(delegate!=nil)?[delegate ruleEditor:self numberOfChildrenForCriterion:parent withRowType:row->_type]:0;
    NSView   *item;

    if([value isKindOfClass:[NSView class]])
     item=value;
    else if(count>1){
     NSPopUpButton *popUp=[[[NSPopUpButton alloc] initWithFrame:NSMakeRect(0,0,120,23) pullsDown:NO] autorelease];
     NSInteger      selected=0;

     for(NSInteger i=0;i<count;i++){
      id child=[delegate ruleEditor:self child:i forCriterion:parent withRowType:row->_type];
      id shown=(child!=nil)?[delegate ruleEditor:self displayValueForCriterion:child inRow:rowIndex]:nil;

      [popUp addItemWithTitle:[self _titleOfDisplayValue:(shown!=nil)?shown:@""]];
      [[popUp lastItem] setRepresentedObject:child];
      if(child!=nil && [child isEqual:[row->_criteria objectAtIndex:level]])
       selected=i;
     }
     [popUp selectItemAtIndex:selected];
     [popUp setTag:(NSInteger)level];
     [popUp setTarget:self];
     [popUp setAction:@selector(_minkarCriterionChosen:)];
     [popUp sizeToFit];
     item=popUp;
    }
    else {
     NSTextField *label=[[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,100,17)] autorelease];

     [label setStringValue:[self _titleOfDisplayValue:value]];
     [label setEditable:NO];
     [label setSelectable:NO];
     [label setBordered:NO];
     [label setDrawsBackground:NO];
     [label sizeToFit];
     item=label;
    }
    NSRect itemFrame=[item frame];
    itemFrame.origin=NSMakePoint(x,floor((kMinkarRuleEditorRowHeight-NSHeight(itemFrame))/2));
    [item setFrame:itemFrame];
    [row->_view addSubview:item];
    x+=NSWidth(itemFrame)+6;
   }
}

-(void)_layOutRows {
   NSMutableArray *rows=stateOf(self)->_rows;

   for(NSUInteger i=0;i<[rows count];i++)
    [self _layOutRow:[rows objectAtIndex:i] atIndex:i];
   [self setNeedsDisplay:YES];
}

-(void)_rowsDidChange {
   NSNotification *note=[NSNotification notificationWithName:NSRuleEditorRowsDidChangeNotification object:self];
   id              delegate=stateOf(self)->_delegate;

   [self _layOutRows];
   if([delegate respondsToSelector:@selector(ruleEditorRowsDidChange:)])
    [delegate ruleEditorRowsDidChange:note];
   [[NSNotificationCenter defaultCenter] postNotification:note];
}

/* Another alternative chosen in a row's pop-up menu: that level's
   criterion, and the delegate's first children below it again. */
-(void)_minkarCriterionChosen:(NSPopUpButton *)sender {
   NSMutableArray *rows=stateOf(self)->_rows;
   id              delegate=stateOf(self)->_delegate;

   for(NSUInteger index=0;index<[rows count];index++){
    NSRuleEditorMinkarRow *row=[rows objectAtIndex:index];
    NSUInteger             level=(NSUInteger)[sender tag];
    id                     child=[[sender selectedItem] representedObject];

    if([sender superview]!=row->_view || level>=[row->_criteria count] || child==nil)
     continue;
    [row->_criteria replaceObjectAtIndex:level withObject:child];
    id value=[delegate ruleEditor:self displayValueForCriterion:child inRow:index];
    [row->_displayValues replaceObjectAtIndex:level withObject:(value!=nil)?value:@""];
    [self _fillRow:row atIndex:index fromLevel:level+1];
    [self _rowsDidChange];
    return;
   }
}

/* A new row of the type, at the index, under the parent row (-1: at the
   top), with the delegate's first criterion at each level. */
-(void)insertRowAtIndex:(NSInteger)rowIndex withType:(NSRuleEditorRowType)rowType asSubrowOfRow:(NSInteger)parentRow animate:(BOOL)shouldAnimate {
   NSMutableArray        *rows=stateOf(self)->_rows;
   NSRuleEditorMinkarRow *row;

   if(rowIndex<0 || rowIndex>(NSInteger)[rows count] || parentRow>=rowIndex || parentRow<-1)
    [NSException raise:NSInvalidArgumentException format:@"-[NSRuleEditor insertRowAtIndex:withType:asSubrowOfRow:animate:]: row %ld under row %ld (%lu rows)",
       (long)rowIndex,(long)parentRow,(unsigned long)[rows count]];
   row=[[[NSRuleEditorMinkarRow alloc] init] autorelease];
   row->_type=rowType;
   row->_parent=parentRow;
   row->_criteria=[[NSMutableArray alloc] init];
   row->_displayValues=[[NSMutableArray alloc] init];
   // Rows below move down one: their parents with them.
   for(NSRuleEditorMinkarRow *other in rows)
    if(other->_parent>=rowIndex)
     other->_parent++;
   [rows insertObject:row atIndex:rowIndex];
   [self _fillRow:row atIndex:rowIndex fromLevel:0];
   [self _rowsDidChange];
}

/* A new simple row after the last one, at the top level. */
-(void)addRow:(id)sender {
   [self insertRowAtIndex:[self numberOfRows] withType:NSRuleEditorRowTypeSimple asSubrowOfRow:-1 animate:NO];
}

@end
