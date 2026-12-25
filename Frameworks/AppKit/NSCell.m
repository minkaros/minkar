/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <sys/param.h>
#import <AppKit/NSCell.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSClipView.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSRaise.h>

#import <Foundation/NSLocale.h>
#import <Foundation/NSNumberFormatter.h>
#import "NSCellUndoManager.h"
#import <AppKit/NSTextView.h>
#import "NSAccessibilityServer.h"

/* Minkar: a cell tells its control view it changed. A view that is not a
   control (a table's header view, for its columns' header cells) has no
   updateCell:, and is redrawn instead. */
static void cellChanged(NSCell *cell){
   NSView *view=[cell controlView];

   if([view respondsToSelector:@selector(updateCell:)])
    [(NSControl *)view updateCell:cell];
   else
    [view setNeedsDisplay:YES];
}

@implementation NSCell

#pragma mark -
#pragma mark Class Methods

+(NSFocusRingType)defaultFocusRingType {
   return NSFocusRingTypeExterior;
}

+ (NSMenu *)defaultMenu
{
   return nil;
}

+(BOOL)prefersTrackingUntilMouseUp
{
   return NO;
}

#pragma mark -

-(void)encodeWithCoder:(NSCoder *)coder {
   NSUnimplementedMethod();
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    int                flags=[keyed decodeIntForKey:@"NSCellFlags"];
    int                flags2=[keyed decodeIntForKey:@"NSCellFlags2"];
    id                 check;

       // These flags are big endian so the first flag is over on the left of the int
       _state           = (flags & 0x80000000) ? NSOnState : NSOffState;
       _isHighlighted   = (flags & 0x40000000) ? YES : NO;
       _isEnabled       = (flags & 0x20000000) ? NO : YES;  // "disabled" in Cocoa
       _isEditable      = (flags & 0x10000000) ? YES : NO;
       _cellType        = (flags & 0x0C000000) >> 26;

       // vCentered     = (flags & 0x02000000)
       // hCentered     = (flags & 0x01000000)

       _isBordered      = (flags & 0x00800000) ? YES : NO;
       _isBezeled       = (flags & 0x00400000) ? YES : NO;
       _isSelectable    = (flags & 0x00200000) ? YES : NO;
       _isScrollable    = (flags & 0x00100000) ? YES : NO;
       // _wraps        = (flags & 0x00100000) ? NO : YES; // ! scrollable, use lineBreakMode ?

       // 0x00080000 = continuous
       // 0x00040000 = action on mouse down
       // 0x00000100 = action on mouse drag
       _isContinuous    = (flags & 0x00080100) ? YES : NO;

       //actOnMouseDown = (flags & 0x00040000)
       //isLeaf         = (flags & 0x00020000)

       // invObjectVal  = (flags & 0x00010000)
       _hasValidObjectValue = YES;

       // invalidFont   = (flags & 0x00008000)
       // cellReserved1 = (flags & 0x00001800)
       // singleLineMode= (flags & 0x00000400)
       // actOnMouseDrag= (flags & 0x00000100)
       // isLoaded      = (flags & 0x00000080)
       // truncLastLine = (flags & 0x00000040)
       // dontActOnMsUp = (flags & 0x00000020)
       // isWhite       = (flags & 0x00000010)
       // userKeyEquiv  = (flags & 0x00000008)
       // showsFirstResp= (flags & 0x00000004)

       _focusRingType   = (flags & 0x00000003);

       // Now for flags2 - the layout of these flags seems to be more
       // random. So the best way to find out which bit(s) you need is
       // to diff a xib file before and after you make the change you're
       // trying to support (i.e. check a checkbox) and convert the decimal
       // NSCellFlags2 value to hex
       // wasSelectable = (flags2 & 0x80000000)

       _isRichText        = (flags2 & 0x40000000) ? YES : NO;

       // importsGraph  = (flags2 & 0x10000000)

       _textAlignment   = (flags2 & 0x1c000000) >> 26;

       // layoutDirRTL  = (flags2 & 0x01000000)
       _writingDirection=NSWritingDirectionNatural;

       // backgrdStyle  = (flags2 & 0x00c00000) >> 21;
       // cellReserved  = (flags2 & 0x003c0000)
       _refusesFirstResponder = (flags2 & 0x02000000) ? YES : NO;
       _allowsMixedState= (flags2 & 0x01000000) ? YES : NO;

       // inMixedState  = (flags2 & 0x00800000)

       _sendsActionOnEndEditing = (flags2 &0x00400000) ? YES : NO;

       // Odd this isn't in flags - it's near other items in flags in the Cocoa struct from which these are derived.
       _lineBreakMode   = (flags2 & 0x00000600) >> 9 & 0x7;
       _controlSize     = (flags2 & 0x000E0000) >> 17;


    _objectValue=[[keyed decodeObjectForKey:@"NSContents"] retain];
    check=[keyed decodeObjectForKey:@"NSNormalImage"];
    if([check isKindOfClass:[NSImage class]])
     _image=[check retain];
    else if([check isKindOfClass:[NSFont class]])
     _font=[check retain];

    check=[keyed decodeObjectForKey:@"NSSupport"];
    if([check isKindOfClass:[NSFont class]])
     _font=[check retain];

   [self setFormatter:[keyed decodeObjectForKey:@"NSFormatter"]];

    if (_font==nil)
       _font=[[NSFont userFontOfSize:16 - _controlSize*2] retain];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class],[coder class]];
   }
   return self;
}

-initTextCell:(NSString *)string {
   _focusRingType=[[self class] defaultFocusRingType];
   _state=NSOffState;
   _font=[[NSFont userFontOfSize:0] retain];
   _objectValue=[string copy];
   _image=nil;
   _cellType=NSTextCellType;
   _isEnabled=YES;
   _isEditable=NO;
   _isSelectable=NO;
   _isBordered=NO;
   _isBezeled=NO;
   _isHighlighted=NO;
   _refusesFirstResponder=NO;
   _lineBreakMode=NSLineBreakByWordWrapping;
    _hasValidObjectValue = YES;
   return self;
}

-initImageCell:(NSImage *)image {
   _focusRingType=[[self class] defaultFocusRingType];
   _state=NSOffState;
   _font=nil;
   _objectValue=nil;
   _image=[image retain];
   _cellType=NSImageCellType;
   _isEnabled=YES;
   _isEditable=NO;
   _isSelectable=NO;
   _isBordered=NO;
   _isBezeled=NO;
   _isHighlighted=NO;
   _refusesFirstResponder=NO;
   _lineBreakMode=NSLineBreakByWordWrapping;
    _hasValidObjectValue = YES;
   return self;
}

-init {
   return [self initImageCell:nil];
}

-(void)dealloc {
   [_font release];
   [_objectValue release];
   [_image release];
   [_formatter release];
   [_representedObject release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   NSCell *copy=NSCopyObject(self,0,zone);

   copy->_font=[_font retain];
   copy->_objectValue=[_objectValue copy];
   copy->_image=[_image retain];
   copy->_formatter=[_formatter retain];
   copy->_representedObject=[_representedObject retain];

   return copy;
}

-(NSView *)controlView {
   return nil;
}

-(NSCellType)type {
   return _cellType;
}

-(NSControlStateValue)state {
   if (_allowsMixedState) {
      if (_state < 0)
         return -1;
      else if (_state > 0)
         return 1;
      else
         return 0;
   }
   else
      return (abs(_state) > 0) ? 1 : 0;
}

-target {
   return nil;
}

-(SEL)action {
   return NULL;
}

-(NSInteger)tag {
   return -1;
}

-(NSInteger)entryType {
   return _entryType;
}

-(id)formatter {
    return _formatter;
}

-(NSFont *)font {
   return _font;
}

-(NSImage *)image {
   return _image;
}

-(NSTextAlignment)alignment {
   return _textAlignment;
}

-(NSLineBreakMode)lineBreakMode {
   return _lineBreakMode;
}

-(NSWritingDirection)baseWritingDirection {
   return _writingDirection;
}

-(BOOL)wraps {
   return (_lineBreakMode==NSLineBreakByWordWrapping || _lineBreakMode==NSLineBreakByCharWrapping)?YES:NO;
}

-(NSString *)title {
    return [self stringValue];
}

-(BOOL)isEnabled {
   return _isEnabled;
}

-(BOOL)isEditable {
   return _isEditable;
}

-(BOOL)isSelectable {
   return _isSelectable;
}

-(BOOL)isScrollable {
   return _isScrollable;
}

-(BOOL)isBordered {
   return _isBordered;
}

-(BOOL)isBezeled {
   return _isBezeled;
}

-(BOOL)isContinuous {
   return _isContinuous;
}

-(BOOL)showsFirstResponder {
   return _showsFirstResponder;
}

-(BOOL)refusesFirstResponder {
   return _refusesFirstResponder;
}

/* The color a highlighted cell is drawn on: the selection's, emphasized
   while its view is first responder in the key window. */
-(NSColor *)highlightColorWithFrame:(NSRect)frame inView:(NSView *)view {
   NSWindow *window=[view window];
   BOOL      emphasized=[window isKeyWindow] && [window firstResponder]==view;

   return emphasized?[NSColor alternateSelectedControlColor]:[NSColor secondarySelectedControlColor];
}

-(BOOL)isHighlighted {
   return _isHighlighted;
}

-(BOOL)hasValidObjectValue
{
    return _hasValidObjectValue;
}

/*
 "Returns the receiver's object value, or nil if a valid object has not been associated with the receiver."
 */
-objectValue {
    if (_hasValidObjectValue) {
        return _objectValue;
    } else {
        return nil;
    }
}

-(NSString *)stringValue {
    NSString *formatted;
    if (_formatter != nil)
        if ((formatted = [_formatter stringForObjectValue:_objectValue])!=nil)
          return formatted;
    if([_objectValue isKindOfClass:[NSAttributedString class]])
     return [_objectValue string];
    else if([_objectValue isKindOfClass:[NSString class]])
     return _objectValue;

    if([_objectValue respondsToSelector:@selector(descriptionWithLocale:)])
        return [_objectValue descriptionWithLocale:[NSLocale currentLocale]];
    else if([_objectValue respondsToSelector:@selector(description)])
        return [_objectValue description];
    else
        return @"";
}

-(int)intValue {
   NSString *objString = ([_objectValue isKindOfClass:[NSAttributedString class]]) ? [_objectValue string] : (NSString *)_objectValue;
   if([objString isKindOfClass:[NSString class]])
   {
      int i = 0;
      [[NSScanner localizedScannerWithString:objString] scanInt:&i];
      return i;
   }
   else
      return [_objectValue intValue];
}

-(float)floatValue {
   if (_objectValue == nil) {
      // [nil someFloatMethod] doesn't return 0.f on Cocotron - tmp fix until the runtime is fixed
      return 0.f;
   }
   NSString *objString = ([_objectValue isKindOfClass:[NSAttributedString class]]) ? [_objectValue string] : (NSString *)_objectValue;
   if([objString isKindOfClass:[NSString class]])
   {
      float f = 0.0;
      [[NSScanner localizedScannerWithString:objString] scanFloat:&f];
      return f;
   }
   else {
      return [_objectValue floatValue];
   }
}

-(double)doubleValue {
   if (_objectValue == nil) {
      // [nil someDoubleMethod] doesn't return 0. on Cocotron - tmp fix until the runtime is fixed
      return 0.;
   }

   NSString *objString = ([_objectValue isKindOfClass:[NSAttributedString class]]) ? [_objectValue string] : (NSString *)_objectValue;
   if([objString isKindOfClass:[NSString class]])
   {
      double d = 0.0;
      [[NSScanner localizedScannerWithString:objString] scanDouble:&d];
      return d;
   }
   else
      return [_objectValue doubleValue];
}

-(NSInteger)integerValue {
   NSString *objString = ([_objectValue isKindOfClass:[NSAttributedString class]]) ? [_objectValue string] : (NSString *)_objectValue;
   if([objString isKindOfClass:[NSString class]])
   {
      NSInteger i = 0;
      [[NSScanner localizedScannerWithString:objString] scanInteger:&i];
      return i;
   }
   else
      return [_objectValue integerValue];
}

-(NSAttributedString *)attributedStringValue {
   if([_objectValue isKindOfClass:[NSAttributedString class]])
    return _objectValue;
   else {
    NSMutableDictionary *attributes=[NSMutableDictionary dictionary];
    NSMutableParagraphStyle *paraStyle=[[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
    NSFont              *font=[self font];

    if(font!=nil)
     [attributes setObject:font forKey:NSFontAttributeName];

    if([self isEnabled]){
     if([self isHighlighted] || [self state])
      [attributes setObject:[NSColor whiteColor]
                     forKey:NSForegroundColorAttributeName];
     else
      [attributes setObject:[NSColor controlTextColor]
                     forKey:NSForegroundColorAttributeName];
    }
    else {
     [attributes setObject:[NSColor disabledControlTextColor]
                     forKey:NSForegroundColorAttributeName];
    }

    [paraStyle setLineBreakMode:_lineBreakMode];
    [paraStyle setAlignment:_textAlignment];
    [attributes setObject:paraStyle forKey:NSParagraphStyleAttributeName];

    return [[[NSAttributedString alloc] initWithString:[self stringValue] attributes:attributes] autorelease];
   }
}

-(id)representedObject {
    return _representedObject;
}

-(NSControlSize)controlSize {
    return _controlSize;
}

-(NSFocusRingType)focusRingType {
    return _focusRingType;
}

-(NSBackgroundStyle)backgroundStyle {
   return _backgroundStyle;
}

-(void)setControlView:(NSView *)view {
// Do nothing or raise?
}

-(void)setType:(NSCellType)type {
   if(_cellType!=type){
    _cellType = type;
    if (type == NSTextCellType) {
// FIX, localization
       [self setTitle:@"Cell"];           // mostly clarified in setEntryType dox
       [self setFont:[NSFont systemFontOfSize:15.0]];
    }
    [[[self controlView] window] invalidateCursorRectsForView:[self controlView]];
   }
}

-(void)setState:(NSControlStateValue)value {
   if (_allowsMixedState) {
      if (value < 0)
         _state = -1;
      else if (value > 0)
         _state = 1;
      else
         _state = 0;
   }
   else
      _state = (abs(value) > 0) ? 1 : 0;
}

-(NSInteger)nextState {
   if (_allowsMixedState) {
      int value = [self state];
      return value - ((value == -1) ? -2 : 1);
   }
   else
      return 1 - [self state];
}

-(void)setNextState {
   _state = [self nextState];
}

-(BOOL)allowsMixedState; {
   return _allowsMixedState;
}

-(void)setAllowsMixedState:(BOOL)allow {
   _allowsMixedState = allow;
}

-(void)setTarget:target {
   [NSException raise:NSInternalInconsistencyException
               format:@"-[%@ %s] Unimplemented",[self class],sel_getName(_cmd)];
}


-(void)setAction:(SEL)action {
   [NSException raise:NSInternalInconsistencyException
               format:@"-[%@ %s] Unimplemented",[self class],sel_getName(_cmd)];
}

-(void)setTag:(NSInteger)tag {
   [NSException raise:NSInternalInconsistencyException
               format:@"-[%@ %s] Unimplemented",[self class],sel_getName(_cmd)];
}

-(void)setEntryType:(NSInteger)type {
   _entryType=type;
   [self setType:NSTextCellType];
}

-(void)setFormatter:(NSFormatter *)formatter {
    formatter=[formatter retain];
    [_formatter release];
    _formatter=formatter;
}

-(void)setFont:(NSFont *)font {
   font=[font retain];
   [_font release];
   _font=font;
}

-(void)setImage:(NSImage *)image {
   if(image!=nil)
   [self setType:NSImageCellType];

   image=[image retain];
   [_image release];
   _image=image;
   cellChanged(self);
}

-(void)setAlignment:(NSTextAlignment)alignment {
   _textAlignment=alignment;
}

-(void)setLineBreakMode:(NSLineBreakMode)value {
   _lineBreakMode=value;
}

-(void)setBaseWritingDirection:(NSWritingDirection)value {
   _writingDirection=value;
}

-(void)setWraps:(BOOL)wraps {
   _lineBreakMode=wraps?NSLineBreakByWordWrapping:NSLineBreakByClipping;
}

-(void)setTitle:(NSString *)title {
    [self setStringValue:title];
}

-(void)setEnabled:(BOOL)flag {
   if(_isEnabled!=flag){
    _isEnabled=flag;
    [[[self controlView] window] invalidateCursorRectsForView:[self controlView]];
   }
}

-(void)setEditable:(BOOL)flag {
   if(_isEditable!=flag){
    _isEditable=flag;
    [[[self controlView] window] invalidateCursorRectsForView:[self controlView]];
   }
}

-(void)setSelectable:(BOOL)flag {
   if(_isSelectable!=flag){
    _isSelectable=flag;
    [[[self controlView] window] invalidateCursorRectsForView:[self controlView]];
   }
}

-(void)setScrollable:(BOOL)flag {
   _isScrollable=flag;
}

-(void)setBordered:(BOOL)flag {
   _isBordered=flag;
   _isBezeled=NO;
}

-(void)setBezeled:(BOOL)flag {
   _isBezeled=flag;
}

-(void)setContinuous:(BOOL)flag {
   _isContinuous=flag;
}

-(void)setShowsFirstResponder:(BOOL)value {
   _showsFirstResponder=value;
}

-(void)setRefusesFirstResponder:(BOOL)flag {
   _refusesFirstResponder=flag;
}

-(void)setHighlighted:(BOOL)flag {
   _isHighlighted = flag;
}

// the problem with this method is that the dox specify that if autorange is YES, then the field
// becomes one big floating-point entry, but NSNumberFormatter doesn't work that way. - dwy
-(void)setFloatingPointFormat:(BOOL)fpp left:(NSUInteger)left right:(NSUInteger)right {
    NSMutableString *format = [NSMutableString string];

    [self setFormatter:[[[NSNumberFormatter alloc] init] autorelease]];
    if (fpp == YES) { // autorange
        unsigned fieldWidth = left + right;
        while(fieldWidth--)
            [format appendString:@"#"];
    }
    else {
        while(left--)
            [format appendString:@"#"];
        [format appendString:@"."];
        while(right--)
            [format appendString:@"0"];
    }
    [(NSNumberFormatter *)_formatter setFormat:format];
}

-(void)setObjectValue:(id <NSCopying>)value {
    value=[value copyWithZone:NULL];

    [[self controlView] willChangeValueForKey:@"objectValue"];
    [_objectValue release];
    _objectValue=value;
    _hasValidObjectValue = YES;
    [[self controlView] didChangeValueForKey:@"objectValue"];

    cellChanged(self);
    if(NSAccessibilityServerListening())
     NSAccessibilityServerCellValueChanged(self);
}

-(void)setStringValue:(NSString *)value {
   if(value==nil){
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] value==nil",[self class],sel_getName(_cmd)];
    return;
   }

   [self setType:NSTextCellType];

   if (_formatter != nil) {
       id formattedValue = nil;
       if ([_formatter getObjectValue:&formattedValue forString:value errorDescription:NULL]) {
           value=formattedValue;
       } else {
           // Invalid format
           _hasValidObjectValue = NO;
           return;
       }
   }
   [self setObjectValue:value];
}

-(void)setIntValue:(int)value {
   [self setObjectValue:[NSNumber numberWithInt:value]];
}

-(void)setFloatValue:(float)value {
   [self setObjectValue:[NSNumber numberWithFloat:value]];
}

-(void)setDoubleValue:(double)value {
   [self setObjectValue:[NSNumber numberWithDouble:value]];
}

-(void)setIntegerValue:(NSInteger)value {
   [self setObjectValue:[NSNumber numberWithInteger:value]];
}


-(void)setAttributedStringValue:(NSAttributedString *)value {
   value=[value copy];
   [_objectValue release];
   _objectValue=value;
   if(NSAccessibilityServerListening())
    NSAccessibilityServerCellValueChanged(self);
}

-(void)setRepresentedObject:(id)object {
    object = [object retain];
    [_representedObject release];
    _representedObject = object;
}

-(void)setControlSize:(NSControlSize)size {
   _controlSize = size;
   [_font release];
   _font = [[NSFont userFontOfSize:16 - _controlSize*2] retain];
   cellChanged(self);
}

-(void)setFocusRingType:(NSFocusRingType)focusRingType {
   _focusRingType = focusRingType;
}

-(void)setBackgroundStyle:(NSBackgroundStyle)value {
   _backgroundStyle=value;
}

-(void)takeObjectValueFrom:sender {
   [self setObjectValue:[sender objectValue]];
}

-(void)takeStringValueFrom:sender {
   [self setStringValue:[sender stringValue]];
}

-(void)takeIntValueFrom:sender {
   [self setIntValue:[sender intValue]];
}

-(void)takeFloatValueFrom:sender {
   [self setFloatValue:[sender floatValue]];
}

-(void)takeDoubleValueFrom:sender {
   [self setDoubleValue:[sender doubleValue]];
}

-(void)takeIntegerValueFrom:sender {
   [self setIntegerValue:[sender integerValue]];
}

-(NSSize)cellSize {
   return NSMakeSize(10000,10000);
}

-(NSSize)cellSizeForBounds:(NSRect)rect {
   NSSize result=[self cellSize];

   // No width or height is no limit, as in the text system.
   if(rect.size.width<=0)
    rect.size.width=CGFLOAT_MAX;
   if(rect.size.height<=0)
    rect.size.height=CGFLOAT_MAX;
   return NSMakeSize(MIN(rect.size.width,result.width),MIN(rect.size.height,result.height));
}

-(NSRect)imageRectForBounds:(NSRect)rect {
   return rect;
}

-(NSRect)titleRectForBounds:(NSRect)rect {
   return rect;
}

-(NSRect)drawingRectForBounds:(NSRect)rect {
   return rect;
}

-(void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)view {
}

-(void)drawWithFrame:(NSRect)frame inView:(NSView *)view {

   if([self type]==NSTextCellType){
    if([self isBezeled])
     NSDrawWhiteBezel(frame,frame);
   }

   [self drawInteriorWithFrame:[self drawingRectForBounds:frame] inView:view];
}

-(void)highlight:(BOOL)highlight withFrame:(NSRect)frame inView:(NSView *)view {
   if(_isHighlighted!=highlight){
    _isHighlighted=highlight;
   }
}

-(BOOL)startTrackingAt:(NSPoint)startPoint inView:(NSView *)view {
   return YES;
}

-(BOOL)continueTracking:(NSPoint)lastPoint at:(NSPoint)currentPoint inView:(NSView *)view {
   return YES;
}

-(void)stopTracking:(NSPoint)lastPoint at:(NSPoint)stopPoint inView:(NSView *)view mouseIsUp:(BOOL)flag {
}

-(BOOL)trackMouse:(NSEvent *)event inRect:(NSRect)frame ofView:(NSView *)view untilMouseUp:(BOOL)untilMouseUp {
   NSPoint lastPoint;
   BOOL    result=NO;

   if(![self startTrackingAt:[event locationInWindow] inView:view])
    return NO;

   do{
    NSPoint currentPoint;
    BOOL isWithinCellFrame;

    lastPoint=[event locationInWindow];
    currentPoint=[view convertPoint:[event locationInWindow] fromView:nil];
    isWithinCellFrame=NSMouseInRect(currentPoint,frame,[view isFlipped]);

    if(untilMouseUp){
     if([event type]==NSLeftMouseUp){
      [self stopTracking:lastPoint at:[event locationInWindow] inView:view mouseIsUp:YES];
      result=YES;
      break;
     }
    }
    else if(isWithinCellFrame){
     if([event type]==NSLeftMouseUp){
      [self stopTracking:lastPoint at:[event locationInWindow] inView:view mouseIsUp:YES];
      result=YES;
      break;
     }
    }
    else {
     [self stopTracking:lastPoint at:[event locationInWindow] inView:view mouseIsUp:NO];
     result=NO;
     break;
    }

    if(untilMouseUp || isWithinCellFrame) {
     if(![self continueTracking:lastPoint at:[event locationInWindow] inView:view])
      break;

     if([self isContinuous])
      [(NSControl *)view sendAction:[(NSControl *)view action] to:[(NSControl *)view target]];
    }

    [[view window] flushWindow];

    event=[[view window] nextEventMatchingMask:NSLeftMouseUpMask|NSLeftMouseDraggedMask];
    /* Minkar: only where the pointer is now; the drags queued while the
       control drew and sent its action are passed over (a slider fell
       behind the pointer, each one drawn and sent). */
    while([event type]==NSLeftMouseDragged){
     NSEvent *later=[[view window] nextEventMatchingMask:NSLeftMouseUpMask|NSLeftMouseDraggedMask
                                               untilDate:[NSDate distantPast] inMode:NSEventTrackingRunLoopMode dequeue:YES];
     if(later==nil)
      break;
     event=later;
    }

   }while(YES);

   return result;
}

-(NSText *)setUpFieldEditorAttributes:(NSText *)editor {
   [editor setEditable:[self isEditable]];
   [editor setSelectable:[self isSelectable]];
    NSString* strValue = nil;
    if (_formatter) {
        // Prioritize the editing string value over everything else
        strValue = [_formatter editingStringForObjectValue: [self objectValue]];
    }
    if (strValue == nil) {
        strValue = [self stringValue];
    }
    [editor setRichText: _isRichText];
   [editor setString: strValue];
   [editor setFont:[self font]];
   [editor setAlignment:[self alignment]];
   /* Minkar: the cell draws its background under the editor, which
      draws none (white, as on the reference): a cell's nil color made the
      editor paint black. */
   [editor setDrawsBackground:NO];
   [editor setBackgroundColor:[NSColor whiteColor]];

   return editor;
}

-(void)_setupFieldEditorWithFrame:(NSRect)frame controlView:(NSView *)view editor:(NSText *)editor delegate:delegate {
/* There is some funkiness here where the editor is already in the control and it is moving to
   a different cell or the same cell is being edited after a makeFirstResponder
   This needs to be straightened out
 */
   if([self isScrollable] || [self wraps]){
    NSClipView *clipView;

    if([[editor superview] isKindOfClass:[NSClipView class]] && [[editor superview] superview] == view){
     clipView=(NSClipView *)[editor superview];
     [clipView setFrame:frame];
    }
    else {
     clipView=[[[NSClipView alloc] initWithFrame:frame] autorelease];
    [editor setFrameOrigin:NSZeroPoint];
    [editor setFrameSize:frame.size];
     [clipView setDocumentView:editor];
     [view addSubview:clipView];
    }

    [clipView setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
    [editor setAutoresizingMask:0];
    [editor setHorizontallyResizable:[self isScrollable]];
    [editor setVerticallyResizable:YES];
    [editor sizeToFit];
    [editor setNeedsDisplay:YES];
   }
   else {
      [editor setHorizontallyResizable:NO];
      [editor setVerticallyResizable:NO];
      [editor setFrame:frame];
      [view addSubview:editor];
   }
   [[view window] makeFirstResponder:editor];
   [editor setDelegate:delegate];

   if ([editor isKindOfClass:[NSTextView class]]) {
    NSCellUndoManager * undoManager = [[NSCellUndoManager alloc] init];
    [undoManager setNextUndoManager:[[view window] undoManager]];
    [(NSTextView *)editor _setFieldEditorUndoManager:undoManager];
    [undoManager release];
    [(NSTextView *)editor setAllowsUndo:YES];
   }
}

-(void)editWithFrame:(NSRect)frame inView:(NSView *)view editor:(NSText *)editor delegate:(id)delegate event:(NSEvent *)event {

   if(![self isEditable] && ![self isSelectable])
    return;

   if(view == nil || editor == nil || [self font] == nil || _cellType != NSTextCellType)
    return;

   [self _setupFieldEditorWithFrame:frame controlView:view editor:editor delegate:delegate];
    [editor mouseDown:event];
}

-(void)selectWithFrame:(NSRect)frame inView:(NSView *)view editor:(NSText *)editor delegate:(id)delegate start:(NSInteger)location length:(NSInteger)length {
   if(![self isEditable] && ![self isSelectable])
    return;

   if(view == nil || editor == nil || [self font] == nil || _cellType != NSTextCellType)
    return;

   [self _setupFieldEditorWithFrame:frame controlView:view editor:editor delegate:delegate];
    NSRange range = NSMakeRange(location, length);
    NSRange maxRange = NSMakeRange(0, [[editor string] length]);
   [editor setSelectedRange:NSIntersectionRange(range, maxRange)];
}

-(void)endEditing:(NSText *)editor {
    [self setStringValue: [editor string]];
}

-(void)resetCursorRect:(NSRect)rect inView:(NSView *)view {
   if(([self type]==NSTextCellType) && [self isEnabled]){
    if([self isEditable] || [self isSelectable]){
     NSRect titleRect=[self titleRectForBounds:rect];

     titleRect=NSIntersectionRect(titleRect,[view visibleRect]);

     if(!NSIsEmptyRect(titleRect))
      [view addCursorRect:titleRect cursor:[NSCursor IBeamCursor]];
    }
   }
}

- (void)setSendsActionOnEndEditing:(BOOL)flag {
   _sendsActionOnEndEditing=flag;
}

- (BOOL)sendsActionOnEndEditing {
   return _sendsActionOnEndEditing;
}

static NSString *NSStringFromCellType(NSCellType type) {
    switch (type) {
        case NSNullCellType:
            return @"NSNullCellType";
        case NSImageCellType:
            return @"NSImageCellType";
        case NSTextCellType:
            return @"NSTextCellType";
        default:
            break;
    }
    return [NSString stringWithFormat: @"Unknown: %d", type];
}

- (NSString *)description
{
    return [NSString stringWithFormat: @"%@\n\ttype: %@\n\tfont: %@\n\tobjectValue: %@",
            [super description],
            NSStringFromCellType(_cellType),
            _font,
            _objectValue];
}
-(BOOL)usesSingleLineMode {
   return _usesSingleLineMode;
}

-(void)setUsesSingleLineMode:(BOOL)flag {
   _usesSingleLineMode=flag;
}

-(BOOL)truncatesLastVisibleLine {
   return _truncatesLastVisibleLine;
}

-(void)setTruncatesLastVisibleLine:(BOOL)flag {
   _truncatesLastVisibleLine=flag;
}

/* Editing attributes needs rich text; importing graphics needs both. */
-(BOOL)allowsEditingTextAttributes {
   return _allowsEditingTextAttributes;
}

-(void)setAllowsEditingTextAttributes:(BOOL)flag {
   _allowsEditingTextAttributes=flag;
   if(!flag)
    _importsGraphics=NO;
}

-(BOOL)importsGraphics {
   return _importsGraphics;
}

-(void)setImportsGraphics:(BOOL)flag {
   _importsGraphics=flag;
   if(flag)
    _allowsEditingTextAttributes=YES;
}

/* Minkar: its own identifier, or its control's, as on the reference. */
static char cellIdentifierKey;

-(NSString *)identifier {
   NSString *own=objc_getAssociatedObject(self,&cellIdentifierKey);

   if(own!=nil)
    return own;
   return [[self controlView] respondsToSelector:@selector(identifier)]?[(NSView *)[self controlView] identifier]:nil;
}

-(void)setIdentifier:(NSString *)identifier {
   objc_setAssociatedObject(self,&cellIdentifierKey,identifier,OBJC_ASSOCIATION_COPY_NONATOMIC);
}

@end

/* One part, upright: in a flipped context (flipped says so) the image is
   flipped about the rect's middle, as -drawInRect:...respectFlipped:YES
   does for a flipped focus. */
static void drawPart(NSImage *image,NSRect rect,NSCompositingOperation operation,CGFloat alpha,BOOL flipped) {
   CGContextRef context;

   if(image==nil || NSIsEmptyRect(rect))
    return;
   if(!flipped){
    [image drawInRect:rect fromRect:NSZeroRect operation:operation fraction:alpha];
    return;
   }
   context=[[NSGraphicsContext currentContext] graphicsPort];
   CGContextSaveGState(context);
   CGContextTranslateCTM(context,0,NSMaxY(rect)+NSMinY(rect));
   CGContextScaleCTM(context,1,-1);
   [image drawInRect:rect fromRect:NSZeroRect operation:operation fraction:alpha];
   CGContextRestoreGState(context);
}

/* As the documentation describes: the start cap at the left (or the top),
   the end cap at the right (or the bottom), each at its own length along
   the frame and across the whole frame, and the center image tiled in the
   space between them, everything inside frame. The top is the frame's
   least y when flipped, its greatest otherwise. Caps longer than the frame
   share it in proportion to their lengths. */
void NSDrawThreePartImage(NSRect frame,NSImage *startCap,NSImage *centerFill,NSImage *endCap,BOOL vertical,NSCompositingOperation operation,CGFloat alpha,BOOL flipped) {
   CGContextRef context=[[NSGraphicsContext currentContext] graphicsPort];
   CGFloat      length=vertical?NSHeight(frame):NSWidth(frame);
   CGFloat      startLength=(startCap==nil)?0:(vertical?[startCap size].height:[startCap size].width);
   CGFloat      endLength=(endCap==nil)?0:(vertical?[endCap size].height:[endCap size].width);
   CGFloat      tile=(centerFill==nil)?0:(vertical?[centerFill size].height:[centerFill size].width);
   NSRect       startRect,endRect,centerRect;

   if(context==NULL || NSIsEmptyRect(frame))
    return;
   if(startLength<0) startLength=0;
   if(endLength<0) endLength=0;
   if(startLength+endLength>length && startLength+endLength>0){
    CGFloat scale=length/(startLength+endLength);

    startLength=floor(startLength*scale);
    endLength=length-startLength;
   }

   startRect=endRect=centerRect=frame;
   if(!vertical){
    startRect.size.width=startLength;
    endRect.origin.x=NSMaxX(frame)-endLength;
    endRect.size.width=endLength;
    centerRect.origin.x=NSMinX(frame)+startLength;
    centerRect.size.width=length-startLength-endLength;
   }
   else {
    BOOL topIsMinY=flipped;

    startRect.size.height=startLength;
    endRect.size.height=endLength;
    if(topIsMinY)
     endRect.origin.y=NSMaxY(frame)-endLength;
    else
     startRect.origin.y=NSMaxY(frame)-startLength;
    centerRect.origin.y=topIsMinY?NSMinY(frame)+startLength:NSMinY(frame)+endLength;
    centerRect.size.height=length-startLength-endLength;
   }

   CGContextSaveGState(context);
   CGContextClipToRect(context,frame);
   if(centerFill!=nil && !NSIsEmptyRect(centerRect)){
    CGContextSaveGState(context);
    CGContextClipToRect(context,centerRect);
    if(tile<=0)
     drawPart(centerFill,centerRect,operation,alpha,flipped);
    else {
     CGFloat position;

     for(position=0;position<(vertical?NSHeight(centerRect):NSWidth(centerRect));position+=tile){
      NSRect part=centerRect;

      if(!vertical){
       part.origin.x=NSMinX(centerRect)+position;
       part.size.width=tile;
      }
      else if(flipped){
       part.origin.y=NSMinY(centerRect)+position;
       part.size.height=tile;
      }
      else {
       part.origin.y=NSMaxY(centerRect)-position-tile;
       part.size.height=tile;
      }
      drawPart(centerFill,part,operation,alpha,flipped);
     }
    }
    CGContextRestoreGState(context);
   }
   drawPart(startCap,startRect,operation,alpha,flipped);
   drawPart(endCap,endRect,operation,alpha,flipped);
   CGContextRestoreGState(context);
}

#import <objc/runtime.h>
static char sendMaskKey, menuKey, expansionKey, accentKey;

/* Minkar: a disabled cell that keeps the accent where an enabled one has it
   (the arrows' end of a pop-up, a chosen segment), dimmed. Text Editor sets
   it on its formatting controls, disabled for plain text. */
@implementation NSCell (MinkarAccentWhenDisabled)
-(BOOL)_keepsAccentWhenDisabled {
   return [objc_getAssociatedObject(self,&accentKey) boolValue];
}
-(void)_setKeepsAccentWhenDisabled:(BOOL)flag {
   objc_setAssociatedObject(self,&accentKey,flag?[NSNumber numberWithBool:YES]:nil,OBJC_ASSOCIATION_RETAIN);
}
@end

@implementation NSCell (MinkarCellExtras)
-(NSInteger)sendActionOn:(NSInteger)mask {
   NSNumber *old=objc_getAssociatedObject(self,&sendMaskKey);
   objc_setAssociatedObject(self,&sendMaskKey,[NSNumber numberWithInteger:mask],OBJC_ASSOCIATION_RETAIN);
   [self setContinuous:(mask&NSPeriodicMask)?YES:[self isContinuous]];
   return old?[old integerValue]:NSLeftMouseUpMask;
}
/* The mask sendActionOn: set (left mouse up when none was). */
-(NSInteger)_sendActionMask {
   NSNumber *mask=objc_getAssociatedObject(self,&sendMaskKey);
   return mask?[mask integerValue]:NSLeftMouseUpMask;
}
-(NSMenu *)menu { return objc_getAssociatedObject(self,&menuKey); }
-(void)setMenu:(NSMenu *)menu { objc_setAssociatedObject(self,&menuKey,menu,OBJC_ASSOCIATION_RETAIN); }
-(NSMenu *)menuForEvent:(NSEvent *)event inRect:(NSRect)cellFrame ofView:(NSView *)view { return [self menu]; }
-(BOOL)allowsExpansionToolTips { return [objc_getAssociatedObject(self,&expansionKey) boolValue]; }
-(void)setAllowsExpansionToolTips:(BOOL)flag {
   objc_setAssociatedObject(self,&expansionKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}
/* Minkar: the shape the focus ring follows (API 10.7): the cell's frame,
   filled in the current color (drawn inside NSSetFocusRingStyle). */
-(NSRect)focusRingMaskBoundsForFrame:(NSRect)cellFrame inView:(NSView *)controlView {
   return cellFrame;
}

-(void)drawFocusRingMaskWithFrame:(NSRect)cellFrame inView:(NSView *)controlView {
   NSRectFill([self focusRingMaskBoundsForFrame:cellFrame inView:controlView]);
}

/* The attributes a plain cell has; a button cell answers the ones about
   its highlighting and image (NSButtonCell). */
-(NSInteger)cellAttribute:(NSCellAttribute)attribute {
   switch(attribute){
    case NSCellDisabled: return ![self isEnabled];
    case NSCellState: return [self state];
    case NSCellEditable: return [self isEditable];
    case NSCellHighlighted: return [self isHighlighted];
    case NSCellIsBordered: return [self isBordered];
    case NSCellAllowsMixedState: return [self allowsMixedState];
    default: return 0;
   }
}

-(void)setCellAttribute:(NSCellAttribute)attribute to:(NSInteger)value {
   switch(attribute){
    case NSCellDisabled: [self setEnabled:value==0]; break;
    case NSCellState: [self setState:value]; break;
    case NSCellEditable: [self setEditable:value!=0]; break;
    case NSCellHighlighted: [self setHighlighted:value!=0]; break;
    case NSCellIsBordered: [self setBordered:value!=0]; break;
    case NSCellAllowsMixedState: [self setAllowsMixedState:value!=0]; break;
    default: break;
   }
}

@end

/* Minkar: a cell's layout direction (10.8): as set, else its control
   view's, else the application's. */
static char cellLayoutDirectionKey;

@implementation NSCell (MinkarLayoutDirection)

-(NSUserInterfaceLayoutDirection)userInterfaceLayoutDirection {
   NSNumber *value=objc_getAssociatedObject(self,&cellLayoutDirectionKey);
   NSView   *view=[self controlView];

   if(value!=nil)
    return [value integerValue];
   if([view respondsToSelector:@selector(userInterfaceLayoutDirection)])
    return [view userInterfaceLayoutDirection];
   return (NSApp!=nil)?[NSApp userInterfaceLayoutDirection]:NSUserInterfaceLayoutDirectionLeftToRight;
}

-(void)setUserInterfaceLayoutDirection:(NSUserInterfaceLayoutDirection)direction {
   objc_setAssociatedObject(self,&cellLayoutDirectionKey,[NSNumber numberWithInteger:direction],OBJC_ASSOCIATION_RETAIN);
   [[self controlView] setNeedsDisplay:YES];
}

@end
