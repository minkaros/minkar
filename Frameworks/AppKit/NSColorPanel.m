/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <sys/param.h>
#import <AppKit/AppKit.h>
#import <AppKit/NSColorPickerColorList.h>
#import <AppKit/NSColorPickerSliders.h>
#import <AppKit/NSColorPickerWheel.h>
#import <AppKit/NSRaise.h>
#import <objc/runtime.h>

NSString * const NSColorPanelColorDidChangeNotification=@"NSColorPanelColorDidChangeNotification";

@interface NSColorPicker(PrivateInterface)

- (void)setColor:(NSColor*)color;

@end

/* Minkar: a panel's accessory view, below what the panel shows, as the
   documentation of NSColorPanel's and NSSpellChecker's accessoryView says:
   the panel grows by the view's height (and, if the view is wider, to its
   width) and what it showed moves up; taking the view away undoes it. The
   view is kept by an associated object, so no class changes its instance
   variables. Shared with NSSpellChecker.m. */
static char accessoryViewKey;

NSView *_NSPanelAccessoryView(NSWindow *panel) {
   return objc_getAssociatedObject(panel,&accessoryViewKey);
}

static void shiftSubviews(NSView *contentView,NSView *except,CGFloat dy) {
   for(NSView *view in [contentView subviews])
    if(view!=except){
     NSPoint origin=[view frame].origin;

     [view setFrameOrigin:NSMakePoint(origin.x,origin.y+dy)];
    }
}

void _NSPanelSetAccessoryView(NSWindow *panel,NSView *view) {
   NSView *old=_NSPanelAccessoryView(panel);
   NSView *contentView=[panel contentView];
   BOOL    autoresizes=[contentView autoresizesSubviews];
   NSSize  size=[contentView frame].size,minSize=[panel contentMinSize];

   if(old==view)
    return;
   [[old retain] autorelease];
   [contentView setAutoresizesSubviews:NO];
   if(old!=nil){
    CGFloat height=NSHeight([old frame]);

    [old removeFromSuperview];
    shiftSubviews(contentView,nil,-height);
    size.height-=height;
    minSize.height=MAX(0,minSize.height-height);
   }
   objc_setAssociatedObject(panel,&accessoryViewKey,view,OBJC_ASSOCIATION_RETAIN);
   if(view!=nil){
    NSRect  frame=[view frame];

    shiftSubviews(contentView,nil,NSHeight(frame));
    size.height+=NSHeight(frame);
    minSize.height+=NSHeight(frame);
    if(NSWidth(frame)>size.width)
     size.width=NSWidth(frame);
    frame.origin=NSMakePoint(floor((size.width-NSWidth(frame))/2),0);
    [view setFrame:frame];
    [view setAutoresizingMask:NSViewMinXMargin|NSViewMaxXMargin|NSViewMaxYMargin];
    [contentView addSubview:view];
   }
   [panel setContentSize:size];
   [panel setContentMinSize:minSize];
   [contentView setAutoresizesSubviews:autoresizes];
   [contentView setNeedsDisplay:YES];
}

@implementation NSColorPanel

/* The panel's look in a modal session (apps that run it modally ask for
   it, Tk): Minkar's panel looks the same either way. */
-(void)_setUseModalAppearance:(BOOL)flag {
}

static NSColorPanel *_colorPanel=nil;
static NSUInteger    _pickerMask=0;

+(void)setColorPanel:(NSColorPanel *)colorPanel {
   [_colorPanel release];
   _colorPanel=[colorPanel retain];
}

+(BOOL)sharedColorPanelExists {
   return (_colorPanel!=nil)?YES:NO;
}

+(NSColorPanel *)sharedColorPanel {
   if(_colorPanel==nil){
    if(![NSBundle loadNibNamed:@"NSColorPanel" owner:self])
     NSLog(@"Cannot load NSColorPanel.nib");

    if(![_colorPanel setFrameUsingName:@"NSColorPanel"])
     [_colorPanel center];

    [_colorPanel setFrameAutosaveName:@"NSColorPanel"];
   }

   return _colorPanel;
}

+(void)setPickerMask:(NSUInteger)mask {
    if (_colorPanel == nil) // only works if color panel is not yet created
        _pickerMask=mask;
}

+ (void)setPickerMode:(NSColorPanelMode)mode {
   NSUnimplementedMethod();
}

+(BOOL)dragColor:(NSColor *)color withEvent:(NSEvent *)event fromView:(NSView *)view {
   NSPasteboard *pboard=[NSPasteboard pasteboardWithName:NSDragPboard];
   NSSize        size=NSMakeSize(12,12);
   NSImage      *image=[[[NSImage alloc] initWithSize:size] autorelease];

   [image setCachedSeparately:YES];
   [image lockFocus];
   [color drawSwatchInRect:NSMakeRect(0,0,12,12)];
   [image unlockFocus];

   [pboard declareTypes:[NSArray arrayWithObject:NSColorPboardType] owner:nil];
   [color writeToPasteboard:pboard];

   [view dragImage:image at:NSMakePoint(0,0) offset:NSMakeSize(0,0) event:event pasteboard:pboard source:view slideBack:YES];
   return YES;
}

-(void)swapInNewView:sender {
   NSColorPicker<NSColorPickingCustom> *chosenColorPicker=[_colorPickers objectAtIndex:[sender selectedTag]];
   NSView *newView;

   newView=[chosenColorPicker provideNewView:YES];

   if (currentColorPickerView != newView) {
      [[sender selectedCell] setImage:[chosenColorPicker provideNewButtonImage]];

        if (currentColorPickerView != nil)
            [newView setFrame:[currentColorPickerView frame]];
        else
         [newView setFrame:[colorPickerView bounds]];

        [currentColorPickerView retain];
        [currentColorPickerView removeFromSuperview];

        [colorPickerView addSubview:newView];
       // [splitView adjustSubviews];
        currentColorPickerView=[newView retain];
    }
}

-(void)awakeFromNib {
    // time to load the color pickers. theoretically we should be searching all the /Library/ColorPickers out there, but...
    NSArray *colorPickersClassArray=[NSArray arrayWithObjects:
                                    [NSColorPickerWheel class],
                                    [NSColorPickerSliders class],
                                    /* Minkar: the color lists
                                       (NSColorList's availableColorLists,
                                       and what attachColorList: adds). */
                                    [NSColorPickerColorList class],
                                    nil];
    unsigned i,count=[colorPickersClassArray count];

    [colorWell setBordered:NO];

   _colorPickers=[[NSMutableArray alloc] init];
   [colorPickersMatrix renewRows:1 columns:count];

   for(i=0;i<count;i++){
    Class          colorPickerClass=[colorPickersClassArray objectAtIndex:i];
    NSColorPicker *newPicker=[[[colorPickerClass alloc] initWithPickerMask:_pickerMask colorPanel:self] autorelease];
    NSCell        *cell=[colorPickersMatrix cellAtRow:0 column:i];

    [_colorPickers addObject:newPicker];

    [cell setImage:[newPicker provideNewButtonImage]];
    [cell setTag:i];
    [cell setTarget:self];
    [cell setAction:@selector(swapInNewView:)];
   }

   /* Minkar: the box the pickers go in kept its default title, drawn
      over the top of the picker shown (the color lists' pop-up). */
   for (NSView *box = colorPickerView; box != nil && box != [self contentView]; box = [box superview])
      if ([box isKindOfClass:[NSBox class]]) {
         [(NSBox *)box setTitlePosition:NSNoTitle];
         break;
      }

   [colorPickersMatrix selectCellAtRow:0 column:0];
   [self swapInNewView:colorPickersMatrix];

   [opacityTitle setHidden:YES];
   [opacitySlider setHidden:YES];
   [opacityTextField setHidden:YES];
   [opacityPercentLabel setHidden: YES];
   [opacitySlider setTarget:self];
   [opacitySlider setAction:@selector(_alphaChanged:)];
   [opacityTextField setTarget:self];
   [opacityTextField setAction:@selector(_alphaChanged:)];
}

-(NSColor *)color {
   return [colorWell color];
}

-(CGFloat)alpha {
   return _showsAlpha?MIN(MAX(0.0,[opacitySlider floatValue]/100.0),1.0):1.0f;
}

-(NSColorPanelMode)mode {
   return _mode;
}

-(BOOL)showsAlpha {
   return _showsAlpha;
}

- (BOOL)isContinuous {
   return _continuous;
}

-(NSView *)accessoryView {
   return _NSPanelAccessoryView(self);
}

-(void)setColorButtonClicked:sender {
    [NSApp sendAction:_action to:_target from:self];
}

- (NSColorPicker*)_selectedColorPicker
{
    int index = [colorPickersMatrix selectedTag];
    NSColorPicker *picker = [_colorPickers objectAtIndex: index];
    return picker;
}

-(void)setColor:(NSColor *)color {
   [colorWell setColor:color];
   [self setColorButtonClicked:nil];

    NSColorPicker *picker = [self _selectedColorPicker];
    if ([picker respondsToSelector: @selector(setColor:)]) {
        [picker setColor: color];
    }
    float alpha = [color alphaComponent];
    [opacitySlider setFloatValue: alpha * 100.f];
    [opacityTextField setFloatValue: alpha * 100.f];

   [[NSNotificationQueue defaultQueue] enqueueNotification:[NSNotification notificationWithName:NSColorPanelColorDidChangeNotification object:self] postingStyle:NSPostNow coalesceMask:NSNotificationCoalescingOnName forModes:nil];
}

-(void)setMode:(NSColorPanelMode)mode {
   _mode=mode;
}

-(void)setShowsAlpha:(BOOL)flag {
   _showsAlpha=flag;
   [opacityTitle setHidden:_showsAlpha?NO:YES];
   [opacitySlider setHidden:_showsAlpha?NO:YES];
   [opacityTextField setHidden:_showsAlpha?NO:YES];
   [opacityPercentLabel setHidden:_showsAlpha?NO:YES];

    if (_showsAlpha) {
        // Update the controls!
        NSColor* color = [self color];
        float alpha = [color alphaComponent];
        [opacitySlider setFloatValue: alpha * 100.f];
        [opacityTextField setFloatValue: alpha * 100.f];
    }
}

-(void)setContinuous:(BOOL)flag {
   _continuous=flag;
}

-(void)setAccessoryView:(NSView *)view {
   _NSPanelSetAccessoryView(self,view);
}

-(void)setAction:(SEL)action {
   _action=action;
}

-(void)setTarget:target {
   _target=target;
}

/* Minkar: as the documentation says, the list goes to (or leaves) every
   color picker of the panel that shows color lists. The panel leaves its
   color list picker out for now (awakeFromNib), so with none the call is
   a noisy stub. */
-(void)attachColorList:(NSColorList *)colorList {
   BOOL shown=NO;

   for(NSColorPicker *picker in _colorPickers)
    if([picker isKindOfClass:[NSColorPickerColorList class]]){
     [picker attachColorList:colorList];
     shown=YES;
    }
   if(!shown)
    NSUnimplementedMethod();
}

-(void)detachColorList:(NSColorList *)colorList {
   for(NSColorPicker *picker in _colorPickers)
    if([picker isKindOfClass:[NSColorPickerColorList class]])
     [picker detachColorList:colorList];
}

-(void)_alphaChanged:sender {
   CGFloat  alpha=MIN(MAX(0.0,[sender floatValue]/100.0),1.0);
   NSColor *color=[[self color] colorWithAlphaComponent:alpha];

    if (sender == opacitySlider) {
        [opacityTextField setFloatValue: [sender floatValue]];
    } else {
        [opacitySlider setFloatValue: [sender floatValue]];
    }
   [self setColor:color];
}

@end
