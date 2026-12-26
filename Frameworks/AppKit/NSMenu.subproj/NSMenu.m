/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSAccessibility.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSApplication.h>
#import "NSServices_private.h"
#import <AppKit/NSWindow.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSAppearance.h>
#import <objc/runtime.h>
#import <AppKit/NSShadow.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSColor.h>
#import <Foundation/NSAffineTransform.h>
#import <AppKit/NSAttributedString.h>
#import "NSMenuWindow.h"
#import "NSMenuView.h"
#import <CoreGraphics/CGDirectDisplay.h>
#import <Foundation/NSKeyedArchiver.h>

NSString *const NSMenuWillSendActionNotification = @"NSMenuWillSendActionNotification";
NSString *const NSMenuDidSendActionNotification = @"NSMenuDidSendActionNotification";
NSString *const NSMenuDidAddItemNotification = @"NSMenuDidAddItemNotification";
NSString *const NSMenuDidRemoveItemNotification = @"NSMenuDidRemoveItemNotification";
NSString *const NSMenuDidChangeItemNotification = @"NSMenuDidChangeItemNotification";
NSString *const NSMenuDidBeginTrackingNotification = @"NSMenuDidBeginTrackingNotification";
NSString *const NSMenuDidEndTrackingNotification = @"NSMenuDidEndTrackingNotification";

static void postItemNotification(NSMenu *menu, NSString *name, NSUInteger index) {
   NSDictionary *info=[NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:index]
                                                  forKey:@"NSMenuItemIndex"];

   [[NSNotificationCenter defaultCenter] postNotificationName:name object:menu userInfo:info];
}

extern const CGFloat kNSMenuCalloutArrowHeight;

/* Behind a callout: its shadow, following its outline (the window
   server's shadow is a rectangle around the whole window). */
BOOL _NSAppearancePushDark(BOOL dark);
void _NSAppearancePop(BOOL was);

@interface _NSMenuCalloutShadowView : NSView {
    NSMenuView *_menuView;
}
@end

@implementation _NSMenuCalloutShadowView
-initWithFrame:(NSRect)frame menuView:(NSMenuView *)menuView {
    if((self=[super initWithFrame:frame])!=nil)
        _menuView=menuView;
    return self;
}

-(void)drawRect:(NSRect)rect {
    NSBezierPath     *outline=[_menuView _calloutOutline];
    NSAffineTransform *place=[NSAffineTransform transform];
    NSRect            frame=[_menuView frame];
    NSShadow         *shadow=[[[NSShadow alloc] init] autorelease];

    /* The menu view is flipped: its outline turned over into this view. */
    [place translateXBy:NSMinX(frame) yBy:NSMaxY(frame)];
    [place scaleXBy:1 yBy:-1];
    [outline transformUsingAffineTransform:place];
    BOOL was=_NSAppearancePushDark([[[[_menuView menu] effectiveAppearance] name] rangeOfString:@"Dark"].location!=NSNotFound);
    [shadow setShadowColor:[NSColor colorWithCalibratedWhite:0 alpha:0.35]];
    [shadow setShadowBlurRadius:4];
    [shadow setShadowOffset:NSMakeSize(0,-1)];
    [NSGraphicsContext saveGraphicsState];
    [shadow set];
    /* In a transparency layer: the shadow is cast as the layer ends. */
    CGContextRef context=[[NSGraphicsContext currentContext] graphicsPort];
    CGContextBeginTransparencyLayer(context,NULL);
    [[[_menuView menu] _effectiveBackgroundColor] setFill];
    [outline fill];
    CGContextEndTransparencyLayer(context);
    [NSGraphicsContext restoreGraphicsState];
    _NSAppearancePop(was);
}
@end

/* Room around a callout for its shadow. */
static const CGFloat kCalloutShadowMargin = 12;

@interface NSApplication (NSMenuBarVisibility)
-(void)_menuBarVisibilityChanged;
@end

@interface NSMenuItem (MinkarValueBinding)
-(BOOL)_hasBoundValue;
-(void)_turnOverBoundValue;
@end

@implementation NSMenu

/* Opens the menu with its top left (or the given item's) at a point on
   the screen, kept on the screen: above the point when it does not fit
   below; when it does not fit on the right, to the point's left (a
   context menu, flips) or moved left just enough (the others); at least
   minimumWidth wide. Then tracks it and, with perform, sends the chosen
   item's action; the item chosen, or nil. */
-(BOOL)_hasItemsToShow {
   return [_itemArray count]>0 || [_delegate respondsToSelector:@selector(menuNeedsUpdate:)] ||
      _NSServicesMenuIsServicesMenu(self);
}

-(BOOL)_fillToOpen {
   /* The Services menu fills itself (NSServices.m). */
   _NSServicesMenuUpdate(self);
   if([_itemArray count]==0 && [_delegate respondsToSelector:@selector(menuNeedsUpdate:)])
    [_delegate menuNeedsUpdate:self];
   return [_itemArray count]>0;
}

-(NSMenuItem *)_popUpAtScreenPoint:(NSPoint)screenPoint positioning:(NSMenuItem *)positioned
    event:(NSEvent *)event startedOpen:(BOOL)startedOpen minimumWidth:(CGFloat)minimumWidth
    flips:(BOOL)flips perform:(BOOL)perform {
   /* An empty menu its delegate fills as it opens (menuNeedsUpdate:), as
      on the reference: asked before it is found empty. */
   if([_itemArray count]==0 && [_delegate respondsToSelector:@selector(menuNeedsUpdate:)])
    [_delegate menuNeedsUpdate:self];
   if([_itemArray count]==0)
    return nil;

   NSMenuWindow *menuWindow=[[NSMenuWindow alloc] initWithMenu:self];
   NSMenuView   *menuView=[menuWindow menuView];
   NSRect        frame=[menuWindow frame];
   NSScreen     *screen=[NSScreen mainScreen];

   if(frame.size.width<minimumWidth){
    frame.size.width=minimumWidth;
    [menuWindow setFrame:frame display:NO];
    [menuView setFrameSize:NSMakeSize(minimumWidth,[menuView frame].size.height)];
   }
   for(NSScreen *check in [NSScreen screens])
    if(NSPointInRect(screenPoint,[check frame]))
     screen=check;

   NSRect   visible=[screen visibleFrame];
   NSPoint  topLeft=screenPoint;
   NSUInteger index=positioned?[[menuView visibleItemArray] indexOfObjectIdenticalTo:positioned]:NSNotFound;

   if(frame.size.height>visible.size.height){
    /* Taller than the screen's room: as tall as the room, scrolled so the
       positioned item is at the point (as far as the scroll goes). */
    [menuView _fitToHeight:visible.size.height];
    frame=[menuWindow frame];
    topLeft.y=NSMaxY(visible);
    if(index!=NSNotFound)
     [menuView _setScrollOffset:[menuView _topOfItemAtIndex:index]-(NSMaxY(visible)-screenPoint.y)];
    if(!startedOpen && index==NSNotFound)
     topLeft.x+=1;
   }
   else {
    if(index!=NSNotFound)
     topLeft.y+=[menuView _topOfItemAtIndex:index];
    else if(!startedOpen){
     /* Just beside the pointer, not under it: no item is chosen until the
        pointer moves onto one. */
     topLeft.x+=1;
     topLeft.y-=1;
    }
    if(topLeft.y-frame.size.height<NSMinY(visible))
     topLeft.y=(index==NSNotFound)?screenPoint.y+frame.size.height:NSMinY(visible)+frame.size.height;
    if(topLeft.y>NSMaxY(visible))
     topLeft.y=NSMaxY(visible);
   }
   if(topLeft.x+frame.size.width>NSMaxX(visible))
    topLeft.x=MAX(NSMinX(visible),flips?screenPoint.x-frame.size.width:NSMaxX(visible)-frame.size.width);
   [menuWindow setFrameTopLeftPoint:topLeft];
   [menuWindow orderFront:nil];

   NSMenuItem *item=perform?[menuView _trackAndPerform:event selecting:index startedOpen:startedOpen]
                           :[menuView _trackMenus:event selecting:index startedOpen:startedOpen];

   [menuWindow close];
   return item;
}

/* A callout, as the reference's Dock menus: the menu centered over the
   point (the top middle of an icon), an arrow from its bottom edge down
   to it, kept on the screen (the arrow still at the point). The menu
   stays open until an item is chosen or it is left; the item, or nil. */


-(NSMenuItem *)_popUpAsCalloutPointingTo:(NSPoint)tip event:(NSEvent *)event {
   if([_itemArray count]==0 && [_delegate respondsToSelector:@selector(menuNeedsUpdate:)])
    [_delegate menuNeedsUpdate:self];
   if([_itemArray count]==0)
    return nil;

   NSMenuWindow *menuWindow=[[NSMenuWindow alloc] initWithMenu:self];
   NSMenuView   *menuView=[menuWindow menuView];
   NSRect        frame=[menuWindow frame];
   NSScreen     *screen=[NSScreen mainScreen];

   for(NSScreen *check in [NSScreen screens])
    if(NSPointInRect(tip,[check frame]))
     screen=check;

   NSRect visible=[screen frame];
   CGFloat margin=4;

   /* The callout (the menu and its arrow), then its window: as much
      again all round for the shadow it draws (none from the server). */
   frame.size.height+=kNSMenuCalloutArrowHeight;
   frame.origin.x=floor(tip.x-frame.size.width/2);
   frame.origin.x=MAX(NSMinX(visible)+margin,MIN(frame.origin.x,NSMaxX(visible)-margin-frame.size.width));
   frame.origin.y=tip.y;
   if(NSMaxY(frame)>NSMaxY([screen visibleFrame]))
    frame.origin.y=NSMaxY([screen visibleFrame])-frame.size.height;

   CGFloat m=kCalloutShadowMargin;
   NSRect  body=NSMakeRect(m,m,frame.size.width,frame.size.height);

   [menuView _setCalloutTipX:tip.x-frame.origin.x];
   [menuWindow setHasShadow:NO];
   [menuWindow setFrame:NSInsetRect(frame,-m,-m) display:NO];
   [menuView setFrame:body];
   _NSMenuCalloutShadowView *shadow=[[_NSMenuCalloutShadowView alloc]
       initWithFrame:[[menuWindow contentView] bounds] menuView:menuView];
   [[menuWindow contentView] addSubview:shadow positioned:NSWindowBelow relativeTo:menuView];
   [shadow release];
   /* Drawn at its new size before it shows (made taller for the arrow). */
   [menuWindow display];
   [menuWindow orderFront:nil];

   NSMenuItem *item=[menuView _trackAndPerform:event selecting:NSNotFound startedOpen:NO];

   [menuWindow close];
   return item;
}

/* The view hears of it before the menu opens and after it closes, as on
   the reference (a view may change the menu then). */
/* Whether the app's menu bar shows while it is in front: hidden, it is
   neither seen nor chosen from, as with the presentation options that
   hide it. */
static BOOL menuBarHidden;

+(BOOL)menuBarVisible {
   return !menuBarHidden;
}

+(void)setMenuBarVisible:(BOOL)visible {
   if(menuBarHidden==!visible)
    return;
   menuBarHidden=!visible;
   [NSApp _menuBarVisibilityChanged];
}

+(void)popUpContextMenu:(NSMenu *)menu withEvent:(NSEvent *)event forView:(NSView *)view {
   NSWindow *window=[event window]?[event window]:[view window];

   [view willOpenMenu:menu withEvent:event];
   [menu _popUpAtScreenPoint:[window convertBaseToScreen:[event locationInWindow]] positioning:nil
       event:event startedOpen:NO minimumWidth:0 flips:YES perform:YES];
   [view didCloseMenu:menu withEvent:nil];
}

+(void)popUpContextMenu:(NSMenu *)menu withEvent:(NSEvent *)event forView:(NSView *)view withFont:(NSFont *)font {
   [self popUpContextMenu:menu withEvent:event forView:view];
}

/* The item (if any) is placed at the location, in the view's coordinates
   (the screen's with no view), and selected; the menu stays open until
   an item is chosen or it is left. YES when an item was chosen. */
-(BOOL)popUpMenuPositioningItem:(NSMenuItem *)item atLocation:(NSPoint)location inView:(NSView *)view {
   NSPoint screenPoint=location;

   if(view!=nil)
    screenPoint=[[view window] convertBaseToScreen:[view convertPoint:location toView:nil]];
   return [self _popUpAtScreenPoint:screenPoint positioning:item event:[NSApp currentEvent]
       startedOpen:YES minimumWidth:0 flips:NO perform:YES]!=nil;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   [coder encodeObject:_title forKey:@"NSTitle"];
   [coder encodeObject:_name forKey:@"NSName"];
   [coder encodeObject:_itemArray forKey:@"NSMenuItems"];
   [coder encodeBool:!_autoenablesItems forKey:@"NSNoAutoenable"];
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    
    _supermenu=[keyed decodeObjectForKey:@"NSMenu"];
    _title=[[keyed decodeObjectForKey:@"NSTitle"] copy];
    _name=[[keyed decodeObjectForKey:@"NSName"] copy];
    
    _itemArray=[[NSMutableArray alloc] initWithArray:[keyed decodeObjectForKey:@"NSMenuItems"]];
    /* Each item knows its menu (item.menu), as when added by code. */
    for(NSMenuItem *item in _itemArray)
     [item performSelector:@selector(_setMenu:) withObject:self];
    _autoenablesItems=![keyed decodeBoolForKey:@"NSNoAutoenable"];    
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class], [coder class]];
   }
   return self;
}

-initWithTitle:(NSString *)title {
   _title=[title copy];
   _itemArray=[NSMutableArray new];
   _autoenablesItems=YES;
   return self;
}

-init {
   return [self initWithTitle:@""];
}

-initApplicationMenu:(NSString*)appName {
   [self init];
   NSString   *format = [[NSBundle bundleForClass:[NSMenu class]] localizedStringForKey:@"Quit %@" value:@"Quit %@" table:nil];
   NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:format, appName] action:@selector(terminate:) keyEquivalent:@"q"];
   [self addItem: quitItem];
   [quitItem release];
   [self setValue:@"NSAppleMenu" forKey:@"name"];
   return self;
}

-(void)dealloc {
   [_title release];
   [_name release];
   [_itemArray makeObjectsPerformSelector:@selector(_setMenu:) withObject:nil];
   [_itemArray release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
	NSMenu *copy=NSCopyObject(self, 0, zone);
	
	copy->_title=[_title copyWithZone:zone];
	copy->_name=[_name copyWithZone:zone];
	copy->_itemArray = [[NSMutableArray alloc] init];
	for (NSMenuItem *item in _itemArray) {
		[copy addItem: [[item copyWithZone:zone] autorelease]];
    }
	
	return copy;
}

-(NSMenu *)supermenu {
   return _supermenu;
}

extern CGFloat _NSMenuBarHeightForDisplay(CGDirectDisplayID display);

-(CGFloat)menuBarHeight {
   if(self!=[NSApp mainMenu])
      return 0;
   return _NSMenuBarHeightForDisplay(CGMainDisplayID());
}

-(NSString *)title {
   return _title;
}

-(NSInteger)numberOfItems {
   return [_itemArray count];
}

-(NSArray *)itemArray {
   /* A copy, as the reference gives it: callers change the list while
      going through it (Transmission takes items out of a menu so). */
   return [[_itemArray copy] autorelease];
}

-(void)_setItemArray:itemArray {
	if(_itemArray!=itemArray)
	{
		[_itemArray release];
		_itemArray=[itemArray retain];
	}
}

-(BOOL)autoenablesItems {
   return _autoenablesItems;
}

-(NSMenuItem *)itemAtIndex:(NSInteger)index {
   return [_itemArray objectAtIndex:index];
}

-(NSMenuItem *)itemWithTag:(NSInteger)tag {
    int i,count=[_itemArray count];

    for(i=0;i<count;i++){
        NSMenuItem *item=[_itemArray objectAtIndex:i];

        if ([item tag] == tag)
            return item;
    }

    return nil;
}

-(NSMenuItem *)itemWithTitle:(NSString *)title {
   int i,count=[_itemArray count];

   for(i=0;i<count;i++){
    NSMenuItem *item=[_itemArray objectAtIndex:i];

    if([[item title] isEqualToString:title])
     return item;
   }

   return nil;
}

-(NSInteger)indexOfItem:(NSMenuItem *)item {
    return [_itemArray indexOfObjectIdenticalTo:item];
}

-(NSInteger)indexOfItemWithTag:(NSInteger)tag {
    int i,count=[_itemArray count];

    for (i=0; i<count; ++i)
        if ([[_itemArray objectAtIndex:i] tag] == tag)
            return i;

    return -1;
}

-(NSInteger)indexOfItemWithTitle:(NSString *)title {
    int i,count=[_itemArray count];

    for (i=0;i<count;i++)
        if ([[[_itemArray objectAtIndex:i] title] isEqualToString:title])
            return i;

    return -1;
}

-(NSInteger)indexOfItemWithRepresentedObject:object {
   int i,count=[_itemArray count];
   
   for(i=0;i<count;i++)
    if([[(NSMenuItem *)[_itemArray objectAtIndex:i] representedObject] isEqual:object])
     return i;

   return -1;
}

// needed this for NSApplication windowsMenu stuff, so i did 'em all..
-(NSInteger)indexOfItemWithTarget:(id)target andAction:(SEL)action {
    int i,count=[_itemArray count];

    for (i=0; i<count; ++i) {
        NSMenuItem *item = [_itemArray objectAtIndex:i];

        if ([item target] == target) {
            if (action == NULL)
                return i;
            else if ([item action] == action)
                return i;
        }
    }

    return -1;
}

-(NSInteger)indexOfItemWithSubmenu:(NSMenu *)submenu {
    int i, count=[_itemArray count];

    for (i = 0; i < count; ++i) 
        if ([[_itemArray objectAtIndex:i] submenu] == submenu)
            return i;

    return -1;
}

-(void)setSupermenu:(NSMenu *)value {
   _supermenu=value;
}

-(void)setTitle:(NSString *)title {
   title=[title copy];
   [_title release];
   _title=title;
}

-(void)setAutoenablesItems:(BOOL)flag {
   _autoenablesItems=flag;
}

-(void)addItem:(NSMenuItem *)item {
   [item performSelector:@selector(_setMenu:) withObject:self];
   [_itemArray addObject:item];
   postItemNotification(self,NSMenuDidAddItemNotification,[_itemArray count]-1);
}

-(NSMenuItem *)addItemWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)keyEquivalent {
   NSMenuItem *item=[[[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:keyEquivalent] autorelease];

   [self addItem:item];

   return item;
}

/* The menu's items, replaced as a whole (API 10.14): each item that leaves
   the menu and each that enters it is removed and added as by removeItem:
   and addItem:, with their notifications. */
-(void)setItemArray:(NSArray<NSMenuItem *> *)items {
   NSArray *keep=[[items copy] autorelease];

   [self removeAllItems];
   for(NSMenuItem *item in keep)
    [self addItem:item];
}

-(void)removeAllItems {
   while([_itemArray count]>0)
    [self removeItem:[_itemArray lastObject]];
}

-(void)removeItem:(NSMenuItem *)item {
   NSUInteger index=[_itemArray indexOfObjectIdenticalTo:item];

   if(index==NSNotFound)
    return;
   [item retain];
   [item performSelector:@selector(_setMenu:) withObject:nil];
   [_itemArray removeObjectAtIndex:index];
   postItemNotification(self,NSMenuDidRemoveItemNotification,index);
   [item release];
}

-(void)removeItemAtIndex:(NSInteger)index {
   [self removeItem:[_itemArray objectAtIndex:index]];
}

-(void)insertItem:(NSMenuItem *)item atIndex:(NSInteger)index {
   [item performSelector:@selector(_setMenu:) withObject:self];
   [_itemArray insertObject:item atIndex:index];
   postItemNotification(self,NSMenuDidAddItemNotification,index);
}

-(NSMenuItem *)insertItemWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)keyEquivalent atIndex:(NSInteger)index {
   NSMenuItem *item=[[[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:keyEquivalent] autorelease];

   [self insertItem:item atIndex:index];

   return item;
}

-(void)setSubmenu:(NSMenu *)submenu forItem:(NSMenuItem *)item {
   [item setSubmenu:submenu];
}

BOOL itemIsEnabled(NSMenuItem *item) {
    /* An item bound to a value is chosen to turn it over: it needs no
       action. */
    BOOL enabled=[item action]==NULL && [item _hasBoundValue];
    
    if([item action]!=NULL){
        id target=[item target];
        
        target=[NSApp targetForAction:[item action] to:[item target] from:nil];
        
        if ((target == nil) || ![target respondsToSelector:[item action]]) {
            enabled = NO;
        } else if ([target respondsToSelector:@selector(validateMenuItem:)]) {
            enabled = [target validateMenuItem:item];
        } else if ([target respondsToSelector:@selector(validateUserInterfaceItem:)]) { // New validation scheme
            enabled = (BOOL)[target validateUserInterfaceItem:item];
        } else {
            enabled = YES;
        }
    } 

    return enabled;
}

-(void)update {
    _NSServicesMenuUpdate(self);
    if ([_delegate respondsToSelector:@selector(menuNeedsUpdate:)]) {
        [_delegate menuNeedsUpdate:self];
    }

    int i,count=[_itemArray count];
    
    for(i=0;i<count;i++){
        NSMenuItem *item=[_itemArray objectAtIndex:i];
        
        if(_autoenablesItems){
            BOOL enabled = itemIsEnabled(item) ? YES : NO;
            BOOL currentlyEnabled = [item isEnabled] ? YES : NO;
            
            if(enabled!=currentlyEnabled && ![item _binderForBinding:@"enabled" create:NO]){
                [item setEnabled:enabled]; // posts the change
            }
        }
    }
    /* Not the submenus: each is updated as it opens, or before its key
       equivalents are looked at. */
}

-(void)itemChanged:(NSMenuItem *)item {
   NSUInteger index=[_itemArray indexOfObjectIdenticalTo:item];

   if(index!=NSNotFound)
    postItemNotification(self,NSMenuDidChangeItemNotification,index);
}

/* Whether an item's key equivalent is this key event: the same key
   (charactersIgnoringModifiers, which keeps Shift's effect) and the same
   Control, Option, Shift and Command. An uppercase letter as the key
   equivalent implies Shift. */
static BOOL itemMatchesKeyEvent(NSMenuItem *item, NSString *characters, NSString *typed, NSUInteger modifiers) {
    NSString  *key=[item keyEquivalent];
    NSUInteger relevant=NSControlKeyMask|NSAlternateKeyMask|NSShiftKeyMask|NSCommandKeyMask;
    NSUInteger itemModifiers=[item keyEquivalentModifierMask]&relevant;

    if([key length]==0 || [item isHidden])
        return NO;
    /* Backspace (\b) as a key equivalent is the Delete key, which types
       DEL (0x7F), as on the reference platform. */
    if([key length]==1 && [key characterAtIndex:0]==NSBackspaceCharacter)
        key=[NSString stringWithFormat:@"%C",(unichar)NSDeleteCharacter];
    if(![key isEqualToString:[key lowercaseString]])
        itemModifiers|=NSShiftKeyMask;
    modifiers&=relevant;
    /* A function key (F1, arrows, Home...) with exactly its modifiers, as
       on the reference: Shift-F8 is not F8. */
    if([key length]==1 && [key characterAtIndex:0]>=0xF700 && [key characterAtIndex:0]<=0xF8FF)
        return [key isEqualToString:characters] && modifiers==itemModifiers;
    /* A symbol (no upper and lower case: ?, +, :) is what Shift typed:
       Shift is not one of its modifiers. */
    if([key isEqualToString:characters] || [key isEqualToString:typed])
        if([[key lowercaseString] isEqualToString:[key uppercaseString]])
            return (modifiers&~NSShiftKeyMask)==(itemModifiers&~NSShiftKeyMask);
    if([[key lowercaseString] isEqualToString:[characters lowercaseString]])
        return modifiers==itemModifiers;
    /* A key Shift makes (such as ? on most layouts) matches as typed: the
       event's characters, when charactersIgnoringModifiers left Shift out. */
    if([key isEqualToString:characters] || [key isEqualToString:typed])
        return (modifiers&~NSShiftKeyMask)==(itemModifiers&~NSShiftKeyMask);
    return NO;
}

-(BOOL)performKeyEquivalent:(NSEvent *)event {
    int       i,count;
    NSString *characters=[event charactersIgnoringModifiers];
    NSUInteger modifiers=[event modifierFlags];

    /* The delegate may answer for the menu without its items being
       brought up to date. */
    if([_delegate respondsToSelector:@selector(menuHasKeyEquivalent:forEvent:target:action:)]){
        id  target=nil;
        SEL action=NULL;

        if(![_delegate menuHasKeyEquivalent:self forEvent:event target:&target action:&action])
            return NO;
        if(action!=NULL)
            return [NSApp sendAction:action to:target from:self];
    }

    if (_autoenablesItems)
        [self update];

    count=[_itemArray count];
    for(i=0;i<count;i++){
        NSMenuItem *item=[_itemArray objectAtIndex:i];

        if(itemMatchesKeyEvent(item,characters,[event characters],modifiers)){
            /* This *must* accurately reflect menu validation when ignoring or processing
                key equivalents. Relying on update to keep isEnabled in the proper state is
                unfortunately too tenuous.
             */
            BOOL enabled=_autoenablesItems?itemIsEnabled(item):[item isEnabled];

            if(enabled)
                return [self _sendActionOfItem:item];
            return NO;
        }

        if([[item submenu] performKeyEquivalent:event])
            return YES;
    }

    return NO;
}

/* What choosing an item does: its bound value turned over, its action. */
-(BOOL)_performItem:(NSMenuItem *)item {
    BOOL bound=[item _hasBoundValue];

    [item _turnOverBoundValue];
    if([item action]==NULL)
        return bound;
    return [NSApp sendAction:[item action] to:[item target] from:item] || bound;
}

/* An item's action, between NSMenuWillSendActionNotification and
   NSMenuDidSendActionNotification (MenuItem in their user info). */
-(BOOL)_sendActionOfItem:(NSMenuItem *)item {
    NSNotificationCenter *center=[NSNotificationCenter defaultCenter];
    NSDictionary         *info=[NSDictionary dictionaryWithObject:item forKey:@"MenuItem"];
    BOOL                  result;

    [center postNotificationName:NSMenuWillSendActionNotification object:self userInfo:info];
    result=[self _performItem:item];
    [center postNotificationName:NSMenuDidSendActionNotification object:self userInfo:info];
    return result;
}

-(BOOL)performClickEquivalent:(NSMenuItem *)item {
    if(_autoenablesItems)
        [self update];

    if(itemIsEnabled(item))
        return [self _performItem:item];

    return NO;
}


- (void)setDelegate:(id <NSMenuDelegate>)object
{
	_delegate = object;
}

- (id<NSMenuDelegate>)delegate
{
	return _delegate;
}

-(NSString *)_name {
   return _name;
}

/* A menu made in code named as a nib's special menus are
   (_NSRecentDocumentsMenu, _NSWindowsMenu...), as the reference
   platform's private call does. */
-(void)_setMenuName:(NSString *)name {
   [_name autorelease];
   _name=[name copy];
}

-(NSMenu *)_menuWithName:(NSString *)name {
   if([_name isEqual:name])
    return self;
   else {
    int i,count=[_itemArray count];
    
    for(i=0;i<count;i++){
     NSMenu *check=[[[_itemArray objectAtIndex:i] submenu] _menuWithName:name];
     
     if(check!=nil)
      return check;
    }
   }   
   
   return nil;
}

-(int)DBusItemID {
    return _DBusItemID;
}

-(void)setDBusItemID:(int)itemID {
    _DBusItemID=itemID;
}



/* A menu tracking (its own loop, waiting for events) is ended as by
   Escape: an event wakes the loop, which takes it as cancelled. Nothing
   when no menu tracks. */
extern NSInteger _NSMenuTrackingDepth;

-(void)cancelTracking {
   if(_NSMenuTrackingDepth<=0)
    return;
   [NSApp postEvent:[NSEvent otherEventWithType:NSAppKitDefined location:NSZeroPoint modifierFlags:0 timestamp:0
       windowNumber:0 context:nil subtype:0x4d43 data1:0 data2:0] atStart:YES];
}

-(void)cancelTrackingWithoutAnimation {
   [self cancelTracking];
}

-(void)performActionForItemAtIndex:(NSInteger)index {
   NSMenuItem *item=[self itemAtIndex:index];

   if(item!=nil && [item isEnabled])
    [self _performItem:item];
}

/* The action of items with a submenu: opening it is the menu's. */
-(void)submenuAction:(id)sender {
}

@end

static char appearanceKey;

@implementation NSMenu (MinkarSelectedItems)

-(NSArray *)selectedItems {
   NSMutableArray *result=[NSMutableArray array];

   for(NSMenuItem *item in [self itemArray])
    if([item state]==NSControlStateValueOn)
     [result addObject:item];
   return result;
}

-(void)setSelectedItems:(NSArray *)items {
   for(NSMenuItem *item in [self itemArray])
    [item setState:[items containsObject:item]?NSControlStateValueOn:NSControlStateValueOff];
}

@end

@implementation NSMenu (NSMenuAppearance)

-(NSAppearance *)appearance {
   return objc_getAssociatedObject(self,&appearanceKey);
}

-(void)setAppearance:(NSAppearance *)appearance {
   objc_setAssociatedObject(self,&appearanceKey,appearance,OBJC_ASSOCIATION_RETAIN);
}

-(NSAppearance *)effectiveAppearance {
   for(NSMenu *menu=self;menu!=nil;menu=[menu supermenu])
    if([menu appearance]!=nil)
     return [menu appearance];
   return [NSApp effectiveAppearance];
}

/* Minkar: a menu's own surface and edge colors (the Dock's, as the name
   over its icons), its submenus' too; nil for the appearance's. */
static char backgroundColorKey,frameColorKey;

-(void)_setBackgroundColor:(NSColor *)color frameColor:(NSColor *)frame {
   objc_setAssociatedObject(self,&backgroundColorKey,color,OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(self,&frameColorKey,frame,OBJC_ASSOCIATION_RETAIN);
}

-(NSColor *)_effectiveBackgroundColor {
   for(NSMenu *menu=self;menu!=nil;menu=[menu supermenu]){
    NSColor *color=objc_getAssociatedObject(menu,&backgroundColorKey);
    if(color!=nil)
     return color;
   }
   return [NSColor menuBackgroundColor];
}

-(NSColor *)_effectiveFrameColor {
   for(NSMenu *menu=self;menu!=nil;menu=[menu supermenu]){
    NSColor *color=objc_getAssociatedObject(menu,&frameColorKey);
    if(color!=nil)
     return color;
   }
   return [NSColor windowFrameColor];
}

@end

/* Minkar: font, highlighted item, properties to update, size (kept
   beside the menu; the menu bar and menu windows draw with their own). */
#import <objc/runtime.h>
static char fontKey, minimumWidthKey, stateColumnKey, contextPlugInsKey, layoutDirectionKey;

@implementation NSMenu (MinkarMenuExtras)

-(NSFont *)font {
   NSFont *font=objc_getAssociatedObject(self,&fontKey);
   return font?font:[NSFont menuFontOfSize:0];
}

-(void)setFont:(NSFont *)font {
   objc_setAssociatedObject(self,&fontKey,font,OBJC_ASSOCIATION_RETAIN);
}

-(NSMenuItem *)highlightedItem {
   return nil;
}

-(NSMenuProperties)propertiesToUpdate {
   return NSMenuPropertyItemTitle|NSMenuPropertyItemAttributedTitle|NSMenuPropertyItemKeyEquivalent|
      NSMenuPropertyItemImage|NSMenuPropertyItemEnabled|NSMenuPropertyItemAccessibilityDescription;
}

-(NSSize)size {
   NSFont  *font=[self font];
   CGFloat  width=[self minimumWidth],height=0;

   for(NSMenuItem *item in [self itemArray]){
    if([item isHidden])
     continue;
    height+=[item isSeparatorItem]?12:[font defaultLineHeightForFont]+4;
    width=MAX(width,[[item title] sizeWithAttributes:[NSDictionary dictionaryWithObject:font forKey:NSFontAttributeName]].width+60);
   }
   return NSMakeSize(width,height+8);
}

-(CGFloat)minimumWidth {
   return [objc_getAssociatedObject(self,&minimumWidthKey) doubleValue];
}

-(void)setMinimumWidth:(CGFloat)width {
   objc_setAssociatedObject(self,&minimumWidthKey,[NSNumber numberWithDouble:width],OBJC_ASSOCIATION_RETAIN);
}

-(BOOL)showsStateColumn {
   NSNumber *value=objc_getAssociatedObject(self,&stateColumnKey);
   return value?[value boolValue]:YES;
}

-(void)setShowsStateColumn:(BOOL)flag {
   objc_setAssociatedObject(self,&stateColumnKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}

/* Whether a context menu may show the items of contextual menu plug-ins
   (API 10.6); Minkar loads none, so the setting changes no menu. */
-(BOOL)allowsContextMenuPlugIns {
   NSNumber *value=objc_getAssociatedObject(self,&contextPlugInsKey);
   return value?[value boolValue]:YES;
}

-(void)setAllowsContextMenuPlugIns:(BOOL)flag {
   objc_setAssociatedObject(self,&contextPlugInsKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}

/* The menu's reading direction (API 10.11): the application's unless set. */
-(NSUserInterfaceLayoutDirection)userInterfaceLayoutDirection {
   NSNumber *value=objc_getAssociatedObject(self,&layoutDirectionKey);

   if(value!=nil)
    return [value integerValue];
   return (NSApp!=nil)?[NSApp userInterfaceLayoutDirection]:NSUserInterfaceLayoutDirectionLeftToRight;
}

-(void)setUserInterfaceLayoutDirection:(NSUserInterfaceLayoutDirection)direction {
   objc_setAssociatedObject(self,&layoutDirectionKey,[NSNumber numberWithInteger:direction],OBJC_ASSOCIATION_RETAIN);
}

@end

/* Accessibility (MB2): the main menu is the AXMenuBar, any other an AXMenu;
   their visible items are their children. */
@implementation NSMenu (NSMenuAccessibility)

-(BOOL)isAccessibilityElement {
   return YES;
}

-(NSString *)accessibilityRole {
   NSString *own=[super accessibilityRole];
   return own!=nil?own:(self==[NSApp mainMenu]?NSAccessibilityMenuBarRole:NSAccessibilityMenuRole);
}

-(NSString *)accessibilityTitle {
   NSString *own=[super accessibilityTitle];
   return own!=nil?own:[self title];
}

-(NSArray *)accessibilityChildren {
   NSArray        *own=[super accessibilityChildren];
   NSMutableArray *items;

   if(own!=nil)
    return own;
   items=[NSMutableArray array];
   for(NSMenuItem *item in [self itemArray])
    if(![item isHidden] && ![item isSeparatorItem])
     [items addObject:item];
   return items;
}

-(id)accessibilityParent {
   id own=[super accessibilityParent];
   if(own!=nil)
    return own;
   for(NSMenuItem *item in [[self supermenu] itemArray])
    if([item submenu]==self)
     return item;
   return nil;
}

@end
