/* Copyright (c) 2006-2009 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <sys/param.h>
#import <AppKit/NSToolbarItem.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSToolbar.h>
#import <AppKit/NSToolbarItemView.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSDocument.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSStringDrawer.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSGraphicsStyle.h>

NSString * const NSToolbarCustomizeToolbarItemIdentifier=@"NSToolbarCustomizeToolbarItem";
NSString * const NSToolbarFlexibleSpaceItemIdentifier=@"NSToolbarFlexibleSpaceItem";
NSString * const NSToolbarPrintItemIdentifier=@"NSToolbarPrintItem";
NSString * const NSToolbarSeparatorItemIdentifier=@"NSToolbarSeparatorItem";
NSString * const NSToolbarShowColorsItemIdentifier=@"NSToolbarShowColorsItem";
NSString * const NSToolbarShowFontsItemIdentifier=@"NSToolbarShowFontsItem";
NSString * const NSToolbarSpaceItemIdentifier=@"NSToolbarSpaceItem";

/* The room left and right of a title shown in an item's place. */
static const CGFloat kTitleInset=8;

extern NSSize _NSToolbarSizeRegular;
extern NSSize _NSToolbarSizeSmall;
extern NSSize _NSToolbarIconSizeRegular;
extern NSSize _NSToolbarIconSizeSmall;

@interface NSToolbar(private)
-(NSView *)_view;
-(void)itemSizeDidChange;
-(NSDictionary *)_labelAttributes;
-(NSDictionary *)_labelAttributesForSizeMode:(NSToolbarSizeMode)sizeMode;
@end

@interface NSToolbar (NSToolbarItemSize)
-(void)itemSizeDidChange;
@end

@implementation NSToolbarItem

extern NSSize _NSToolbarIconSizeRegular;
extern NSSize _NSToolbarIconSizeSmall;

-(void)_configureAsStandardItemIfNeeded {
   if ([_itemIdentifier isEqualToString:NSToolbarSeparatorItemIdentifier]){
    NSSize size;

    [self setLabel:@""];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Separator", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Describes a toolbar separator item")];
    [self setEnabled:NO];

    size = [self minSize];
    size.width = floor(size.width/2);
    [self setMinSize:size];
    size = [self maxSize];
    size.width = floor(size.width/2);
    [self setMaxSize:size];

   }
   else if ([_itemIdentifier isEqualToString:NSToolbarSpaceItemIdentifier]){
    NSSize size;

    [self setLabel:@""];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Space", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Describes a toolbar space item")];
    [self setEnabled:NO];

    size = [self minSize];
    size.width /= 2;
    [self setMinSize:size];
    size = [self maxSize];
    size.width /= 2;
    [self setMaxSize:size];

   }
   else if ([_itemIdentifier isEqualToString:NSToolbarFlexibleSpaceItemIdentifier]){
    NSSize size;

    [self setLabel:@""];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Flexible Space", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Describes a toolbar flexible space item")];
    [self setEnabled:NO];

    size = [self minSize];
    size.width /= 2;
    [self setMinSize:size];
    [self setMaxSize:NSMakeSize(-1, [self maxSize].height)];


   }
   else if ([_itemIdentifier isEqualToString:NSToolbarShowColorsItemIdentifier]){
    [self setLabel: NSLocalizedStringFromTableInBundle(@"Colors", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a color picker")];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Show Colors", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a color picker")];
    [self setTarget:[NSApplication sharedApplication]];
    [self setAction:@selector(orderFrontColorPanel:)];
    [self setImage:[NSImage imageNamed:NSToolbarShowColorsItemIdentifier]];
    [self setToolTip: NSLocalizedStringFromTableInBundle(@"Show the Colors panel.", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a color picker")];
   }
   else if ([_itemIdentifier isEqualToString:NSToolbarShowFontsItemIdentifier]){
    [self setLabel: NSLocalizedStringFromTableInBundle(@"Fonts", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a font picker")];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Show Fonts", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a font picker")];
    [self setTarget:[NSFontManager sharedFontManager]];
    [self setAction:@selector(orderFrontFontPanel:)];
    [self setImage:[NSImage imageNamed:NSToolbarShowFontsItemIdentifier]];
    [self setToolTip: NSLocalizedStringFromTableInBundle(@"Show the Fonts panel.", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a font picker")];
   }
   else if ([_itemIdentifier isEqualToString:NSToolbarCustomizeToolbarItemIdentifier]){
    [self setLabel: NSLocalizedStringFromTableInBundle(@"Customize", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a toolbar customization dialog")];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Customize", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a toolbar customization dialog")];
    [self setTarget:nil];
    [self setAction:@selector(runToolbarCustomizationPalette:)];
    [self setImage:[NSImage imageNamed:NSToolbarCustomizeToolbarItemIdentifier]];
    [self setToolTip: NSLocalizedStringFromTableInBundle(@"Customize this toolbar.", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"Reveals a toolbar customization dialog")];
   }
   else if ([_itemIdentifier isEqualToString:NSToolbarPrintItemIdentifier]){
    [self setLabel: NSLocalizedStringFromTableInBundle(@"Print", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"")];
    [self setPaletteLabel: NSLocalizedStringFromTableInBundle(@"Print Document", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"")];
    [self setTarget:nil];
    [self setAction:@selector(printDocument:)];
    [self setImage:[NSImage imageNamed:NSToolbarPrintItemIdentifier]];
    [self setToolTip: NSLocalizedStringFromTableInBundle(@"Print this document.", nil, [NSBundle bundleForClass: [NSToolbarItem class]], @"")];
   }
}

-initWithItemIdentifier:(NSString *)identifier {
   _itemIdentifier=[identifier retain];
   _toolbar=nil;
   _enclosingView=[[NSToolbarItemView alloc] init];
   [_enclosingView setToolbarItem:self];
   _image=nil;
   _label=@"";
   _paletteLabel=@"";
   _target=nil;
   _action=NULL;
   _menuFormRepresentation=nil;
   _view=nil;
   _minSize=NSZeroSize;
   _maxSize=NSZeroSize;
   _visibilityPriority=NSToolbarItemVisibilityPriorityStandard;
   _autovalidates=NO;
   _isEnabled=YES;
   [self _configureAsStandardItemIfNeeded];

   return self;
}

-(void)dealloc {
   [_itemIdentifier release];
   _toolbar=nil;
   [_image release];
   [_label release];
   [_paletteLabel release];
   [_menuFormRepresentation release];
   [_view release];
   [_title release];
   [_toolTip release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
// FIXME: copying views, ugh
   NSToolbarItem *copy=NSCopyObject(self, 0, zone);

   copy->_itemIdentifier=[_itemIdentifier copy];
   copy->_toolbar=nil;
   copy->_image=[_image copy];
   copy->_label=[_label copy];
   copy->_paletteLabel=[_paletteLabel copy];
   copy->_menuFormRepresentation=[_menuFormRepresentation copy];
   copy->_view=[_view copy];
   copy->_title=[_title copy];
   copy->_toolTip=[_toolTip copy];

   return copy;
}

-(NSView *)_enclosingView {
   return _enclosingView;
}

-(void)_setToolbar:(NSToolbar *)toolbar {
   _toolbar = toolbar;
}

-(NSString *)itemIdentifier {
   return _itemIdentifier;
}

-(NSToolbar *)toolbar {
   return _toolbar;
}

-(NSString *)label {
   return _label;
}

-(NSString *)paletteLabel {
   return _paletteLabel;
}

// By default, this method returns a singleton menu item with item label as the title.  For standard items, the target, action is set.
- (NSMenuItem *)menuFormRepresentation
{
    // FIX should update standard item for action/target/label changes?
    if (_menuFormRepresentation == nil && [self label] != nil) {
        _menuFormRepresentation = [[NSMenuItem alloc] initWithTitle:[self label] action:[self action] keyEquivalent:@""];
        [_menuFormRepresentation setImage:[self image]];
        [_menuFormRepresentation setTarget:[self target]];
        [_menuFormRepresentation setRepresentedObject:self];
    }

    return _menuFormRepresentation;
}

-(NSView *)view {
   return _view;
}

/* A view given without a size: what it measures now (its image or title
   may have been set since), its frame made that size. */
-(NSSize)_measuredViewSize {
   NSSize size=[_view fittingSize];

   if((size.width<=0 || size.height<=0) && [_view respondsToSelector:@selector(sizeToFit)]){
    [(id)_view sizeToFit];
    size=[_view frame].size;
   }
   return size;
}

-(NSSize)minSize {
   if(_measuresView && _view!=nil)
    return [self _measuredViewSize];
   return _minSize;
}

-(NSSize)maxSize {
   if(_measuresView && _view!=nil)
    return [self _measuredViewSize];
   return _maxSize;
}

-(NSInteger)visibilityPriority {
   return _visibilityPriority;
}

-(BOOL)autovalidates {
   return _autovalidates;
}

-(BOOL)allowsDuplicatesInToolbar {
   return NO;
}

-(void)_didChange {
    // Changing a toolbar item doesn't change the height of the toolbar - so this call is not helping
    // [_toolbar itemSizeDidChange];

   /* A measured view's size follows its image and title: laid out again. */
   if(_measuresView && _view!=nil)
    [_toolbar itemSizeDidChange];
   [_enclosingView setNeedsDisplay:YES];
}

-(void)setLabel:(NSString *)label {
// does not forward to view
   label=[label copy];
   [_label release];
   _label=label;
   [self _didChange];
}

-(void)setPaletteLabel:(NSString *)label {
// does not forward to view
    [_paletteLabel release];
    _paletteLabel = [label retain];
   [self _didChange];
}

-(void)setMenuFormRepresentation:(NSMenuItem *)menuItem {
// does not forward to view
   menuItem=[menuItem retain];
   [_menuFormRepresentation release];
   _menuFormRepresentation=menuItem;
}

-(void)setView:(NSView *)view {
   view=[view retain];
   [_view release];
   _view=view;
   /* A view given with a size sets the item's; one given without (an
      NSButton made with -init) is measured, as the documentation says of
      the deprecated minSize/maxSize: "let the system automatically
      measure the size of the view". */
   _measuresView=NO;
   if(view!=nil){
    NSSize size=[_view frame].size;

    /* -[NSView init] makes a 1-point square here: no size either. */
    _measuresView=(size.width<=1 && size.height<=1);
    _minSize=size;
    _maxSize=size;
   }
   [_enclosingView setSubview:_view];
   [self _didChange];
}

-(void)setMinSize:(NSSize)size {
   _measuresView = NO;
   _minSize = size;
   [self _didChange];
}

-(void)setMaxSize:(NSSize)size {
   _measuresView = NO;
   _maxSize = size;
   [self _didChange];
}

-(void)setVisibilityPriority:(NSInteger)value {
    _visibilityPriority=value;
   [self _didChange];
}

-(void)setAutovalidates:(BOOL)value {
   _autovalidates=value;
}


/* The understanding is that NSToolbarItem only forwards enabled/tag/action/target/image setters and getters to the publicly settable view. The rest are managed internally.
 */

-(NSImage *)image {
   if([_view respondsToSelector:@selector(image)])
    return [(id)_view image];

   return _image;
}

-target {
   if ([_view respondsToSelector:@selector(target)])
    return [(id)_view target];

   return _target;
}

-(SEL)action {
   if ([_view respondsToSelector:@selector(action)])
    return [(id)_view action];

   return _action;
}

-(NSInteger)tag {
   if ([_view respondsToSelector:@selector(tag)])
    return [(id)_view tag];

   return _tag;
}

-(BOOL)isEnabled {
   if([_view respondsToSelector:@selector(isEnabled)])
    return [(id)_view isEnabled];

   return _isEnabled;
}

-(NSString *)toolTip  {
   return _toolTip;
}

-(NSString *)title {
   if([_view respondsToSelector:@selector(title)])
    return [(id)_view title];
   return _title;
}

-(void)setTitle:(NSString *)title {
   title=[title copy];
   [_title release];
   _title=title;
   if([_view respondsToSelector:@selector(setTitle:)])
    [(id)_view setTitle:title];
   [self _didChange];
}

-(BOOL)isBordered {
   if([_view respondsToSelector:@selector(isBordered)])
    return [(id)_view isBordered];
   return _bordered;
}

-(void)setBordered:(BOOL)bordered {
   _bordered=bordered;
   if([_view respondsToSelector:@selector(setBordered:)])
    [(id)_view setBordered:bordered];
   [self _didChange];
}

-(void)setImage:(NSImage *)image {
   image=[image retain];
   [_image release];
   _image=image;

    if([_view respondsToSelector:@selector(setImage:)]) {
        [(id)_view setImage:image];
    }
    [self _didChange];
}

-(void)setTarget:target {
   _target=target;

   if([_view respondsToSelector:@selector(setTarget:)])
    [(id)_view setTarget:target];
}

-(void)setAction:(SEL)action {
   _action=action;

   if([_view respondsToSelector:@selector(setAction:)])
    [(id)_view setAction:action];
}

-(void)setTag:(NSInteger)tag {
   _tag=tag;
   if ([_view respondsToSelector:@selector(setTag:)])
    [(id)_view setTag:tag];
}

-(void)setEnabled:(BOOL)enabled {
   _isEnabled=enabled;
   if([_view respondsToSelector:@selector(setEnabled:)])
    [(id)_view setEnabled:enabled];
    [self _didChange];
}

-(void)setToolTip:(NSString *)tip {
   tip=[tip copy];
   [_toolTip release];
   _toolTip=tip;
}

-(void)validate
{
    BOOL enabled = NO;

    /* Minkar: an item with a view is not validated (a subclass may do
       it), as on the reference: its target is not asked and its view's
       enabled state is the app's. Its action is its control's, so it was
       asked, and a NO disabled the control. */
    if ([self view] != nil)
        return;

    id target=[NSApp targetForAction:[self action] to:[self target] from:nil];

    if ((target == nil) || ![target respondsToSelector:[self action]]) {
        enabled = NO;
    } else if ([target respondsToSelector:@selector(validateToolbarItem:)]) {
        enabled = [target validateToolbarItem:self];
    } else if ([target respondsToSelector:@selector(validateUserInterfaceItem:)]) { // New validation scheme
        enabled = [target validateUserInterfaceItem:self];
    } else {
        enabled = YES;
    }
    if (enabled != [self isEnabled]) {
        [self setEnabled:enabled];
    }
}

-(NSSize)_labelSize {
   switch ([_toolbar displayMode]) {
    case NSToolbarDisplayModeIconOnly:
     return NSZeroSize;

    case NSToolbarDisplayModeLabelOnly:
    case NSToolbarDisplayModeIconAndLabel:
    case NSToolbarDisplayModeDefault:
    default:
     return [_label sizeWithAttributes:[_toolbar _labelAttributesForSizeMode:[_toolbar sizeMode]]];
   }

}

-(NSSize)sizeForSizeMode:(NSToolbarSizeMode)sizeMode displayMode:(NSToolbarDisplayMode)displayMode minSize:(NSSize)minSize maxSize:(NSSize)maxSize {
   NSSize result;

   switch (sizeMode) {
    case NSToolbarSizeModeSmall:
     result = _NSToolbarSizeSmall;
     break;

    case NSToolbarSizeModeRegular:
    case NSToolbarSizeModeDefault:
    default:
     result = _NSToolbarSizeRegular;
     break;
   }

   if (minSize.width > 0 && result.width < minSize.width)
    result.width = minSize.width;
   if (minSize.height > 0 && result.height < minSize.height)
    result.height = minSize.height;
   if (maxSize.width > 0 && result.width > maxSize.width)
    result.width = maxSize.width;
   if (maxSize.height > 0 && result.height > maxSize.height)
    result.height = maxSize.height;

   NSSize labelSize=[_label sizeWithAttributes:[_toolbar _labelAttributesForSizeMode:sizeMode]];
   labelSize.width+=8; // label margins

   /* Minkar: an item without a view or an image shows its title in its
      place (drawInRect:highlighted:), as wide as the title needs. */
   if([self view]==nil && [self image]==nil && [_title length]>0){
    CGFloat titleWidth=[_title sizeWithAttributes:[_toolbar _labelAttributesForSizeMode:sizeMode]].width+2*kTitleInset;

    if(result.width<titleWidth)
     result.width=titleWidth;
   }

   switch (displayMode) {
    case NSToolbarDisplayModeIconOnly:
     break;

    case NSToolbarDisplayModeLabelOnly:
     result.height=labelSize.height;
     if(result.width<labelSize.width)
      result.width=labelSize.width;
     break;

    case NSToolbarDisplayModeIconAndLabel:
    case NSToolbarDisplayModeDefault:
    default:
     result.height+=labelSize.height;
     /* An item with a view of its own: the view, the 4 points between
        it and its label, then the label, so the whole view fits in its
        item (NSToolbarItemView). */
     if([self view]!=nil)
      result.height+=4;
     if(result.width<labelSize.width)
      result.width=labelSize.width;
     break;
   }

   return result;
}

-(NSSize)sizeForSizeMode:(NSToolbarSizeMode)sizeMode displayMode:(NSToolbarDisplayMode)displayMode  {
   return [self sizeForSizeMode:sizeMode displayMode:displayMode minSize:[self minSize] maxSize:[self maxSize]];
}

-(NSSize)constrainedSize {
   return [self sizeForSizeMode:[_toolbar sizeMode] displayMode:[_toolbar displayMode] minSize:[self minSize] maxSize:[self maxSize]];
}

-(void)_setItemViewFrame:(NSRect)rect {
   [_enclosingView setFrame:rect];
}

-(CGFloat)_expandWidth:(CGFloat)width {
   if([self view]!=nil){
    return MIN(width,[self maxSize].width);
   }

   if([_itemIdentifier isEqualToString:NSToolbarFlexibleSpaceItemIdentifier])
    return width;

   return [self constrainedSize].width;
}

-(void)drawInRect:(NSRect)bounds highlighted:(BOOL)highlighted {

   if([_itemIdentifier isEqualToString:NSToolbarSeparatorItemIdentifier]){
    bounds.origin.x = floor(bounds.origin.x + (bounds.size.width/2));
    bounds.size.width = 1;
    [[NSColor blackColor] set];
    NSDottedFrameRect(bounds);

    return;
   }
   CGFloat labelHeight=0;
   CGFloat padding=4;


   if([_toolbar displayMode]!=NSToolbarDisplayModeIconOnly){
    NSMutableDictionary *attributes=[NSMutableDictionary dictionaryWithDictionary:[_toolbar _labelAttributes]];
    NSColor             *color=[self isEnabled]?[NSColor controlTextColor]:[NSColor disabledControlTextColor];

    [attributes setObject:color forKey:NSForegroundColorAttributeName];

    NSRect labelRect;
    labelRect.size=[_label sizeWithAttributes:attributes];
    labelRect.origin.x=floor((bounds.size.width-labelRect.size.width)/2);
    labelRect.origin.y=bounds.origin.y;

    if(!highlighted){
     NSMutableDictionary *shadowAttributes=[[attributes mutableCopy] autorelease];
     NSRect shadowRect=labelRect;

     [shadowAttributes setObject:[NSColor whiteColor] forKey:NSForegroundColorAttributeName];

     shadowRect.origin.y--;

     [_label _clipAndDrawInRect:shadowRect withAttributes:shadowAttributes];
    }

    [_label _clipAndDrawInRect:labelRect withAttributes:attributes];
    labelHeight=labelRect.size.height;
    labelHeight+=padding;
   }

   if([_toolbar displayMode]!=NSToolbarDisplayModeLabelOnly){
    if([self view]==nil){
     NSImage *image=[self image];
     NSRect   imageRect;

     if([_toolbar sizeMode]==NSToolbarSizeModeSmall)
      imageRect.size=_NSToolbarIconSizeSmall;
     else
      imageRect.size=_NSToolbarIconSizeRegular;

        imageRect.origin.y=bounds.origin.y+labelHeight;
        imageRect.origin.x=bounds.origin.x+floor((bounds.size.width-imageRect.size.width)/2);
        /* Minkar: a bordered item without a view of its own is drawn as a
           button behind its image, and one without an image shows its title
           there (the documentation of NSToolbarItem's bordered and title). */
        if(_bordered){
         NSRect bezel=NSMakeRect(bounds.origin.x+1,imageRect.origin.y,MAX(0,bounds.size.width-2),imageRect.size.height);

         if(highlighted)
          [[_enclosingView graphicsStyle] drawPushButtonPressedInRect:bezel];
         else
          [[_enclosingView graphicsStyle] drawPushButtonNormalInRect:bezel defaulted:NO];
        }
        if(image==nil && [_title length]>0){
         NSMutableDictionary *titleAttributes=[NSMutableDictionary dictionaryWithDictionary:[_toolbar _labelAttributes]];
         NSRect               titleRect;

         [titleAttributes setObject:[self isEnabled]?[NSColor controlTextColor]:[NSColor disabledControlTextColor] forKey:NSForegroundColorAttributeName];
         titleRect.size=[_title sizeWithAttributes:titleAttributes];
         titleRect.size.width=MIN(titleRect.size.width,MAX(0,bounds.size.width-2*kTitleInset));
         titleRect.origin.x=bounds.origin.x+floor((bounds.size.width-titleRect.size.width)/2);
         titleRect.origin.y=imageRect.origin.y+floor((imageRect.size.height-titleRect.size.height)/2);
         [_title _clipAndDrawInRect:titleRect withAttributes:titleAttributes];
        }
        /* Disabled: the icon dimmed, in a layer of its own so the dimming
           falls only on it; the clip ends with it. */
        if ([self isEnabled] == NO) {
            CGContextRef ctx = [[NSGraphicsContext currentContext] graphicsPort];

            CGContextSaveGState(ctx);
            CGContextClipToRect(ctx, imageRect);
            CGContextBeginTransparencyLayer(ctx, NULL);
            [image drawInRect:imageRect fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:highlighted?0.5:1.0];
            [[NSColor colorWithGenericGamma22White:0.0 alpha:0.33] set];
            NSRectFillUsingOperation(imageRect, NSCompositeSourceAtop);
            CGContextEndTransparencyLayer(ctx);
            CGContextRestoreGState(ctx);
        }
        else
            [image drawInRect:imageRect fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:highlighted?0.5:1.0];
    }
   }
}

-(NSString *)description {
   return [NSString stringWithFormat:@"<%@[0x%lx] %@ label: \"%@\" image: %@ view: %@>",
        [self class], self, _itemIdentifier, _label, [self image], _view];
}

-initWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    NSUnimplementedMethod();
   else {
    _itemIdentifier=[[coder decodeObjectForKey:@"NSToolbarItemIdentifier"] retain];

    _enclosingView=[[NSToolbarItemView alloc] init];
    [_enclosingView setToolbarItem:self];
    [self setView:[coder decodeObjectForKey:@"NSToolbarItemView"]];
    [self setTarget:[coder decodeObjectForKey:@"NSToolbarItemTarget"]];
    [self setAction:NSSelectorFromString([coder decodeObjectForKey:@"NSToolbarItemAction"])];

    [self setImage:[coder decodeObjectForKey:@"NSToolbarItemImage"]];
    [self setLabel:[coder decodeObjectForKey:@"NSToolbarItemLabel"]];
    [self setPaletteLabel:[coder decodeObjectForKey:@"NSToolbarItemPaletteLabel"]];

    _maxSize=[coder decodeSizeForKey:@"NSToolbarItemMaxSize"];
    _minSize=[coder decodeSizeForKey:@"NSToolbarItemMinSize"];
    [self setEnabled:[coder decodeBoolForKey:@"NSToolbarItemEnabled"]];
    [self setTag:[coder decodeIntForKey:@"NSToolbarItemTag"]];

    [self setAutovalidates:[coder decodeBoolForKey:@"NSToolbarItemAutovalidates"]];
    [self setToolTip:[coder decodeObjectForKey:@"NSToolbarItemToolTip"]];
    [self setVisibilityPriority:[coder decodeIntForKey:@"NSToolbarItemVisibilityPriority"]];

      /*
       NSToolbarIsUserRemovable = 1;
       */
    [self _configureAsStandardItemIfNeeded];
   }

   return self;
}
@end

@interface NSToolbarSpaceItem : NSToolbarItem
@end

@implementation NSToolbarSpaceItem
@end


@interface NSToolbarFlexibleSpaceItem : NSToolbarItem
@end

@implementation NSToolbarFlexibleSpaceItem
@end

@interface NSToolbarSeparatorItem : NSToolbarItem
@end

@implementation NSToolbarSeparatorItem
@end
