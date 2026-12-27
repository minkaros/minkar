/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSPopUpButtonCell.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSStringDrawing.h>
#import "NSMenu.subproj/NSMenuView.h"
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSRaise.h>
#import <objc/runtime.h>
#import <AppKit/NSKeyValueBinding.h>
#import <AppKit/NSPopUpButton.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSWindow.h>

static char menuItemKey;

@interface NSButtonCell (NSPopUpButtonCellGeometry)
-(NSRect)getControlSizeAdjustment:(BOOL)flipped;
@end

@implementation NSPopUpButtonCell

/* The item the button shows: the one given with setMenuItem: when it does
   not use its menu's, else the selected one (a pull-down's first). */
-(NSMenuItem *)_displayedItem {
   NSArray *itemArray=[_menu itemArray];

   if(!_usesItemFromMenu){
    NSMenuItem *item=objc_getAssociatedObject(self,&menuItemKey);

    if(item!=nil)
     return item;
   }
   if(_selectedIndex<0 || _pullsDown || _selectedIndex>=(NSInteger)[itemArray count])
    return ([itemArray count]>0)?[itemArray objectAtIndex:0]:nil;
   return [itemArray objectAtIndex:_selectedIndex];
}

/* The cell hears its menu change, also when items go in or out through
   the menu itself (TextMate empties and fills its preferences' menus), so
   its selection and title follow. */
-(void)_watchMenuInsteadOf:(NSMenu *)old {
   NSNotificationCenter *center=[NSNotificationCenter defaultCenter];
   NSString             *names[3]={ NSMenuDidAddItemNotification,NSMenuDidRemoveItemNotification,NSMenuDidChangeItemNotification };
   int                   i;

   if(old!=nil)
    for(i=0;i<3;i++)
     [center removeObserver:self name:names[i] object:old];
   if(_menu!=nil)
    for(i=0;i<3;i++)
     [center addObserver:self selector:@selector(_menuDidChange:) name:names[i] object:_menu];
}

/* The same item stays selected as others go in or out before it; one that
   goes leaves no selection; with none, a pop-up shows its first item. */
-(void)_menuDidChange:(NSNotification *)note {
   NSInteger count=[_menu numberOfItems];
   NSInteger index=[[[note userInfo] objectForKey:@"NSMenuItemIndex"] integerValue];

   if([[note name] isEqualToString:NSMenuDidAddItemNotification]){
    if(_selectedIndex>=0 && index<=_selectedIndex)
     _selectedIndex++;
   }
   else if([[note name] isEqualToString:NSMenuDidRemoveItemNotification]){
    if(index==_selectedIndex)
     _selectedIndex=-1;
    else if(index<_selectedIndex)
     _selectedIndex--;
   }
   if(_selectedIndex>=count)
    _selectedIndex=-1;
   if(_selectedIndex<0 && !_pullsDown){
    NSInteger i;

    for(i=0;i<count;i++)
     if(![[_menu itemAtIndex:i] isSeparatorItem]){
      _selectedIndex=i;
      break;
     }
   }
   [self synchronizeTitleAndSelectedItem];
}

-init {
   self = [super init];
   _pullsDown = NO;
   _menu = [[NSMenu alloc] init];
   _selectedIndex=-1;
   _arrowPosition = NSPopUpArrowAtCenter;
   _preferredEdge = NSMaxYEdge;
   _usesItemFromMenu=YES;
   // A pop-up's title is its item's: none, not a button's "Button".
   [super setTitle:@""];
   [self _watchMenuInsteadOf:nil];
   return self;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSUnimplementedMethod();
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];
   if([coder allowsKeyedCoding]){
    _pullsDown=[coder decodeBoolForKey:@"NSPullDown"];
    _menu=[[coder decodeObjectForKey:@"NSMenu"] retain];
    [self _watchMenuInsteadOf:nil];
    _selectedIndex=[coder decodeIntForKey:@"NSSelectedIndex"];
    _arrowPosition = [coder decodeIntForKey: @"NSArrowPosition"];
    _preferredEdge = [coder decodeIntForKey: @"NSPreferredEdge"];
    _usesItemFromMenu=[coder decodeBoolForKey:@"NSUsesItemFromMenu"];

    [self synchronizeTitleAndSelectedItem];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class], [coder class]];
   }
   return self;
}

-copyWithZone:(NSZone *)zone {
   NSPopUpButtonCell *copy = [super copyWithZone:zone];

   copy->_menu = [_menu copy];
   [copy _watchMenuInsteadOf:nil];

   return copy;
}

-initTextCell:(NSString *)string pullsDown:(BOOL)pullDown {
   [super initTextCell:string];
   _menu = [[NSMenu alloc] initWithTitle:string];
   [_menu addItemWithTitle:string action:[self action] keyEquivalent:@""];
   [self _watchMenuInsteadOf:nil];
   _arrowPosition = NSPopUpArrowAtCenter;
   _preferredEdge = NSMaxYEdge;
   _pullsDown=pullDown;
   _usesItemFromMenu=YES;
   return self;
}

-(void)dealloc {
   [[NSNotificationCenter defaultCenter] removeObserver:self];
   [_menu release];
   [super dealloc];
}

-(BOOL)isOpaque {
   return NO;
}

-(BOOL)pullsDown {
   return _pullsDown;
}

-(NSMenu *)menu {
   return _menu;
}

-(BOOL)autoenablesItems {
   return _autoenablesItems;
}

-(NSPopUpArrowPosition)arrowPosition {
    return _arrowPosition;
}

-(NSRectEdge)preferredEdge {
   return _preferredEdge;
}

-(NSArray *)itemArray {
   return [_menu itemArray];
}

-(NSInteger)numberOfItems {
   return [_menu numberOfItems];
}

-(NSMenuItem *)itemAtIndex:(NSInteger)index {
   return [_menu itemAtIndex:index];
}

-(NSMenuItem *)itemWithTitle:(NSString *)title {
   return [_menu itemWithTitle:title];
}

-(NSMenuItem *)lastItem {
   if([_menu numberOfItems]==0)
    return nil;
    
   return [_menu itemAtIndex:[_menu numberOfItems]-1];
}

-(NSInteger)indexOfItem:(NSMenuItem *)item {
   return [_menu indexOfItem:item];
}

-(NSInteger)indexOfItemWithTitle:(NSString *)title {
   return [_menu indexOfItemWithTitle:title];
}

-(NSInteger)indexOfItemWithTag:(NSInteger)tag {
   return [_menu indexOfItemWithTag:tag];
}

-(NSInteger)indexOfItemWithRepresentedObject:object {
   return [_menu indexOfItemWithRepresentedObject:object];
}

-(NSInteger)indexOfItemWithTarget:target andAction:(SEL)action {
   return [_menu indexOfItemWithTarget:target andAction:action];
}

-(NSMenuItem *)selectedItem {
  if(_selectedIndex<0)
   return nil;
   
	if (_selectedIndex >= [_menu numberOfItems]) {
		return nil;
	}
	
  return [_menu itemAtIndex:_selectedIndex];
}

-(NSString *)titleOfSelectedItem {
   return [[self selectedItem] title];
}

-(NSInteger)indexOfSelectedItem {
   return _selectedIndex;
}

-(void)setPullsDown:(BOOL)flag {
    _pullsDown = flag;
}

-(void)setMenu:(NSMenu *)menu {
   NSMenu *old=_menu;

   menu=[menu retain];
   _menu = menu;
   [self _watchMenuInsteadOf:old];
   [old release];
   
   if([_menu numberOfItems]>0)
    _selectedIndex=0;
   else
    _selectedIndex=-1;

   [self synchronizeTitleAndSelectedItem];
}

-(void)setAutoenablesItems:(BOOL)value {
   _autoenablesItems=value?YES:NO;
}

-(void)setArrowPosition:(NSPopUpArrowPosition)position {
    _arrowPosition = position;
}

-(void)setPreferredEdge:(NSRectEdge)edge {
   edge=_preferredEdge;
}

-(void)_addItemWithTitle:(NSString *)title {
    
    NSMenuItem *duplicate=[_menu itemWithTitle: title];
    if (duplicate != nil) {
        // don't allow items with duplicate titles by default
        [_menu removeItem: duplicate];
    }
    
   [_menu addItemWithTitle:title action:@selector(_popUpItemAction:) keyEquivalent:nil];
    NSMenuItem *item=[[_menu itemArray] lastObject];
    [item setTarget: self];
    
   if(_selectedIndex<0)
    _selectedIndex=0;
}

-(void)addItemWithTitle:(NSString *)title {
   [self _addItemWithTitle:title];
   [self synchronizeTitleAndSelectedItem];
}

-(void)addItemsWithTitles:(NSArray *)titles {
   NSInteger i,count=[titles count];

   for(i=0;i<count;i++)
    [self _addItemWithTitle:[titles objectAtIndex:i]];
    
   [self synchronizeTitleAndSelectedItem];
}

-(void)removeAllItems {
   [_menu removeAllItems];
	_selectedIndex = -1;
	[self synchronizeTitleAndSelectedItem];
}

-(void)removeItemAtIndex:(NSInteger)index {
   [_menu removeItemAtIndex:index];
	
	if (_selectedIndex >= [_menu numberOfItems]) {
		// Don't know what to select anymore...
		_selectedIndex = -1;
	}
	[self synchronizeTitleAndSelectedItem];
}

-(void)removeItemWithTitle:(NSString *)title {
   NSInteger index=[self indexOfItemWithTitle:title];
   [self removeItemAtIndex:index];
}

-(void)insertItemWithTitle:(NSString *)title atIndex:(NSInteger)index {
   [_menu insertItemWithTitle:title action:@selector(_popUpItemAction:) keyEquivalent:nil atIndex:index];
    NSMenuItem *check=[_menu itemAtIndex:index];
    [check setTarget: self];

   [self synchronizeTitleAndSelectedItem];
}

-(void)selectItem:(NSMenuItem *)item {

    NSInteger selectedIndex = _selectedIndex;
   if(item==nil)
    selectedIndex=-1;
   else {
    NSInteger check=[[_menu itemArray] indexOfObjectIdenticalTo:item];
    
    selectedIndex=(check==NSNotFound)?-1:check;
   }

    if (selectedIndex != _selectedIndex) {
        [self willChangeValueForKey:@"selectedItem"];
        _selectedIndex = selectedIndex;
        [self didChangeValueForKey:@"selectedItem"];
    }
   [self synchronizeTitleAndSelectedItem];
}

-(void)selectItemAtIndex:(NSInteger)index {
   NSMenuItem *item=(index<0)?nil:[self itemAtIndex:index];

   [self selectItem:item];
}

-(void)selectItemWithTitle:(NSString *)title {
   [self selectItemAtIndex:[self indexOfItemWithTitle:title]];
}

-(BOOL)selectItemWithTag:(NSInteger)tag {   
   NSInteger index=[self indexOfItemWithTag:tag];
   
   if(index<0)
    return NO;

   [self selectItemAtIndex:index];
   return YES;
}

-(NSString *)itemTitleAtIndex:(NSInteger)index {
   return [[self itemAtIndex:index] title];
}

-(NSArray *)itemTitles {
   NSMutableArray *result=[NSMutableArray array];
   NSArray *array=[self itemArray];
   NSInteger i,count=[array count];
   
   for(i=0;i<count;i++)
    [result addObject:[[array objectAtIndex:i] title]];
   
   return result;
}

-(void)synchronizeTitleAndSelectedItem {
   NSMenuItem *item=[self _displayedItem];

  [super setTitle:[item title]];
    // For a redraw of the control
  [(NSControl *)[self controlView] updateCell:self];
}


-(NSImage *)arrowImage {
   if(_pullsDown)
    return [NSImage imageNamed:@"NSPopUpButtonCellPullDown"];
   else
    return [NSImage imageNamed:@"NSPopUpButtonCellPopUp"];
}

-(NSRect)_arrowRectForRect:(NSRect)frame
{
	NSRect result = NSZeroRect;
	if( _arrowPosition != NSPopUpNoArrow ) {
		NSImage * arrowImage = ( _arrowPosition != NSPopUpNoArrow ) ? [self arrowImage] : NULL;
		
		if (arrowImage != nil) {
			
			// Scale down the arrows so they look proportional to the control size
			float sizeFactor = 0;
			
			switch ([self controlSize]) {
				case NSRegularControlSize:
					sizeFactor = 0;
					break;
				case NSSmallControlSize:
					sizeFactor = 1;
					break;
				case NSMiniControlSize:
					sizeFactor = 2;
					break;
			}
			NSRect otherFrame = frame;
			NSSize arrowSize = [arrowImage size];
			otherFrame.origin.x += otherFrame.size.width - ( arrowSize.width + (4 - sizeFactor) );
			otherFrame.origin.y += ( otherFrame.size.height - arrowSize.height ) / 2;
			otherFrame.size =  arrowSize;
			
			result = NSInsetRect(otherFrame, sizeFactor, sizeFactor);
		}
	}
	return result;
}

-(NSRect)titleRectForBounds:(NSRect)rect 
{
	rect = [super titleRectForBounds:rect];
	if (_arrowPosition != NSPopUpNoArrow) {
		// Don't use the room used by the arrow, with some margin
		NSRect arrowRect = [self _arrowRectForRect:rect];
		rect.size.width = NSMinX(arrowRect) - NSMinX(rect) - 5.;
	}
	return rect;
}

/* Where the bezel is drawn: rounded, Atlas's push button face (one
   height for the control size, centered: NSButtonCell's rule); round rect
   (what tables use), the reference's, measured on it (NSButtonCell draws
   it so). NSZeroRect for the others. */
-(NSRect)_referenceBezelRectForFrame:(NSRect)frame inView:(NSView *)controlView {
   NSRect bezel=frame;

   if(![self isBordered])
    return NSZeroRect;
   if([self bezelStyle]==NSRoundedBezelStyle){
    CGFloat height=MIN(NSHeight(frame),22-[self controlSize]*3);

    bezel.origin.y=floor(NSMidY(frame)-height/2);
    bezel.size.height=height;
    return bezel;
   }
   if([self bezelStyle]==NSRoundRectBezelStyle && [self controlSize]!=NSMiniControlSize){
    CGFloat height=([self controlSize]==NSSmallControlSize)?16:18;
    CGFloat top=floor((NSHeight(frame)-height)/2);

    bezel.size.height=height;
    bezel.origin.y=[controlView isFlipped]?NSMinY(frame)+top:NSMaxY(frame)-top-height;
    return bezel;
   }
   return NSZeroRect;
}

/* The frame NSButtonCell's control size adjustment turns into rect. */
-(NSRect)_frameAdjustingTo:(NSRect)rect inView:(NSView *)controlView {
   NSRect adjustment=[self getControlSizeAdjustment:[controlView isFlipped]];

   rect.origin.y-=adjustment.origin.y;
   rect.size.height+=adjustment.size.height;
   return rect;
}

/* The title: for a rounded bezel, centered in it; for a round rect one
   (tables), where the reference places it, centered in the whole cell
   frame in the view's own coordinates, whatever the bezel. */
-(void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)controlView {
   NSRect bezel=[self _referenceBezelRectForFrame:frame inView:controlView];

   if(!NSIsEmptyRect(bezel)){
    if([self bezelStyle]==NSRoundRectBezelStyle){
     /* NSButtonCell insets the adjusted frame by 2: undo both, so the
        title is centered in the frame itself. */
     NSRect adjustment=[self getControlSizeAdjustment:[controlView isFlipped]];

     frame.origin.y-=adjustment.origin.y+2;
     frame.size.height+=adjustment.size.height+4;
     /* Unflipped, the reference rounds the other way: a point higher. */
     if(![controlView isFlipped])
      frame.origin.y+=1;
    }
    else
     frame=[self _frameAdjustingTo:bezel inView:controlView];
   }
   [super drawInteriorWithFrame:frame inView:controlView];
}

-(void)drawBezelWithFrame:(NSRect)frame inView:(NSView *)controlView {

	[super drawBezelWithFrame: frame inView: controlView];

	/* A rounded bezel: the arrows on an accent-colored end of its face (the
	   face NSButtonCell draws: inset by 2, its height for the control size,
	   centered). */
	/* So is a pop-up made in code (no bezel style set: NSButtonCell draws
	   the push button face on its frame, as its control size adjusts it). */
	if( _arrowPosition != NSPopUpNoArrow && [self isBordered] &&
	    ([self bezelStyle] == NSRoundedBezelStyle || [self bezelStyle] == 0) )
	{
		NSRect face;

		if ([self bezelStyle] == NSRoundedBezelStyle) {
			CGFloat height = MIN(NSHeight(frame), 22 - [self controlSize] * 3);

			face = NSInsetRect(frame, 2, 0);
			face.origin.y = floor(NSMidY(frame) - height / 2);
			face.size.height = height;
		}
		else {
			NSRect adjustment = [self getControlSizeAdjustment:[controlView isFlipped]];

			face = frame;
			face.size.width -= adjustment.size.width;
			face.size.height -= adjustment.size.height;
			face.origin.x += adjustment.origin.x;
			face.origin.y += adjustment.origin.y;
		}
		[_NSGraphicsStyleForView(controlView) drawPopUpButtonArrowInFace:face pullsDown:_pullsDown enabled:[self isEnabled] accent:[self isEnabled] || [self _keepsAccentWhenDisabled]];
		return;
	}

	// Now draw the arrow
    if( _arrowPosition != NSPopUpNoArrow )
	{
		NSImage * arrowImage = ( _arrowPosition != NSPopUpNoArrow ) ? [self arrowImage] : NULL;
		
		if (arrowImage == NULL) return;
				
		NSRect arrowFrame = [self _arrowRectForRect:frame];
		[_NSGraphicsStyleForView(controlView) drawButtonImage:arrowImage inRect:arrowFrame enabled:YES mixed:YES];
	}
}

/* As wide as its widest item (a pull-down or one showing an item of its
   own, as that) with the bezel's
   margins and the room the arrow keeps: only the selected title's width
   cut the others short (TextMate's preferences showed "Plain ..."). */
-(NSSize)cellSize  {
   NSSize        result=[super cellSize];
   CGFloat       titleWidth=[[self attributedTitle] size].width;
   CGFloat       margins=MAX(0,result.width-titleWidth),widest=titleWidth;
   NSDictionary *attributes=[NSDictionary dictionaryWithObject:[self font] forKey:NSFontAttributeName];

   // A pull-down, or a button showing an item of its own, is as wide as that.
   if(!_pullsDown && (_usesItemFromMenu || objc_getAssociatedObject(self,&menuItemKey)==nil))
    for(NSMenuItem *item in [_menu itemArray]){
     CGFloat width;

     if([item isSeparatorItem] || [item isHidden])
      continue;
     width=[[item title] sizeWithAttributes:attributes].width;
     if([item image]!=nil)
      width+=[[item image] size].width+4;
     widest=MAX(widest,width);
    }
   result.width=ceil(widest+margins);
   if(_arrowPosition!=NSPopUpNoArrow && [self arrowImage]!=nil)
    result.width+=[[self arrowImage] size].width+4+5;

   switch([self controlSize]){
   
    case NSRegularControlSize:
     result.height=22;
     break;
			
    case NSSmallControlSize:
     result.height=19;
     break;
			
    case NSMiniControlSize:
     result.height=15;
     break;
   }

   return result;
}

/* A pull-down shows its first item's title, whatever is selected; its
   title set is that item's (as the reference's). */
-(NSString *)title {
   if(_pullsDown && [_menu numberOfItems]>0)
    return [[_menu itemAtIndex:0] title];
   return [super title];
}

-(NSAttributedString *)attributedTitle {
   if(_pullsDown && [_menu numberOfItems]>0){
    NSString *title=[[_menu itemAtIndex:0] title];

    if(![[super title] isEqualToString:title])
     [super setTitle:title];
   }
   return [super attributedTitle];
}

-(void)setTitle:(NSString *)title {
   
   if(_pullsDown){
    if([_menu numberOfItems]>0)
     [[_menu itemAtIndex:0] setTitle:title];
    [super setTitle:title];
   }
   else {
    NSMenuItem *item=[_menu itemWithTitle:title];
   
    if(item==nil)
        [self addItemWithTitle:title];

    [self selectItemWithTitle:title];
   }
}

// From Cocoa doc :
// This method has no effect.
// The image displayed in a pop up button is taken from the selected menu item (in the case of a pop up menu) or
// from the first menu item (in the case of a pull-down menu).
-(void)setImage:(NSImage *)image
{
    
}

-(NSImage *)image
{
    return [[self _displayedItem] image];
}


-(NSCellImagePosition)imagePosition
{
    // It seems Cocoa popup buttons never ignore the image - they are drawn at Left position if set to None
    NSCellImagePosition imagePosition = [super imagePosition];
    return imagePosition==NSNoImage?NSImageLeft:imagePosition;
}

-(NSInteger)tag {
   return [[self selectedItem] tag];
}

/* The menu opens as other menus do (NSMenu): a pop-up button's with its
   selected item over the button, a pull-down button's below it without
   its first item (the button's title); at least as wide as the button. */
-(BOOL)trackMouse:(NSEvent *)event inRect:(NSRect)cellFrame ofView:(NSView *)controlView untilMouseUp:(BOOL)flag {
    NSMenu *menu = _menu;
    if (_pullsDown && [_menu numberOfItems]) {
        // Don't display the first item for pullDowns controls
        menu = [[_menu copy] autorelease];
        [menu removeItemAtIndex:0];
    }

    NSRect frame = [controlView convertRect:cellFrame toView:nil];
    frame.origin = [[controlView window] convertBaseToScreen:frame.origin];
    NSMenuItem *positioned = nil;
    if (!_pullsDown && _selectedIndex >= 0 && _selectedIndex < [menu numberOfItems])
        positioned = [menu itemAtIndex:_selectedIndex];
    NSPoint at = _pullsDown ? NSMakePoint(NSMinX(frame), NSMinY(frame))
                            : NSMakePoint(NSMinX(frame), NSMaxY(frame));

    NSMenuItem *item = [menu _popUpAtScreenPoint:at positioning:positioned event:event
        startedOpen:NO minimumWidth:frame.size.width flips:NO perform:NO];
    NSInteger itemIndex = item ? [menu indexOfItem:item] : NSNotFound;

    if(itemIndex!=NSNotFound) {
        if (_pullsDown) {
            // remember that thing we did with the first menu item?
            itemIndex++;
        }
        // We can be embedded in controls other than a PopUpButton - so don't
        // assume selectItemAtIndex: is available
        if ([controlView respondsToSelector: @selector(selectItemAtIndex:)]) {
            [(id)controlView selectItemAtIndex:itemIndex];
        }
        _selectedIndex = itemIndex;
    }

   return itemIndex!=NSNotFound;
}

-(void)moveUp:sender {
   NSInteger index = [self indexOfSelectedItem];
    
   if (index > 0)
    [self selectItemAtIndex:index-1];
}

-(void)moveDown:sender {
   NSInteger index = [self indexOfSelectedItem];
    
   if (index < [self numberOfItems]-1)
    [self selectItemAtIndex:index+1];
}


/* That's the action the menu items are connected to in nibs */
- (void)_popUpItemAction:(id)sender
{
    NSUInteger itemIndex = [_menu indexOfItem: sender];
    if (itemIndex != NSNotFound) {
        [self selectItemAtIndex: itemIndex];
    }
    [NSApp sendAction: [self action] to: [self target] from: _controlView];
}

-(BOOL)usesItemFromMenu {
   return _usesItemFromMenu;
}

-(void)setUsesItemFromMenu:(BOOL)value {
   _usesItemFromMenu=value;
   [self synchronizeTitleAndSelectedItem];
}

@end

/* Minkar: the item shown when the cell does not use its menu's. */

@implementation NSPopUpButtonCell (MinkarMenuItem)
-(NSMenuItem *)menuItem {
   return objc_getAssociatedObject(self,&menuItemKey);
}
-(void)setMenuItem:(NSMenuItem *)item {
   objc_setAssociatedObject(self,&menuItemKey,item,OBJC_ASSOCIATION_RETAIN);
   [self synchronizeTitleAndSelectedItem];
}
@end

/* Minkar: a cell shown without a control of its own (Firefox opens its
   <select> menus so): the frame and view it is attached to, the menu
   popped up there, and whether choosing an item changes its state. */

static char attachedViewKey, attachedFrameKey, altersStateKey;

@implementation NSPopUpButtonCell (MinkarAttachedPopUp)

-(BOOL)altersStateOfSelectedItem {
   NSNumber *value=objc_getAssociatedObject(self,&altersStateKey);
   return value!=nil?[value boolValue]:YES;
}

/* Minkar's pop-up menus mark no item as chosen, so NO is how they are
   shown already; the setting is kept and reported. */
-(void)setAltersStateOfSelectedItem:(BOOL)flag {
   objc_setAssociatedObject(self,&altersStateKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}

-(void)attachPopUpWithFrame:(NSRect)frame inView:(NSView *)view {
   objc_setAssociatedObject(self,&attachedViewKey,view,OBJC_ASSOCIATION_ASSIGN);
   objc_setAssociatedObject(self,&attachedFrameKey,[NSValue valueWithRect:frame],OBJC_ASSOCIATION_RETAIN);
}

-(void)dismissPopUp {
   objc_setAssociatedObject(self,&attachedViewKey,nil,OBJC_ASSOCIATION_ASSIGN);
   objc_setAssociatedObject(self,&attachedFrameKey,nil,OBJC_ASSOCIATION_RETAIN);
}

/* The menu at the frame (under it pulled down, over it with the chosen
   item in place otherwise), until an item is chosen or it is dismissed;
   the chosen item's action is sent and, unless pulled down, it becomes the
   selected one. */
-(void)performClickWithFrame:(NSRect)frame inView:(NSView *)view {
   NSMenu *menu=_menu;

   if(view==nil || [view window]==nil || [menu numberOfItems]==0)
    return;
   if(_pullsDown){
    menu=[[_menu copy] autorelease];
    [menu removeItemAtIndex:0];
   }
   NSRect onScreen=[view convertRect:frame toView:nil];
   onScreen.origin=[[view window] convertBaseToScreen:onScreen.origin];
   NSMenuItem *positioned=nil;
   if(!_pullsDown && _selectedIndex>=0 && _selectedIndex<[menu numberOfItems])
    positioned=[menu itemAtIndex:_selectedIndex];
   NSPoint at=_pullsDown?NSMakePoint(NSMinX(onScreen),NSMinY(onScreen)):NSMakePoint(NSMinX(onScreen),NSMaxY(onScreen));

   NSMenuItem *item=[menu _popUpAtScreenPoint:at positioning:positioned event:[NSApp currentEvent]
      startedOpen:NO minimumWidth:onScreen.size.width flips:NO perform:YES];
   if(item!=nil && !_pullsDown){
    NSInteger index=[menu indexOfItem:item];
    if(index!=NSNotFound)
     [self selectItemAtIndex:index];
   }
   [self dismissPopUp];
}

@end

/* Minkar: a nib may bind the cell in place of its button (Sloth's access
   mode does): what is selected and what the menu holds are the button's
   bindings, and it is the button that follows them. */
@implementation NSPopUpButtonCell (MinkarBindings)

-(id)_controlForBinding:(NSString *)binding {
   NSView *control=[self controlView];

   if([control isKindOfClass:[NSPopUpButton class]] && [(NSPopUpButton *)control cell]==self &&
      ([binding hasPrefix:@"selected"] || [binding hasPrefix:@"content"]))
    return control;
   return nil;
}

-(void)bind:(NSString *)binding toObject:(id)object withKeyPath:(NSString *)keyPath options:(NSDictionary *)options {
   id control=[self _controlForBinding:binding];

   if(control!=nil)
    [control bind:binding toObject:object withKeyPath:keyPath options:options];
   else
    [super bind:binding toObject:object withKeyPath:keyPath options:options];
}

-(void)unbind:(NSString *)binding {
   id control=[self _controlForBinding:binding];

   if(control!=nil)
    [control unbind:binding];
   else
    [super unbind:binding];
}

-(NSDictionary *)infoForBinding:(NSString *)binding {
   id control=[self _controlForBinding:binding];

   return control!=nil?[control infoForBinding:binding]:[super infoForBinding:binding];
}

@end
