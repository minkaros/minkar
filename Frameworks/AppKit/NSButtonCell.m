/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <sys/param.h>
#import <AppKit/NSButtonCell.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSStringDrawer.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSMatrix.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSButtonImageSource.h>
#import <AppKit/NSComboBoxCell.h>
#import <AppKit/NSPopUpButtonCell.h>
#import <AppKit/NSSound.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSImageSymbolConfiguration.h>
#import <AppKit/NSLayoutProfile.h>
#import <objc/runtime.h>
#import "NSAccessibilityServer.h"

/* NSGraphicsStyle.m: names the check box and radio button images it draws. */
extern void _NSGraphicsStyleRegisterButtonImages(void);

NSImage *_NSImageTintedTemplate(NSImage *image,NSColor *color);

@implementation NSButtonCell

// Margin between an image and the Button interior borders
static const float kImageMargin = 2.;

-(void)encodeWithCoder:(NSCoder *)coder {
   [super encodeWithCoder:coder];
   [coder encodeObject:_titleOrAttributedTitle forKey:@"NSButtonCell title"];
   [coder encodeObject:_alternateTitle forKey:@"NSButtonCell alternateTitle"];
   [coder encodeInt:_imagePosition forKey:@"NSButtonCell imagePosition"];
   [coder encodeInt:_highlightsBy forKey:@"NSButtonCell highlightsBy"];
   [coder encodeInt:_showsStateBy forKey:@"NSButtonCell showsStateBy"];
   [coder encodeBool:_isTransparent forKey:@"NSButtonCell transparent"];
   [coder encodeBool:_imageDimsWhenDisabled forKey:@"NSButtonCell imageDimsWhenDisabled"];
   [coder encodeObject:_alternateImage forKey:@"NSButtonCell alternateImage"];
   [coder encodeObject:_keyEquivalent forKey:@"NSButtonCell keyEquivalent"];
   [coder encodeInt:_keyEquivalentModifierMask forKey:@"NSButtonCell keyEquivalentModifierMask"];
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    unsigned           flags=[keyed decodeIntForKey:@"NSButtonFlags"];
    unsigned           flags2=[keyed decodeIntForKey:@"NSButtonFlags2"];
    id                 check;

    _titleOrAttributedTitle=[[keyed decodeObjectForKey:@"NSContents"] retain];
    _alternateTitle=[[keyed decodeObjectForKey:@"NSAlternateContents"] retain];

    _imagePosition=NSNoImage;
    if((flags&0x00480000)==0x00400000)
     _imagePosition=NSImageOnly;
    else if((flags&0x00480000)==0x00480000)
     _imagePosition=NSImageOverlaps;
    else if((flags&0x00380000)==0x00380000)
     _imagePosition=NSImageLeft;
    else if((flags&0x00380000)==0x00280000)
     _imagePosition=NSImageRight;
    else if((flags&0x00380000)==0x00180000)
     _imagePosition=NSImageBelow;
    else if((flags&0x00380000)==0x00080000)
     _imagePosition=NSImageAbove;

    //  bits 6 and 7 in flags2, but not in order
    switch((flags2>>6)&0x3){

     case 0:
      _imageScaling=NSImageScaleNone;
      break;

     case 1:
      _imageScaling=NSImageScaleProportionallyUpOrDown;
      break;

     case 2:
      _imageScaling=NSImageScaleProportionallyDown;
      break;

     case 3:
      _imageScaling=NSImageScaleAxesIndependently;
      break;
    }

    _highlightsBy=0;
    _showsStateBy=0;

    if(flags&0x80000000)
     _highlightsBy|=NSPushInCellMask;
    if(flags&0x40000000)
     _showsStateBy|=NSContentsCellMask;
    if(flags&0x20000000)
     _showsStateBy|=NSChangeBackgroundCellMask;
    if(flags&0x10000000)
     _showsStateBy|=NSChangeGrayCellMask;
    if(flags&0x08000000)
     _highlightsBy|=NSContentsCellMask;
    if(flags&0x04000000)
     _highlightsBy|=NSChangeBackgroundCellMask;
    if(flags&0x02000000)
     _highlightsBy|=NSChangeGrayCellMask;

    _isBordered=(flags&0x00800000)?YES:NO; // err, this flag is in NSCell too

    // Minkar: bit 5 is the style's fourth bit ((flags2&0x20)>>2: it was
    // read as flags2&(0x20>>2), bit 3, so a help button was a push button
    // and one showing its border on hover had a style it was not given).
    _bezelStyle=(flags2&0x7)|((flags2&0x20)>>2);

    if (_bezelStyle==0)  // this is how textured buttons are encoded by IB
     _bezelStyle=NSTexturedSquareBezelStyle;
    if (_bezelStyle==3)
     _bezelStyle=NSTexturedRoundedBezelStyle;
    if (_bezelStyle==4)
     _bezelStyle=NSRoundRectBezelStyle;
    // Newer nibs say it too, as the style itself.
    if([keyed containsValueForKey:@"NSBezelStyle"])
     _bezelStyle=[keyed decodeIntegerForKey:@"NSBezelStyle"];

    _isTransparent=(flags&0x00008000)?YES:NO;
    _imageDimsWhenDisabled=(flags&0x00002000)?NO:YES;

    _showsBorderOnlyWhileMouseInside=(flags2&0x8)?YES:NO;

    check=[keyed decodeObjectForKey:@"NSAlternateImage"];
    if([check isKindOfClass:[NSImage class]])
     _alternateImage=[check retain];
    else if([check isKindOfClass:[NSButtonImageSource class]]){
     [_image release];
     _image=[[check normalImage] retain];
     _alternateImage=[[check alternateImage] retain];
    }
    else
     _alternateImage=nil;

/* _normalImage is a private ivar in Apple's AppKit. Third party library BGHUDAppKit uses it to
   figure out what kind of standard button is being drawn. We emulate it for BGHUDAppKit. */
    _normalImage=[_image retain];

    _keyEquivalent=[[keyed decodeObjectForKey:@"NSKeyEquivalent"] retain];
    _keyEquivalentModifierMask=flags2>>8;
    [self setIntValue:_state];   // make the int value of NSButtonCell to be
                                 // in synch with the bare _state of NSCell
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class],[coder class]];
   }
   return self;
}

-initTextCell:(NSString *)string {
   [super initTextCell:string];
   _titleOrAttributedTitle=[string copy];
   _alternateTitle=@"";
   _imagePosition=NSNoImage;
   _highlightsBy=NSPushInCellMask;
   _showsStateBy=0;
   _isTransparent=NO;
   _imageDimsWhenDisabled=NO;
   _alternateImage=nil;
   _keyEquivalent=@"";
   _keyEquivalentModifierMask=0;
   _showsBorderOnlyWhileMouseInside=NO;

   [self setBordered:YES];
   [self setBezeled:YES];
   [self setAlignment:NSCenterTextAlignment];
   [self setObjectValue:[NSNumber numberWithBool:NO]];

   return self;
}

-initImageCell:(NSImage *)image {
   [super initImageCell:image];
   _titleOrAttributedTitle=@""; // empty string, not nil
   _imagePosition=NSImageOnly;
   [self setObjectValue:[NSNumber numberWithBool:NO]];

   return self;
}

-init {
   return [self initTextCell:@"Button"];
}

-(void)dealloc {
   [_titleOrAttributedTitle release];
   [_normalImage release];
   [_alternateTitle release];
   [_alternateImage release];
   [_keyEquivalent release];
   [_sound release];
   [_keyEquivalentFont release];
   [_backgroundColor release];
   [super dealloc];
}

/* Minkar: an alternate title set with its attributes, kept by an associated
   object (the cell's instance variables stay as they are); a plain one set
   later replaces it. */
static char attributedAlternateTitleKey;

-copyWithZone:(NSZone *)zone {
   NSButtonCell *result=[super copyWithZone:zone];

   result->_titleOrAttributedTitle=[_titleOrAttributedTitle copy];
   result->_alternateTitle =[_alternateTitle copy];
   result->_alternateImage=[_alternateImage retain];
   result->_keyEquivalent=[_keyEquivalent copy];
   result->_sound=[_sound retain];
   result->_keyEquivalentFont=[_keyEquivalentFont retain];
   result->_backgroundColor=[_backgroundColor retain];
   objc_setAssociatedObject(result,&attributedAlternateTitleKey,objc_getAssociatedObject(self,&attributedAlternateTitleKey),OBJC_ASSOCIATION_COPY);

   return result;
}

-(BOOL)isTransparent {
   return _isTransparent;
}

-(NSString *)keyEquivalent {
   return _keyEquivalent;
}

-(NSCellImagePosition)imagePosition {
   return _imagePosition;
}

-(NSString *)title {
   if([_titleOrAttributedTitle isKindOfClass:[NSAttributedString class]])
    return [_titleOrAttributedTitle string];
   else
    return _titleOrAttributedTitle;
}

-(NSString *)alternateTitle {
   return _alternateTitle;
}

-(NSImage *)alternateImage {
   return _alternateImage;
}

-(NSAttributedString *)attributedTitle {
   if([_titleOrAttributedTitle isKindOfClass:[NSAttributedString class]])
    return _titleOrAttributedTitle;
   else {
    NSMutableDictionary *attributes=[NSMutableDictionary dictionary];
    NSMutableParagraphStyle *paraStyle=[[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
    NSFont              *font=[self font];

    if(font!=nil)
     [attributes setObject:font forKey:NSFontAttributeName];

    [paraStyle setLineBreakMode:_lineBreakMode];
    [paraStyle setAlignment:_textAlignment];
    [attributes setObject:paraStyle forKey:NSParagraphStyleAttributeName];

    if([self isEnabled])
     [attributes setObject:[NSColor controlTextColor]
                   forKey:NSForegroundColorAttributeName];
    else
     [attributes setObject:[NSColor disabledControlTextColor]
                   forKey:NSForegroundColorAttributeName];

    return [[[NSAttributedString alloc] initWithString:[self title] attributes:attributes] autorelease];
   }
}

-(NSAttributedString *)attributedAlternateTitle {
   NSAttributedString *given=objc_getAssociatedObject(self,&attributedAlternateTitleKey);

   if(given!=nil)
    return given;
   NSMutableDictionary *attributes=[NSMutableDictionary dictionary];
   NSMutableParagraphStyle *paraStyle=[[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
   NSFont              *font=[self font];

   if(font!=nil)
    [attributes setObject:font forKey:NSFontAttributeName];

   [paraStyle setLineBreakMode:_lineBreakMode];
   [paraStyle setAlignment:_textAlignment];
   [attributes setObject:paraStyle forKey:NSParagraphStyleAttributeName];

   if([self isEnabled])
    [attributes setObject:[NSColor controlTextColor]
                   forKey:NSForegroundColorAttributeName];
   else
    [attributes setObject:[NSColor disabledControlTextColor]
                   forKey:NSForegroundColorAttributeName];


   return [[[NSAttributedString alloc] initWithString:[self alternateTitle] attributes:attributes] autorelease];
}

-(NSInteger)highlightsBy {
   return _highlightsBy;
}

-(NSInteger)showsStateBy {
   return _showsStateBy;
}

-(BOOL)imageDimsWhenDisabled {
   return _imageDimsWhenDisabled;
}

-(NSEventModifierFlags)keyEquivalentModifierMask {
   return _keyEquivalentModifierMask;
}

-(NSBezelStyle)bezelStyle {
   return _bezelStyle;
}

-(BOOL)showsBorderOnlyWhileMouseInside {
   return _showsBorderOnlyWhileMouseInside;
}

-(NSSound *)sound {
   return _sound;
}

-(NSGradientType)gradientType {
   return _gradientType;
}

-(NSImageScaling)imageScaling {
   return _imageScaling;
}

-(BOOL)isOpaque {
   if(_bezelStyle==NSDisclosureBezelStyle)
    return NO;
   if(_bezelStyle==NSTexturedSquareBezelStyle)
    return NO;
   if(_bezelStyle==NSTexturedRoundedBezelStyle)
    return NO;
   if(_bezelStyle==NSShadowlessSquareBezelStyle)
    return NO;
   if(_bezelStyle==NSRecessedBezelStyle)
    return NO;

   return ![self isTransparent] && [self isBordered];
}

-(NSFont *)keyEquivalentFont {
   return _keyEquivalentFont;
}

-(NSColor *)backgroundColor {
   return _backgroundColor;
}

-(void)getPeriodicDelay:(float *)delay interval:(float *)interval {
   *delay=_periodicDelay;
   *interval=_periodicInterval;
}

-(NSControlStateValue)state {
   return [self intValue];
}

-(void)setTransparent:(BOOL)flag {
   _isTransparent=flag;
}

-(void)setKeyEquivalent:(NSString *)keyEquivalent {
   keyEquivalent=[keyEquivalent copy];
   [_keyEquivalent release];
   _keyEquivalent=keyEquivalent;
}

-(void)setImagePosition:(NSCellImagePosition)position {
   _imagePosition=position;
}


-(void)setTitle:(NSString *)title {
   title=[title copy];
   [_titleOrAttributedTitle release];
   _titleOrAttributedTitle=title;
}

-(void)setAlternateTitle:(NSString *)title {
   title=[title copy];
   [_alternateTitle release];
   _alternateTitle=title;
   objc_setAssociatedObject(self,&attributedAlternateTitleKey,nil,OBJC_ASSOCIATION_COPY);
}

/* Minkar: an image given to a cell that shows none shows it alone, the
   title kept, as on the reference; removing it keeps the position. */
-(void)setImage:(NSImage *)image {
   if(image!=nil && _imagePosition==NSNoImage)
    _imagePosition=NSImageOnly;
   [super setImage:image];
}

-(void)setAlternateImage:(NSImage *)image {
   image=[image retain];
   [_alternateImage release];
   _alternateImage=image;
}

-(void)setAttributedTitle:(NSAttributedString *)title {
   title=[title copy];
   [_titleOrAttributedTitle release];
   _titleOrAttributedTitle=title;
}

/* As the documentation says: the alternate title with its own attributes,
   shown in the alternate state; alternateTitle gives its string. */
-(void)setAttributedAlternateTitle:(NSAttributedString *)title {
   NSString *string=[[title string] copy];

   [_alternateTitle release];
   _alternateTitle=(string!=nil)?string:[@"" copy];
   objc_setAssociatedObject(self,&attributedAlternateTitleKey,title,OBJC_ASSOCIATION_COPY);
   if([[self controlView] respondsToSelector:@selector(updateCellInside:)])
    [(NSControl *)[self controlView] updateCellInside:self];
}

-(void)setHighlightsBy:(NSInteger)type {
   _highlightsBy=type;
}

-(void)setShowsStateBy:(NSInteger)type {
   _showsStateBy=type;
}

-(void)setImageDimsWhenDisabled:(BOOL)flag {
   _imageDimsWhenDisabled=flag;
}

-(void)setKeyEquivalentModifierMask:(NSEventModifierFlags)mask {
   _keyEquivalentModifierMask=mask;
}

-(void)setState:(NSControlStateValue)value {
   [self setIntValue:value];
}

-(void)setNextState {
   [self setIntValue:[self nextState]];
}

-(void)setObjectValue:(id <NSCopying>)value {
    if ([(id)value respondsToSelector:@selector(intValue)])
      [super setState:[(NSNumber *)value intValue]];
   else
      [super setState:0];

    [[self controlView] willChangeValueForKey:@"objectValue"];
   [_objectValue release];
   _objectValue = [[NSNumber numberWithInt:[super state]] retain];
   [[self controlView] didChangeValueForKey:@"objectValue"];

   if( [ [self controlView] respondsToSelector:@selector(updateCell:)] )
    [(NSControl *)[self controlView] updateCell:self];
   if(NSAccessibilityServerListening())
    NSAccessibilityServerCellValueChanged(self);
}

-(void)setBezelStyle:(NSBezelStyle)bezelStyle {
   _bezelStyle = bezelStyle;
}

-(void)setButtonType:(NSButtonType)buttonType {
   switch (buttonType)
   {
      case NSMomentaryLightButton:
         _highlightsBy = NSChangeBackgroundCellMask;
          _showsStateBy = NSNoCellMask;
         _imageDimsWhenDisabled = YES;
         break;

      case NSMomentaryPushInButton:
          _highlightsBy = NSPushInCellMask|NSChangeGrayCellMask;
          _showsStateBy = NSNoCellMask;
         _imageDimsWhenDisabled = YES;
         break;

      case NSMomentaryChangeButton:
          _highlightsBy = NSContentsCellMask;
          _showsStateBy = NSNoCellMask;
         _imageDimsWhenDisabled = YES;
         break;

      case NSPushOnPushOffButton:
          _highlightsBy = NSPushInCellMask|NSChangeGrayCellMask;
          _showsStateBy = NSChangeBackgroundCellMask;
         _imageDimsWhenDisabled = YES;
         break;

      case NSOnOffButton:
          _highlightsBy = NSChangeBackgroundCellMask|NSChangeGrayCellMask;
          _showsStateBy = NSChangeBackgroundCellMask|NSChangeGrayCellMask;
         _imageDimsWhenDisabled = YES;
         break;

      case NSToggleButton:
          _highlightsBy = NSPushInCellMask|NSContentsCellMask;
          _showsStateBy = NSContentsCellMask;
         _imageDimsWhenDisabled = YES;
         break;

      case NSSwitchButton:
          _NSGraphicsStyleRegisterButtonImages();
          _highlightsBy = NSContentsCellMask;
          _showsStateBy = NSContentsCellMask;
         _imagePosition = NSImageLeft;
         _imageDimsWhenDisabled = NO;
          [self setImage:[NSImage imageNamed:@"NSSwitch"]];
          [self setAlternateImage:[NSImage imageNamed:@"NSHighlightedSwitch"]];
          [self setAlignment:NSLeftTextAlignment];
          [self setBordered:NO];
          [self setBezeled:NO];
         break;

      case NSRadioButton:
          _NSGraphicsStyleRegisterButtonImages();
          _highlightsBy = NSContentsCellMask;
          _showsStateBy = NSContentsCellMask;
         _imagePosition = NSImageLeft;
         _imageDimsWhenDisabled = NO;
          [self setImage:[NSImage imageNamed:@"NSRadioButton"]];
          [self setAlternateImage:[NSImage imageNamed:@"NSHighlightedRadioButton"]];
          [self setAlignment:NSLeftTextAlignment];
          [self setBordered:NO];
          [self setBezeled:NO];
         break;
   }

   [(NSControl *)[self controlView] updateCell:self];
}

-(void)setShowsBorderOnlyWhileMouseInside:(BOOL)show {
   _showsBorderOnlyWhileMouseInside=show;
}

-(void)setSound:(NSSound *)sound {
   sound=[sound retain];
   [_sound release];
   _sound=sound;
}

-(void)setGradientType:(NSGradientType)value {
   _gradientType=value;
}

-(void)setBackgroundColor:(NSColor *)value {
   value=[value copy];
   [_backgroundColor release];
   _backgroundColor=value;
}

-(void)setImageScaling:(NSImageScaling)value {
   _imageScaling=value;
}

-(void)setKeyEquivalentFont:(NSFont *)value {
   value=[value retain];
   [_keyEquivalentFont release];
   _keyEquivalentFont=value;
}

-(void)setKeyEquivalentFont:(NSString *)value size:(CGFloat)size {
   NSFont *font=[NSFont fontWithName:value size:size];
   [self setKeyEquivalentFont:font];
}

-(void)setPeriodicDelay:(float)delay interval:(float)interval {
   _periodicDelay=delay;
   _periodicInterval=interval;
}

-(NSAttributedString *)titleForHighlight {
   if((([self highlightsBy]&NSContentsCellMask) && [self isHighlighted]) ||
      (([self showsStateBy]&NSContentsCellMask) && [self state])){
    NSAttributedString *result=[self attributedAlternateTitle];

    if([result length]>0)
     return result;
   }

   return [self attributedTitle];
}

/* The button's symbol configuration (NSButton.symbolConfiguration), kept
   beside the cell so its instance variables do not change. */
static char symbolConfigurationKey, sizedSourceKey, sizedImageKey, sizedHeightKey;

extern NSImage *_NSImageSymbolSizedForControl(NSImage *image, NSImageSymbolConfiguration *configuration, NSFont *font);

-(NSImageSymbolConfiguration *)_symbolConfiguration {
   return objc_getAssociatedObject(self,&symbolConfigurationKey);
}

-(void)_setSymbolConfiguration:(NSImageSymbolConfiguration *)configuration {
   objc_setAssociatedObject(self,&symbolConfigurationKey,configuration,OBJC_ASSOCIATION_COPY);
   objc_setAssociatedObject(self,&sizedSourceKey,nil,OBJC_ASSOCIATION_RETAIN);
}

/* The image as laid out and drawn: a system symbol sized by the symbol
   configuration or the font, once for each image and size. */
-(NSImage *)_sizedImage:(NSImage *)image {
   NSImageSymbolConfiguration *configuration=[self _symbolConfiguration];
   NSNumber *height=[NSNumber numberWithDouble:configuration!=nil ? -1 : [[self font] pointSize]];

   if(image==nil)
    return nil;
   if(objc_getAssociatedObject(self,&sizedSourceKey)==image &&
      [objc_getAssociatedObject(self,&sizedHeightKey) isEqual:height])
    return objc_getAssociatedObject(self,&sizedImageKey);

   NSImage *sized=_NSImageSymbolSizedForControl(image,configuration,[self font]);

   objc_setAssociatedObject(self,&sizedSourceKey,image,OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(self,&sizedHeightKey,height,OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(self,&sizedImageKey,sized,OBJC_ASSOCIATION_RETAIN);
   return sized;
}

-(NSImage *)imageForHighlight {
   if(_bezelStyle==NSDisclosureBezelStyle){

    if((([self highlightsBy]&NSContentsCellMask) && [self isHighlighted]))
     return [NSImage imageNamed:@"NSButtonCell_disclosure_highlighted"];
    else if([self state])
     return [NSImage imageNamed:@"NSButtonCell_disclosure_selected"];
    else
     return [NSImage imageNamed:@"NSButtonCell_disclosure_normal"];

    return nil;
   }
   else {
    if((([self highlightsBy]&NSContentsCellMask) && [self isHighlighted]) ||
       (([self showsStateBy]&NSContentsCellMask) && [self state]))
     return [self _sizedImage:[self alternateImage]];

    return [self _sizedImage:[self image]];
   }
}

/* A check box or radio button (its image Atlas's NSSwitch or
   NSRadioButton, its title to the right, no border): laid out as the
   reference's, an 18-point square for the image (the 14-point box in its
   middle) and the title 20 points in, 2 short of the right edge. */
-(BOOL)_isToggleLayout {
   NSString *name=[[self image] name];

   if([self isBordered] || [self imagePosition]!=NSImageLeft || name==nil)
    return NO;
   return [name isEqualToString:@"NSSwitch"] || [name isEqualToString:@"NSHighlightedSwitch"] ||
          [name isEqualToString:@"NSRadioButton"] || [name isEqualToString:@"NSHighlightedRadioButton"];
}

/* A line of the title: the font's ascender and descender (and leading)
   rounded up, as a label's. */
-(CGFloat)_toggleLineHeight {
   NSFont *font=[self font];

   if(font==nil)
    return ceil([[self attributedTitle] size].height);
   return ceil([font ascender]-[font descender]+[font leading]);
}

-(NSRect)titleRectForBounds:(NSRect)rect {
   if([self _isToggleLayout]){
    NSAttributedString *title=[self attributedTitle];
    CGFloat             line=[self _toggleLineHeight];

    /* No title, no rectangle; else a line's height, in the middle. */
    if([title length]==0)
     return NSZeroRect;
    return NSMakeRect(rect.origin.x+20,rect.origin.y+floor((rect.size.height-line)/2),MAX(0,rect.size.width-22),line);
   }
   return [super titleRectForBounds:rect];
}

-(NSRect)imageRectForBounds:(NSRect)rect {
    if([self _isToggleLayout])
     return NSMakeRect(rect.origin.x,rect.origin.y,18,18);
    // Make sure we use the same image as will be drawn!
    NSImage *image = [self imageForHighlight];

    NSSize              imageSize= NSMakeSize(0,0);
    if (image != nil) {
        BOOL enabled = [self isEnabled] ? YES : ![self imageDimsWhenDisabled];
        BOOL mixed = [self state] == NSMixedState;
        imageSize = [[[self controlView] graphicsStyle] sizeOfButtonImage: image
                                                                  enabled: enabled
                                                                    mixed: mixed];
    }
    return NSMakeRect(rect.origin.x, rect.origin.y, imageSize.width, imageSize.height);
}

-(BOOL)isVisuallyHighlighted {
   return ((([self highlightsBy]&NSChangeGrayCellMask) && [self isHighlighted]) ||
           (([self showsStateBy]&NSChangeGrayCellMask) && [self state]));
}

-(NSRect)getControlSizeAdjustment: (BOOL)flipped
{
    /*
    Aqua Push Buttons actually have a frame much larger than told by IB to make room for shadows and whatnot
    So we have to compensate for this when drawing simpler buttons.
    There is probably a way to streamline this, make NSPopUpButtonCell draw itself for starters
    NSGraphicsStyle should probably do this adjustment too
    */
    NSRect frame = { { 0, 0 }, { 0, 0 } };

    if ([self isKindOfClass:[NSComboBoxCell class]])
    {
        switch (_controlSize)
        {
            case NSRegularControlSize:
                frame.size.width  = 2;
                frame.size.height = 1;
                frame.origin.x    = 1;
                break;

            case NSSmallControlSize:
                frame.size.width  = 4;
                frame.size.height = 8;
                frame.origin.x    = 2;
                frame.origin.y    = 6;
                break;

            case NSMiniControlSize:
                frame.size.width  = 6;
                frame.size.height = 4;
                frame.origin.x    = 3;
                frame.origin.y    = 4;
                break;
        }
    }
    else if ([self isKindOfClass:[NSPopUpButtonCell class]])
    {
        switch (_controlSize)
        {
            case NSRegularControlSize:
                frame.size.width  = 2;
                frame.size.height = 1;
                frame.origin.x    = 1;
                break;

            case NSSmallControlSize:
                frame.size.width  = 4;
                frame.size.height = 3;
                frame.origin.x    = 2;
                frame.origin.y    = 3;
                break;

            case NSMiniControlSize:
                // Mini controls don't need adjusting they're small enough already.
                break;
        }
    }
    else if((_bezelStyle==NSRoundedBezelStyle) && (_highlightsBy&NSPushInCellMask) && (_highlightsBy&NSChangeGrayCellMask) && (_showsStateBy==NSNoCellMask))
    {
        switch (_controlSize)
        {
            default:
                frame.size.width  = 10 - _controlSize*2;
                frame.size.height = 10 - _controlSize*2;
                frame.origin.x    =  5 - _controlSize;
                frame.origin.y    = flipped ? _controlSize*2 - 3 : 7 - _controlSize*2;
                break;

            case NSMiniControlSize:
                break;
        }
    }
    else if(_bezelStyle==NSRegularSquareBezelStyle){

    }

    return frame;
}

static void drawRoundedBezel(CGContextRef context,CGRect frame){
   CGFloat radius=frame.size.height/2;

   CGContextBeginPath(context);
   CGContextAddArc(context,CGRectGetMaxX(frame)-radius,CGRectGetMinY(frame)+radius,radius,M_PI_2,M_PI_2*3,YES);
   CGContextAddArc(context,CGRectGetMinX(frame)+radius,CGRectGetMinY(frame)+radius,radius,M_PI_2*3,M_PI_2,YES);
   CGContextClosePath(context);
   CGContextFillPath(context);
}

/* The face a bordered style draws, and its corner radius, as the cases of
   -drawBezelWithFrame:inView: below lay them out; NO for the styles with
   no face of their own (disclosure, help). */
static BOOL buttonFaceRect(NSButtonCell *cell,NSBezelStyle style,NSControlSize controlSize,NSRect original,NSView *controlView,NSRect *face,CGFloat *radius) {
   CGFloat height;

   switch(style){
    case NSDisclosureBezelStyle:
    case NSHelpButtonBezelStyle:
     return NO;

    case NSRegularSquareBezelStyle:
    case NSShadowlessSquareBezelStyle:
    case NSTexturedSquareBezelStyle:
    case NSTexturedRoundedBezelStyle:
     *face=NSInsetRect(original,1.5,1.5);
     *radius=(style==NSShadowlessSquareBezelStyle)?0:(style==NSTexturedRoundedBezelStyle?5:4);
     return YES;

    case NSRecessedBezelStyle:
     height=MIN(NSHeight(original),20-controlSize*3);
     *face=NSMakeRect(NSMinX(original)+2,floor(NSMidY(original)-height/2),NSWidth(original)-4,height);
     *radius=4;
     return YES;

    case NSInlineBezelStyle:
     height=MIN(NSHeight(original),22-controlSize*3);
     *face=NSMakeRect(NSMinX(original)+1,floor(NSMidY(original)-height/2),NSWidth(original)-2,height);
     *radius=height/2;
     return YES;

    case NSRoundRectBezelStyle:{
      CGFloat top;

      height=18-controlSize*2;
      top=floor((NSHeight(original)-height)/2);
      *face=NSInsetRect(NSMakeRect(NSMinX(original)+1,[controlView isFlipped]?NSMinY(original)+top:NSMaxY(original)-top-height,NSWidth(original)-2,height),0.5,0.5);
      *radius=4;
     }
     return YES;

    default:
     height=MIN(NSHeight(original),22-controlSize*3);
     *face=NSInsetRect(original,2,0);
     face->origin.y=floor(NSMidY(original)-height/2);
     face->size.height=height;
     *radius=5;
     return YES;
   }
}

/* A button with a border shape other than automatic (NSControl, API 25),
   or with a bezel color (NSButton, API 19): its face is drawn here, in the
   shape asked for and filled with the bezel color, darker while pressed or
   on and faded while disabled; without a bezel color, in the style's own
   greys, or the accent for the default button. Returns NO when the button
   has neither, so that the style draws its own face. */
static BOOL drawShapedButtonFace(NSButtonCell *cell,NSBezelStyle style,NSControlSize controlSize,NSRect original,NSView *controlView,BOOL defaulted) {
   NSControlBorderShape shape=NSControlBorderShapeAutomatic;
   NSColor *bezelColor=nil;
   NSRect   face;
   CGFloat  radius;
   BOOL     pressed,on;
   NSColor *fill,*stroke;
   NSBezierPath *path;

   if([controlView isKindOfClass:[NSControl class]] && [(NSControl *)controlView cell]==cell)
    shape=[(NSControl *)controlView borderShape];
   if([controlView isKindOfClass:[NSButton class]] && [(NSButton *)controlView cell]==cell)
    bezelColor=[(NSButton *)controlView bezelColor];
   if(shape==NSControlBorderShapeAutomatic && bezelColor==nil)
    return NO;
   if(![cell isBordered] || !buttonFaceRect(cell,style,controlSize,original,controlView,&face,&radius))
    return NO;

   switch(shape){
    case NSControlBorderShapeCapsule:
     radius=MIN(NSWidth(face),NSHeight(face))/2;
     break;
    case NSControlBorderShapeRoundedRectangle:
     /* Atlas's push button corner, for a style whose own has none. */
     if(radius<=0)
      radius=5;
     radius=MIN(radius,MIN(NSWidth(face),NSHeight(face))/2);
     break;
    case NSControlBorderShapeCircle:{
      CGFloat side=MIN(NSWidth(face),NSHeight(face));

      face=NSMakeRect(NSMidX(face)-side/2,NSMidY(face)-side/2,side,side);
     }
     break;
    default:
     break;
   }
   if(shape==NSControlBorderShapeCircle)
    path=[NSBezierPath bezierPathWithOvalInRect:face];
   else if(radius>0)
    path=[NSBezierPath bezierPathWithRoundedRect:face xRadius:radius yRadius:radius];
   else
    path=[NSBezierPath bezierPathWithRect:face];

   pressed=([cell highlightsBy]&(NSPushInCellMask|NSChangeGrayCellMask)) && [cell isHighlighted];
   on=[cell state] && ([cell showsStateBy]&(NSChangeBackgroundCellMask|NSChangeGrayCellMask));
   if(bezelColor!=nil)
    fill=bezelColor;
   else if(defaulted && [cell isEnabled])
    fill=[NSColor controlAccentColor];
   else
    fill=_NSControlGray(1.0);
   if(![cell isEnabled])
    fill=[fill colorWithAlphaComponent:[fill alphaComponent]*0.5];
   else if(pressed)
    fill=[fill blendedColorWithFraction:0.20 ofColor:[NSColor blackColor]];
   else if(on)
    fill=[fill blendedColorWithFraction:0.15 ofColor:[NSColor blackColor]];
   stroke=(bezelColor!=nil || defaulted)?[fill blendedColorWithFraction:0.25 ofColor:[NSColor blackColor]]:_NSControlGray([cell isEnabled]?0.70:0.82);

   [fill setFill];
   [path fill];
   [stroke setStroke];
   [path setLineWidth:1];
   [path stroke];
   return YES;
}

/* A push button's frame, for a cell drawn with no view: an app with its own
   toolkit, painting its buttons itself. One built before API 25 gives a
   frame with the margin that push buttons had inside theirs until then,
   and clips what falls in it; the face goes inside. The margin is what
   such an app adds when it runs on API 25 (LibreOffice 26.8.4's
   vcl/osx/salnativewidgets.cxx, adjustPreTahoeBuildForTahoeNativeBounds:
   8 points at each side of a push button; for one of any height, 4 at
   each side, 1 above and 3 below). A button in a view has Atlas's measures
   in every layout profile. */
static NSRect bareButtonFrame(NSButtonCell *cell,NSRect frame,NSView *controlView) {
   if(controlView!=nil || ![cell isBordered] || _NSLayoutProfileCurrent()>=NSLayoutProfile25)
    return frame;
   if([cell bezelStyle]==NSRoundedBezelStyle && NSWidth(frame)>32)
    return NSInsetRect(frame,8,0);
   if([cell bezelStyle]==NSRegularSquareBezelStyle && NSWidth(frame)>16 && NSHeight(frame)>8)
    return NSMakeRect(NSMinX(frame)+4,NSMinY(frame)+3,NSWidth(frame)-8,NSHeight(frame)-4);
   return frame;
}

-(void)drawBezelWithFrame:(NSRect)frame inView:(NSView *)controlView {
   /* Return is the default button's key, whether or not the window was told. */
   BOOL defaulted=([[controlView window] defaultButtonCell] == self) || [_keyEquivalent isEqualToString:@"\r"];

   frame=bareButtonFrame(self,frame,controlView);
   NSRect original=frame;

   NSRect adjustment = [self getControlSizeAdjustment:[controlView isFlipped] ];
   frame.size.width -= adjustment.size.width;
   frame.size.height -= adjustment.size.height;
   frame.origin.x += adjustment.origin.x;
   frame.origin.y += adjustment.origin.y;

   if(drawShapedButtonFace(self,_bezelStyle,_controlSize,original,controlView,defaulted))
    return;

   switch(_bezelStyle){

    case NSDisclosureBezelStyle:
     break;

    /* Square, shadowless, textured and textured rounded: flat light faces
       with a thin border, as the reference platform draws them now;
       darker while pressed or on. */
    case NSRegularSquareBezelStyle:
    case NSShadowlessSquareBezelStyle:
    case NSTexturedSquareBezelStyle:
    case NSTexturedRoundedBezelStyle:
     if([self isBordered]){
      CGFloat radius=(_bezelStyle==NSShadowlessSquareBezelStyle)?0:(_bezelStyle==NSTexturedRoundedBezelStyle?5:4);
      CGFloat fill=(_bezelStyle==NSShadowlessSquareBezelStyle)?0.92:0.99;
      BOOL    pressed=([self highlightsBy]&(NSPushInCellMask|NSChangeGrayCellMask)) && [self isHighlighted];
      BOOL    on=[self state] && ([self showsStateBy]&(NSChangeBackgroundCellMask|NSChangeGrayCellMask));
      NSRect  face=NSInsetRect(original,1.5,1.5);
      NSBezierPath *path=radius>0?[NSBezierPath bezierPathWithRoundedRect:face xRadius:radius yRadius:radius]:
         [NSBezierPath bezierPathWithRect:face];

      if(![self isEnabled])
       fill=0.94;
      else if(pressed)
       fill=0.80;
      else if(on)
       fill=0.84;
      /* Atlas's greys: the dark appearance's in the dark. */
      [_NSControlGray(fill) setFill];
      [path fill];
      [_NSControlGray([self isEnabled]?0.66:0.82) setStroke];
      [path setLineWidth:1];
      [path stroke];
     }
     break;

    /* The help button: a round face with a question mark, as Atlas draws
       its controls (light, a thin border; darker while pressed). */
    case NSHelpButtonBezelStyle:{
      CGFloat       side=MIN(MIN(NSWidth(original),NSHeight(original)),22);
      NSRect        face=NSMakeRect(floor(NSMidX(original)-side/2)+0.5,floor(NSMidY(original)-side/2)+0.5,side-1,side-1);
      NSBezierPath *circle=[NSBezierPath bezierPathWithOvalInRect:face];
      BOOL          pressed=[self isHighlighted];
      NSDictionary *attributes=[NSDictionary dictionaryWithObjectsAndKeys:
         [NSFont boldSystemFontOfSize:floor(side*0.6)],NSFontAttributeName,
         [self isEnabled]?[NSColor controlTextColor]:[NSColor disabledControlTextColor],NSForegroundColorAttributeName,nil];
      NSSize        mark=[@"?" sizeWithAttributes:attributes];

      [_NSControlGray(pressed?0.84:1.0) setFill];
      [circle fill];
      [_NSControlGray(pressed?0.58:0.70) setStroke];
      [circle setLineWidth:1];
      [circle stroke];
      [@"?" drawAtPoint:NSMakePoint(floor(NSMidX(face)-mark.width/2),floor(NSMidY(face)-mark.height/2)) withAttributes:attributes];
     }
     break;

    /* Recessed: a grey rounded face while enabled, nothing when not;
       inline: a dark grey pill with a white title; round rect: a light
       grey face with a thin border (the reference platform's shades). */
    case NSRecessedBezelStyle:
     if([self isBordered] && [self isEnabled]){
      CGFloat height=MIN(NSHeight(original),20-_controlSize*3);
      NSRect  face=NSMakeRect(NSMinX(original)+2,floor(NSMidY(original)-height/2),NSWidth(original)-4,height);

      [[NSColor colorWithGenericGamma22White:[self isHighlighted]?0.47:0.57 alpha:1] setFill];
      [[NSBezierPath bezierPathWithRoundedRect:face xRadius:4 yRadius:4] fill];
     }
     break;

    case NSInlineBezelStyle:
     if([self isBordered]){
      CGFloat height=MIN(NSHeight(original),22-_controlSize*3);
      NSRect  face=NSMakeRect(NSMinX(original)+1,floor(NSMidY(original)-height/2),NSWidth(original)-2,height);
      CGFloat gray=![self isEnabled]?0.62:([self isHighlighted]?0.30:0.40);

      [[NSColor colorWithGenericGamma22White:gray alpha:1] setFill];
      [[NSBezierPath bezierPathWithRoundedRect:face xRadius:height/2 yRadius:height/2] fill];
     }
     break;

    case NSRoundRectBezelStyle:
     if([self isBordered]){
      /* The reference's height for the control size, even past a shorter
         frame, centered from the top (rounding down), flipped or not. */
      CGFloat height=18-_controlSize*2;
      CGFloat top=floor((NSHeight(original)-height)/2);
      CGFloat y=[controlView isFlipped]?NSMinY(original)+top:NSMaxY(original)-top-height;
      NSRect  face=NSInsetRect(NSMakeRect(NSMinX(original)+1,y,NSWidth(original)-2,height),0.5,0.5);
      NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:face xRadius:4 yRadius:4];

      [_NSControlGray([self isHighlighted]?0.78:0.87) setFill];
      [path fill];
      [_NSControlGray([self isEnabled]?0.45:0.70) setStroke];
      [path stroke];
     }
     break;

    default:
     if(![self isBordered]){
      [_NSGraphicsStyleForView(_controlView) drawUnborderedButtonInRect:frame defaulted:defaulted];
     }
     else {
      /* Atlas's push buttons: a face of one height for each control size,
         centered in the control, with no room kept for a shadow. */
      if(_bezelStyle==NSRoundedBezelStyle){
       CGFloat height=MIN(NSHeight(original),22-_controlSize*3);

       frame=NSInsetRect(original,2,0);
       frame.origin.y=floor(NSMidY(original)-height/2);
       frame.size.height=height;
      }
      if(([self highlightsBy]&NSPushInCellMask) && [self isHighlighted])
       [_NSGraphicsStyleForView(_controlView) drawPushButtonPressedInRect:frame];
      else if([self isVisuallyHighlighted])
       [_NSGraphicsStyleForView(_controlView) drawPushButtonHighlightedInRect:frame];
      else
       [_NSGraphicsStyleForView(_controlView) drawPushButtonNormalInRect:frame defaulted:defaulted];
     }
     break;
   }
}

-(void)drawImage:(NSImage *)image withFrame:(NSRect)rect inView:(NSView *)controlView {
   BOOL enabled=[self isEnabled]?YES:![self imageDimsWhenDisabled];
   /* A template image in the button's content tint color, when it has one. */
   if([controlView isKindOfClass:[NSButton class]] && [(NSButton *)controlView contentTintColor]!=nil)
    image=_NSImageTintedTemplate(image,[(NSButton *)controlView contentTintColor]);
   BOOL mixed=([self state]==NSMixedState)?YES:NO;

   CGContextRef ctx=[[NSGraphicsContext currentContext] graphicsPort];
   CGContextSaveGState(ctx);
   CGContextTranslateCTM(ctx,rect.origin.x,rect.origin.y);
   if([controlView isFlipped]){
    CGContextTranslateCTM(ctx,0,rect.size.height);
    CGContextScaleCTM(ctx,1,-1);
   }
   [_NSGraphicsStyleForView(controlView) drawButtonImage:image inRect:NSMakeRect(0,0,rect.size.width,rect.size.height) enabled:enabled mixed:mixed];
   CGContextRestoreGState(ctx);
}

-(NSRect)drawTitle:(NSAttributedString *)title withFrame:(NSRect)titleRect inView:(NSView *)controlView {
    BOOL defaulted=([[controlView window] defaultButtonCell]==self) || [_keyEquivalent isEqualToString:@"\r"];

    /* White on the accent-colored default button and on an inline pill;
       a button made in code with no bezel style set (0) has the same
       face as a rounded one, so the same title. */
    BOOL pressed=([self highlightsBy]&NSPushInCellMask) && [self isHighlighted];

    if([title length] && [self isBordered] &&
       (([self isEnabled] && (_bezelStyle==NSRoundedBezelStyle || _bezelStyle==0) && (defaulted || pressed)) ||
        _bezelStyle==NSInlineBezelStyle)){
     NSMutableAttributedString *white=[[title mutableCopy] autorelease];

     [white addAttribute:NSForegroundColorAttributeName value:[NSColor whiteColor] range:NSMakeRange(0,[white length])];
     title=white;
    }
    [title _clipAndDrawInRect:titleRect];

    /* Minkar: no dotted rectangle round the title of the control with
       the focus (Cocotron's): the reference draws none on buttons and
       pop-up buttons, which take the focus only with full keyboard
       access, and then as a ring round the whole control. */

    return titleRect; //FIXME: wrong value
}

// This function is duplicated in NSImageCell, consolidate
static NSSize scaledImageSizeInFrameSize(NSSize imageSize,NSSize frameSize,NSImageScaling scaling){

   switch(scaling){
    case NSImageScaleProportionallyDown:{
     float xscale=frameSize.width/imageSize.width;
     float yscale=frameSize.height/imageSize.height;
     float scale=MIN(1.0,MIN(xscale,yscale));

     imageSize.width*=scale;
     imageSize.height*=scale;

     return imageSize;
     }

    case NSImageScaleAxesIndependently:
     return frameSize;

    case NSImageScaleProportionallyUpOrDown:{
     float xscale=frameSize.width/imageSize.width;
     float yscale=frameSize.height/imageSize.height;
     float scale=MIN(xscale,yscale);

     imageSize.width*=scale;
     imageSize.height*=scale;

     return imageSize;
     }

    default:
    case NSImageScaleNone:
     return imageSize;
   }
}

-(void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)controlView {
/* This method gets the original button frame. We have to compensate for borders.
   There is some duplication of rect calculation which can be split out
 */
   BOOL defaulted=([[controlView window] defaultButtonCell] == self);
   NSRect adjustment = [self getControlSizeAdjustment:[controlView isFlipped] ];
   frame.size.width -= adjustment.size.width;
   frame.size.height -= adjustment.size.height;
   frame.origin.x += adjustment.origin.x;
   frame.origin.y += adjustment.origin.y;

   if(_bezelStyle==NSDisclosureBezelStyle)
    ;
   else if(![self isBordered]){
    if(defaulted)
     frame = NSInsetRect(frame,1,1);
   }
   else {
    frame=NSInsetRect(frame,2,2);
   }


   NSAttributedString *title=[self titleForHighlight];
   NSImage            *image=[self imageForHighlight];
   BOOL                enabled=[self isEnabled]?YES:![self imageDimsWhenDisabled];
   BOOL                mixed=([self state]==NSMixedState)?YES:NO;
    NSRect             imageRect = [self imageRectForBounds: frame];
    NSSize              imageSize=imageRect.size;
   NSPoint             imageOrigin=imageRect.origin;
   NSSize              titleSize=[title size];
    NSRect              titleRect=[self titleRectForBounds:frame];
   BOOL                drawImage=YES,drawTitle=YES;
   NSCellImagePosition imagePosition=[self imagePosition];

   if([self isTransparent])
    return;

// it doesnt actually change the image pos in the button but it draws like this
   if([self bezelStyle]==NSDisclosureBezelStyle)
    imagePosition=NSImageOnly;

   imageSize=scaledImageSizeInFrameSize(imageSize,frame.size,[self imageScaling]);

   imageOrigin.x+=floor((frame.size.width-imageSize.width)/2);
   imageOrigin.y+=floor((frame.size.height-imageSize.height)/2);

   titleRect.origin.y+=floor((titleRect.size.height-titleSize.height)/2);
   titleRect.size.height=titleSize.height;

    switch(imagePosition){

    case NSNoImage:
     drawImage=NO;
     break;

    case NSImageOnly:
     drawTitle=NO;
     break;

    case NSImageLeft:
     if([self _isToggleLayout]){
      /* The box in the middle of its 18-point square; titleRect is
         already 20 points in. */
      imageSize=[[[self controlView] graphicsStyle] sizeOfButtonImage:image enabled:enabled mixed:mixed];
      imageOrigin.x=frame.origin.x+floor((18-imageSize.width)/2);
      imageOrigin.y=frame.origin.y+floor((frame.size.height-imageSize.height)/2);
      break;
     }
     imageOrigin.x=frame.origin.x+kImageMargin;
     titleRect.origin.x+=imageSize.width+4;
     titleRect.size.width-=imageSize.width+4;
     break;

    case NSImageRight:
     imageOrigin.x=frame.origin.x+(frame.size.width-imageSize.width)-kImageMargin;
     titleRect.size.width-=(imageSize.width+4);
     break;

    case NSImageBelow:
     imageOrigin.y=frame.origin.y;
     titleRect.origin.y+=imageSize.height;
     imageOrigin.y = MAX(frame.origin.y, imageOrigin.y);
     titleRect.origin.y = MIN(frame.origin.y + frame.size.height - titleRect.size.height, titleRect.origin.y);
     break;

    case NSImageAbove:
     imageOrigin.y=frame.origin.y+(frame.size.height-imageSize.height);
     titleRect.origin.y-=imageSize.height;
     imageOrigin.y = MIN(frame.origin.y + frame.size.height - imageSize.height, imageOrigin.y);
     titleRect.origin.y = MAX(frame.origin.y, titleRect.origin.y);
     break;

    case NSImageOverlaps:
     break;
   }

   /* The image next to the title (NSButton's imageHugsTitle): the two as
      one, the image, a 4-point gap and as much of the title as fits,
      placed in the frame as the cell's alignment says. */
   if(drawImage && drawTitle && [title length]>0 && ![self _isToggleLayout] &&
      (imagePosition==NSImageLeft || imagePosition==NSImageRight) &&
      [controlView isKindOfClass:[NSButton class]] && [(NSButton *)controlView imageHugsTitle]){
    CGFloat room=frame.size.width-2*kImageMargin;
    CGFloat textWidth=MAX(0,MIN(ceil(titleSize.width),room-imageSize.width-4));
    CGFloat width=imageSize.width+4+textWidth;
    CGFloat left;

    switch([self alignment]){
     case NSRightTextAlignment:
      left=NSMaxX(frame)-kImageMargin-width;
      break;
     case NSCenterTextAlignment:
      left=frame.origin.x+floor((frame.size.width-width)/2);
      break;
     default:
      left=frame.origin.x+kImageMargin;
      break;
    }
    if(imagePosition==NSImageLeft){
     imageOrigin.x=left;
     titleRect.origin.x=left+imageSize.width+4;
    }
    else {
     titleRect.origin.x=left;
     imageOrigin.x=left+textWidth+4;
    }
    titleRect.size.width=textWidth;
   }

   if(![self isBordered]){
    if([self isVisuallyHighlighted]){
     [[NSColor whiteColor] setFill];
     NSRectFill(frame);
    }
   }

   const BOOL isTextured=(_bezelStyle == NSTexturedSquareBezelStyle || _bezelStyle == NSTexturedRoundedBezelStyle);

   if([self isBordered] && !isTextured){
    if(([self highlightsBy]&NSPushInCellMask) && [self isHighlighted]){
     imageOrigin.x+=1;
     imageOrigin.y+=[controlView isFlipped]?1:-1;
     titleRect.origin.x+=1;
     titleRect.origin.y+=[controlView isFlipped]?1:-1;
    }
   }

   if(drawImage){
    NSRect rect=NSMakeRect(imageOrigin.x,imageOrigin.y,imageSize.width,imageSize.height);
    [self drawImage:image withFrame:rect inView:controlView];
   }

   if(drawTitle){
    if (isTextured && [title length]) {
// FIXME: use shadow in attributed string and implement shadow text drawing
        const BOOL pressed=[self state] && ([self showsStateBy] & NSChangeBackgroundCellMask);
        /* Dark on the light faces, light on the dark appearance's. */
        const BOOL dark = _NSSystemAppearanceIsDark();
        const CGFloat fgGray = (pressed != dark) ? 0.98 : 0.0;
        const CGFloat fgGrayDisabled = 0.5;
        const CGFloat shadowGray = (pressed != dark) ? 0.07 : 0.93;
        const CGFloat shadowAlpha = ([self isHighlighted]) ? 0.15 : 0.25;
        NSString *baseTitle = [NSString stringWithString:[title string]];
        NSMutableDictionary *shadowAttrs = [[[title attributesAtIndex:0 effectiveRange:NULL] mutableCopy] autorelease];

        if (titleRect.origin.y > frame.origin.y+1) {  // only draw the shadow if it doesn't come too close to the edge
            [shadowAttrs setObject:[NSColor colorWithDeviceRed:shadowGray green:shadowGray blue:shadowGray alpha:shadowAlpha]
                        forKey:NSForegroundColorAttributeName];

            NSAttributedString *shadowTitle = [[[NSAttributedString alloc] initWithString:baseTitle attributes:shadowAttrs] autorelease];
            NSRect shadowRect = NSOffsetRect(titleRect, 0, 1);

            [shadowTitle _clipAndDrawInRect:shadowRect];
        }

        NSMutableDictionary *fgAttrs = [[shadowAttrs mutableCopy] autorelease];
        if ([self isEnabled])
            [fgAttrs setObject:[NSColor colorWithDeviceRed:fgGray green:fgGray blue:fgGray alpha:1.0] forKey:NSForegroundColorAttributeName];
        else
            [fgAttrs setObject:[NSColor colorWithDeviceRed:fgGrayDisabled green:fgGrayDisabled blue:fgGrayDisabled alpha:1.0] forKey:NSForegroundColorAttributeName];
        title = [[[NSAttributedString alloc] initWithString:baseTitle attributes:fgAttrs] autorelease];
    }

    [self drawTitle:title withFrame:titleRect inView:controlView];
     }
     }

-(NSSize)cellSize  {
   NSSize              result=NSMakeSize(0,0);
   NSAttributedString *title=[self attributedTitle];
    NSImage            *image=[self _sizedImage:[self image]];
    BOOL                enabled=[self isEnabled]?YES:![self imageDimsWhenDisabled];
    BOOL                mixed=([self state]==NSMixedState)?YES:NO;
   NSSize              imageSize,titleSize;

   if(image==nil)
    imageSize=NSMakeSize(0,0);
   else if(_controlView)
    imageSize=[_NSGraphicsStyleForView(_controlView) sizeOfButtonImage:image enabled:enabled mixed:mixed];
    else
    imageSize=[image size];

    if(title==nil) {
        titleSize=NSMakeSize(0,0);
    }else {
        titleSize=[title size];
   }
   /* A check box or radio button: its 18-point square, the title 20 points
      in and 2 after it (the reference's: 18 high for a 13-point title). */
   if([self _isToggleLayout])
    return NSMakeSize(([title length]==0)?22:ceil(22+titleSize.width),MAX(18,[self _toggleLineHeight]+2));
   switch([self imagePosition]){

    case NSNoImage:
     result=titleSize;
     break;

    case NSImageOnly:
     result=imageSize;
     break;

    case NSImageLeft:
    case NSImageRight:
     result.width=imageSize.width+4+titleSize.width;
     result.height=MAX(imageSize.height,titleSize.height);
     break;

    case NSImageBelow:
    case NSImageAbove:
     result.width=MAX(imageSize.width,titleSize.width);
     result.height=imageSize.height+4+titleSize.height;
     break;

    case NSImageOverlaps:
     result.width=MAX(imageSize.width,titleSize.width);
     result.height=MAX(imageSize.height,titleSize.height);
     break;
    }

    // Add some margin
    result.width += 4;
    if( [self isBordered] || [self isBezeled] ){
        result.width += 4;
        result.height += 4;
    }

    NSRect adjustment = [self getControlSizeAdjustment:NO];
    result.width += adjustment.size.width;
    result.height += adjustment.size.height;

    return result;
}

-(void)drawWithFrame:(NSRect)frame inView:(NSView *)control {
   _controlView=control;

   if([self isTransparent])
    return;

   [self drawBezelWithFrame:frame inView:control];
   [self drawInteriorWithFrame:frame inView:control];
}

-(void)performClick:sender {
   if([_controlView respondsToSelector:@selector(performClick:)])
    [_controlView performSelector:@selector(performClick:) withObject:sender];
}

-(void)mouseEntered:(NSEvent *)event {
   NSUnimplementedMethod();
}

-(void)mouseExited:(NSEvent *)event {
   NSUnimplementedMethod();
}

/* Minkar: a bordered button's ring follows its bezel, rounded as drawn. */
-(void)drawFocusRingMaskWithFrame:(NSRect)cellFrame inView:(NSView *)controlView {
   NSRect frame=bareButtonFrame(self,[self focusRingMaskBoundsForFrame:cellFrame inView:controlView],controlView);

   if(![self isBordered]){
    NSRectFill(frame);
    return;
   }
   CGFloat radius=MIN(4,MIN(frame.size.width,frame.size.height)/2);
   [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame,1,1) xRadius:radius yRadius:radius] fill];
}

@end
