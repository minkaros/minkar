/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTextView.h>
#import <AppKit/NSTextFieldCell.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSStringDrawer.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSObject+BindingSupport.h>
#import <AppKit/NSRaise.h>

@implementation NSTextFieldCell

-(void)encodeWithCoder:(NSCoder *)coder {
   NSUnimplementedMethod();
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;

    _drawsBackground=[keyed decodeBoolForKey:@"NSDrawsBackground"];
    _backgroundColor=[[keyed decodeObjectForKey:@"NSBackgroundColor"] retain];
    _textColor=[[keyed decodeObjectForKey:@"NSTextColor"] retain];
    _bezelStyle=[keyed decodeIntegerForKey:@"NSTextBezelStyle"];
    _placeholder=[[keyed decodeObjectForKey:@"NSPlaceholderString"] retain];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class],[coder class]];
   }

   return self;
}

-initTextCell:(NSString *)string {
  [super initTextCell:string];
  // default for _isBezeled=NO;
  return self;
}

// Override NSCell behavior of creating an image/null type cell
-init {
   return [self initTextCell:@""];
}

-(void)dealloc {
   [_backgroundColor release];
   [_textColor release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
    NSTextFieldCell *cell = [super copyWithZone:zone];

    cell->_backgroundColor=[_backgroundColor copy];
    cell->_textColor=[_textColor copy];

    return cell;
}

-(NSCellType)type {
   return NSTextCellType;
}

/* Minkar: textBackgroundColor when none is set, as on the reference. */
-(NSColor *)backgroundColor {
   return (_backgroundColor!=nil)?_backgroundColor:[NSColor textBackgroundColor];
}

/* Minkar: controlTextColor when none is set, as on the reference. */
-(NSColor *)textColor {
   return (_textColor!=nil)?_textColor:[NSColor controlTextColor];
}

-(BOOL)drawsBackground {
   return _drawsBackground;
}

-(NSTextFieldBezelStyle)bezelStyle {
   return _bezelStyle;
}

-(NSString *)placeholderString {
   if([_placeholder isKindOfClass:[NSString class]])
    return _placeholder;

   return nil;
}

-(NSAttributedString *)placeholderAttributedString {
   if([_placeholder isKindOfClass:[NSAttributedString class]])
    return _placeholder;

   return nil;
}

-(void)setBackgroundColor:(NSColor *)color {
   color=[color retain];
   [_backgroundColor release];
   _backgroundColor=color;
}

-(void)setTextColor:(NSColor *)color {
   color=[color retain];
   [_textColor release];
   _textColor=color;
}

-(void)setDrawsBackground:(BOOL)flag {
   _drawsBackground=flag;
}

/* Minkar: the field editor in the cell's text color (the controls' text
   color unless one is set: light in the dark), for the text, what is
   typed and the insertion point. It kept its own black while editing,
   and the text turned light only when the field was left. */
-(NSText *)setUpFieldEditorAttributes:(NSText *)editor {
   NSColor *color=[self textColor];

   editor=[super setUpFieldEditorAttributes:editor];
   if(color!=nil && ![self allowsEditingTextAttributes]){
    [editor setTextColor:color];
    if([editor isKindOfClass:[NSTextView class]]){
     NSTextView          *view=(NSTextView *)editor;
     NSMutableDictionary *typing=[NSMutableDictionary dictionaryWithDictionary:[view typingAttributes]];

     [typing setObject:color forKey:NSForegroundColorAttributeName];
     [view setTypingAttributes:typing];
     [view setInsertionPointColor:color];
    }
   }
   return editor;
}

-(void)setBezelStyle:(NSTextFieldBezelStyle)value {
   _bezelStyle=value;
}

-(void)setPlaceholderString:(NSString *)value {
   value=[value copy];
   [_placeholder release];
   _placeholder=value;
}

-(void)setPlaceholderAttributedString:(NSAttributedString *)value {
   value=[value copy];
   [_placeholder release];
   _placeholder=value;
}

// titleRectForBounds is not used for generating the value rect in a text field
-(NSRect)_valueRectForBounds:(NSRect)rect {
   if([self isBezeled]){

    switch([self bezelStyle]){
     default:
     case NSTextFieldSquareBezel:
    rect=NSInsetRect(rect,3,3);
      break;

     case NSTextFieldRoundedBezel:;
      CGFloat radius=rect.size.height/2;
      rect=NSInsetRect(rect,radius,3);
      break;
    }
   }
   else if([self isBordered])
    rect=NSInsetRect(rect,2,2);
   else
    rect=NSInsetRect(rect,2,0);

   return rect;
}

-(NSRect)titleRectForBounds:(NSRect)rect {
   return [self _valueRectForBounds:rect];
}

-(NSRect)drawingRectForBounds:(NSRect)rect {
   return [self _valueRectForBounds:rect];
}

-(NSAttributedString *)attributedStringValue {
   if([_objectValue isKindOfClass:[NSAttributedString class]]){
    if(_textColor==nil)
     return _objectValue;
    else {
     NSMutableAttributedString *result=[[_objectValue mutableCopy] autorelease];

     [result addAttribute:NSForegroundColorAttributeName value:_textColor range:NSMakeRange(0,[result length])];

     return result;
    }
   }
   else {
    NSMutableDictionary *attributes=[NSMutableDictionary dictionary];
    NSMutableParagraphStyle *paraStyle=[[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
    NSFont              *font=[self font];

    if(font!=nil)
     [attributes setObject:font forKey:NSFontAttributeName];

    /* Always a color: none drew in the context's current one (a combo
       box's bezel gray). */
    if([self isEnabled]){
     NSColor *color=(_textColor!=nil)?_textColor:[NSColor controlTextColor];

     /* On a dark background (a selected, emphasized table row) the
        standard text colors draw light, as on the reference. */
     if([self backgroundStyle]==NSBackgroundStyleDark &&
        ([color isEqual:[NSColor controlTextColor]] || [color isEqual:[NSColor textColor]] || [color isEqual:[NSColor labelColor]]))
      color=[NSColor alternateSelectedControlTextColor];
     [attributes setObject:color forKey:NSForegroundColorAttributeName];
    }
    else {
     [attributes setObject:[NSColor disabledControlTextColor]
                     forKey:NSForegroundColorAttributeName];
    }

#if 0
    if([self drawsBackground]/* && ![self isBezeled]*/){
     NSColor *color=[self backgroundColor];
     [attributes setObject:color
                    forKey:NSBackgroundColorAttributeName];
    }
#endif

    [paraStyle setLineBreakMode:_lineBreakMode];
    [paraStyle setAlignment:_textAlignment];
    [attributes setObject:paraStyle forKey:NSParagraphStyleAttributeName];

    return [[[NSAttributedString alloc] initWithString:[self stringValue] attributes:attributes] autorelease];
   }
}

-(CGFloat)_lineHeight {
   NSFont *font=[self font];

   return font?ceil([font ascender]-[font descender]+[font leading]):0;
}

-(NSSize)cellSize
{
    NSSize size = [[self attributedStringValue] size];

    /* A line is the font's ascender and descender rounded up, as on the
       reference (11 point text 14, 13 point 16); the text system rounds
       it to the nearest point. */
    size.height = MAX(ceil(size.height), [self _lineHeight]);

    if([self isBezeled])
    {
        size.width += 6;
        size.height += 6;
    }
    else if([self isBordered])
    {
        size.width += 4;
        size.height += 4;
    }
    else
    {
        size.width += 4;
    }
    return size;
}

/* A wrapping cell breaks its text at the width given, and is as tall as
   that makes it. As in the text system, no width (or height) is no limit:
   TextMate sizes its find field from its bounds before a layout pass has
   given it any, and its text wrapped at every character. */
-(NSSize)cellSizeForBounds:(NSRect)rect {
   NSSize single=[self cellSize];

   if(rect.size.width<=0)
    rect.size.width=CGFLOAT_MAX;
   if(rect.size.height<=0)
    rect.size.height=CGFLOAT_MAX;

   if(![self wraps] || [self usesSingleLineMode] || rect.size.width>=single.width)
    return NSMakeSize(MIN(rect.size.width,single.width),MIN(rect.size.height,single.height));

   CGFloat lineHeight=[[self attributedStringValue] size].height;
   CGFloat roundedLine=MAX(ceil(lineHeight),[self _lineHeight]);
   NSSize padding=NSMakeSize(single.width-[[self attributedStringValue] size].width,
                             single.height-roundedLine);
   NSRect text=[[self attributedStringValue] boundingRectWithSize:NSMakeSize(MAX(rect.size.width-padding.width,1),CGFLOAT_MAX)
      options:NSStringDrawingUsesLineFragmentOrigin];
   /* Each line a whole number of points tall, as on the reference (two
      lines of 11 point text 28). */
   CGFloat lines=(lineHeight>0)?MAX(1,round(NSHeight(text)/lineHeight)):1;

   return NSMakeSize(MIN(rect.size.width,ceil(NSWidth(text))+padding.width),
                     MIN(rect.size.height,lines*roundedLine+padding.height));
}

-(void)editWithFrame:(NSRect)frame inView:(NSView *)view editor:(NSText *)editor delegate:(id)delegate event:(NSEvent *)event {
   frame=[self titleRectForBounds:frame];
   [super editWithFrame:frame inView:view editor:editor delegate:delegate event:event];
}

-(void)selectWithFrame:(NSRect)frame inView:(NSView *)view editor:(NSText *)editor delegate:(id)delegate start:(NSInteger)location length:(NSInteger)length {
   frame=[self titleRectForBounds:frame];
   [super selectWithFrame:frame inView:view editor:editor delegate:delegate start:location length:length];
}

-(void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)control {
   NSRect titleRect=[self titleRectForBounds:frame];

   NSAttributedString *drawValue=[self attributedStringValue];

   if([drawValue length]==0 && [_placeholder length]>0){
    if([_placeholder isKindOfClass:[NSAttributedString class]])
      drawValue=_placeholder;
    else if([_placeholder isKindOfClass:[NSString class]]){
     NSMutableAttributedString *placeString=[[drawValue mutableCopy] autorelease];
     [[placeString mutableString] setString:_placeholder];
     [placeString addAttribute:NSForegroundColorAttributeName value:[NSColor disabledControlTextColor] range:NSMakeRange(0,[placeString length])];
     drawValue=placeString;
}
   }
    [drawValue _clipAndDrawInRect:titleRect truncatingTail: _lineBreakMode > NSLineBreakByClipping];
}

static void drawRoundedBezel(CGContextRef context,CGRect frame){
   CGFloat radius=frame.size.height/2;

   CGContextBeginPath(context);
   CGContextAddArc(context,CGRectGetMaxX(frame)-radius,CGRectGetMinY(frame)+radius,radius,M_PI_2,M_PI_2*3,YES);
   CGContextAddArc(context,CGRectGetMinX(frame)+radius,CGRectGetMinY(frame)+radius,radius,M_PI_2*3,M_PI_2,YES);
   CGContextClosePath(context);
   CGContextFillPath(context);
}

-(void)drawWithFrame:(NSRect)frame inView:(NSView *)control {
   NSRect backRect=[self drawingRectForBounds:frame];

   _controlView=control;

   if([self isBezeled]){
    switch([self bezelStyle]){
     default:
     case NSTextFieldSquareBezel:
    [_NSGraphicsStyleForView(control) drawTextFieldBorderInRect:frame bezeledNotLine:YES];
    backRect=NSInsetRect(backRect,-1,-1);
      break;

     /* A rounded field with a thin border (search fields). */
     case NSTextFieldRoundedBezel:{
      NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame,0.5,0.5) xRadius:5 yRadius:5];

      [([self isEnabled]?[NSColor textBackgroundColor]:_NSControlGray(0.97)) setFill];
      [path fill];
      /* Atlas's grey for a line: the dark appearance's (or a theme's) too. */
      [_NSControlGray(0.74) setStroke];
      [path stroke];
     }
      break;
   }

   }
   else {
    if([self isBordered]){
     [_NSGraphicsStyleForView(control) drawTextFieldBorderInRect:frame bezeledNotLine:NO];
     backRect=NSInsetRect(backRect,-1,-1);
    }
   }

   if([self drawsBackground]){
    if(!([self isBezeled] && [self bezelStyle]==NSTextFieldRoundedBezel)){
    NSColor *color=[self backgroundColor];

    [color setFill];
    NSRectFill(backRect);
   }
   }

   [self drawInteriorWithFrame:frame inView:control];
}

@end

@implementation NSTextFieldCell (Bindings)

- (CGFloat) _fontSize {
    return [_font pointSize];
}
- (void) _setFontSize:(CGFloat)fontSize {
    NSString *fontName = [_font fontName];
    [self setFont:[NSFont fontWithName:fontName
                                  size:fontSize]];
}
/* The other font bindings: the name, bold and italic. */
- (NSString*) _fontName {
    return [_font fontName];
}
- (void) _setFontName:(NSString*)name {
    NSFont *font = name ? [NSFont fontWithName:name size:[_font pointSize]] : nil;

    if (font)
        [self setFont:font];
}
- (BOOL) _hasFontTrait:(NSFontTraitMask)trait {
    return _font != nil && ([[NSFontManager sharedFontManager] traitsOfFont:_font] & trait) != 0;
}
- (void) _setFontTrait:(NSFontTraitMask)trait to:(BOOL)on {
    NSFontManager *manager = [NSFontManager sharedFontManager];

    if (_font == nil || [self _hasFontTrait:trait] == on)
        return;
    [self setFont:on ? [manager convertFont:_font toHaveTrait:trait]
                     : [manager convertFont:_font toNotHaveTrait:trait]];
}
- (BOOL) _fontBold {
    return [self _hasFontTrait:NSBoldFontMask];
}
- (void) _setFontBold:(BOOL)on {
    [self _setFontTrait:NSBoldFontMask to:on];
}
- (BOOL) _fontItalic {
    return [self _hasFontTrait:NSItalicFontMask];
}
- (void) _setFontItalic:(BOOL)on {
    [self _setFontTrait:NSItalicFontMask to:on];
}
- (NSString*) _fontFamilyName {
    return [_font familyName];
}
- (void) _setFontFamilyName:(NSString*)familyName {
    if (!familyName) {
        return;
    }

    CGFloat currentSize = [_font pointSize];
    [self setFont:[NSFont fontWithName:familyName
                                   size:currentSize]];
}

@end
