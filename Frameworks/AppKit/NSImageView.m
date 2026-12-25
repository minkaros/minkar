/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
                 2009 Markus Hitter <mah@jump-ing.de>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSImageView.h>
#import <AppKit/NSImageCell.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSWindow.h>
#import <Foundation/NSTimer.h>
#import <Foundation/NSRunLoop.h>
#import <objc/runtime.h>

@interface NSImageCell (MinkarAnimates)
-(BOOL)_animates;
-(void)_setAnimates:(BOOL)flag;
@end

@interface NSImageView (MinkarAnimation)
-(void)_startAnimatingIfNeeded;
-(void)_stopAnimating;
-(void)_showNextFrame;
@end

/* The animation's timer holds this, not the view, so that the view is not
   kept alive by its own timer. */
@interface NSImageViewFrameTimerTarget : NSObject {
@public
   NSImageView *_view;
}
@end

@implementation NSImageViewFrameTimerTarget
-(void)fire:(NSTimer *)timer {
   [_view _showNextFrame];
}
@end

/* The time a frame shows when its image gives none or 0, as GIF players
   commonly do (a tenth of a second). */
static const NSTimeInterval kDefaultFrameDuration=0.1;

static char frameTimerKey;

@implementation NSImageView

-(void)dealloc {
   [self _stopAnimating];
   [_contentTintColor release];
   [super dealloc];
}

-(NSColor *)contentTintColor {
   return _contentTintColor;
}

-(void)setContentTintColor:(NSColor *)color {
   color=[color copy];
   [_contentTintColor release];
   _contentTintColor=color;
   [self setNeedsDisplay:YES];
}

+(Class)cellClass {
   return [NSImageCell class];
}

-target {
   return _target;
}

-(SEL)action {
   return _action;
}

-(void)setTarget:target {
   _target=target;
}

-(void)setAction:(SEL)action {
   _action=action;
}

-(BOOL)allowsCutCopyPaste {
   // Because cut, copy, paste isn't implemented yet ...
   return NO;
}

-(BOOL)animates {
   return [_cell _animates];
}

-(NSImage *)image {
   return [_cell image];
}

-(NSImageAlignment)imageAlignment {
   return [_cell imageAlignment];
}

-(NSImageFrameStyle)imageFrameStyle {
   return [_cell imageFrameStyle];
}

-(NSImageScaling)imageScaling {
   return [_cell imageScaling];
}

-(BOOL)refusesFirstResponder {
    // we don't have an NSCell
    return YES;
}

-(BOOL)isEditable {
   return [_cell isEditable];
}

-(void)setAllowsCutCopyPaste:(BOOL)allow {
   if(allow!=NO)
    NSUnimplementedMethod();
}

/* Minkar: as the documentation of animates says, an animated image (a
   bitmap with more than one frame, NSImageFrameCount) plays while the view
   is in a window: each frame for its own duration (NSImageCurrentFrameDuration),
   around again after the last. Off, the image stays at the frame it shows. */
-(void)setAnimates:(BOOL)flag {
   [_cell _setAnimates:flag];
   if(flag)
    [self _startAnimatingIfNeeded];
   else
    [self _stopAnimating];
}

static NSBitmapImageRep *animatedRep(NSImage *image) {
   for(NSImageRep *rep in [image representations])
    if([rep isKindOfClass:[NSBitmapImageRep class]] &&
       [[(NSBitmapImageRep *)rep valueForProperty:NSImageFrameCount] integerValue]>1)
     return (NSBitmapImageRep *)rep;
   return nil;
}

-(void)_stopAnimating {
   NSTimer *timer=objc_getAssociatedObject(self,&frameTimerKey);

   [timer invalidate];
   objc_setAssociatedObject(self,&frameTimerKey,nil,OBJC_ASSOCIATION_RETAIN);
}

-(void)_startAnimatingIfNeeded {
   NSBitmapImageRep *rep;
   NSTimeInterval    duration;
   NSImageViewFrameTimerTarget *target;
   NSTimer          *timer;

   [self _stopAnimating];
   if(![self animates] || [self window]==nil || (rep=animatedRep([self image]))==nil)
    return;
   duration=[[rep valueForProperty:NSImageCurrentFrameDuration] doubleValue];
   if(duration<=0)
    duration=kDefaultFrameDuration;
   target=[[[NSImageViewFrameTimerTarget alloc] init] autorelease];
   target->_view=self;
   timer=[NSTimer timerWithTimeInterval:duration target:target selector:@selector(fire:) userInfo:nil repeats:NO];
   [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
   objc_setAssociatedObject(self,&frameTimerKey,timer,OBJC_ASSOCIATION_RETAIN);
}

-(void)_showNextFrame {
   NSBitmapImageRep *rep=animatedRep([self image]);

   if(rep!=nil){
    NSInteger count=[[rep valueForProperty:NSImageFrameCount] integerValue];
    NSInteger frame=[[rep valueForProperty:NSImageCurrentFrame] integerValue];

    [rep setProperty:NSImageCurrentFrame withValue:[NSNumber numberWithInteger:(frame+1)%count]];
    [self setNeedsDisplay:YES];
   }
   [self _startAnimatingIfNeeded];
}

-(void)viewDidMoveToWindow {
   [super viewDidMoveToWindow];
   [self _startAnimatingIfNeeded];
}

-(void)setEditable:(BOOL)flag {
   [_cell setEditable:flag];
}

-(void)setImage:(NSImage *)image {
	[_cell setImage:image];
	[self invalidateIntrinsicContentSize];
	[self setNeedsDisplay:YES];
	[self _startAnimatingIfNeeded];
}

/* The image and its frame; with no image, no size of its own. */
-(NSSize)intrinsicContentSize {
   if([_cell image]==nil)
    return NSMakeSize(NSViewNoIntrinsicMetric,NSViewNoIntrinsicMetric);
   return [_cell cellSize];
}

-(void)setValuePath:(NSString *)path {
	NSImage *image = [[[NSImage alloc] initWithContentsOfFile:path] autorelease];
	[_cell setImage:image];
	[self setNeedsDisplay:YES];
}

-(void)setValueURL:(NSURL *)url {
	NSImage *image = [[[NSImage alloc] initWithContentsOfURL:url] autorelease];
	[_cell setImage:image];
	[self setNeedsDisplay:YES];
}

-(void)setImageAlignment:(NSImageAlignment)alignment {
   [_cell setImageAlignment:alignment];
   [self setNeedsDisplay:YES];
}

-(void)setImageFrameStyle:(NSImageFrameStyle)frameStyle {
   [_cell setImageFrameStyle:frameStyle];
   [self setNeedsDisplay:YES];
   [self invalidateIntrinsicContentSize];
}

-(void)setImageScaling:(NSImageScaling)scaling {
   [_cell setImageScaling:scaling];
   [self setNeedsDisplay:YES];
}

+(instancetype)imageViewWithImage:(NSImage *)image {
   NSSize       size=(image!=nil)?[image size]:NSZeroSize;
   NSImageView *result=[[[self alloc] initWithFrame:NSMakeRect(0,0,size.width,size.height)] autorelease];

   [result setImageFrameStyle:NSImageFrameNone];
   [result setImageScaling:NSImageScaleProportionallyDown];
   [result setEditable:NO];
   [result setImage:image];
   return result;
}

/* An image that cannot be edited passes the click on. */
-(void)mouseDown:(NSEvent *)event {
   if(![self isEditable]){
    [[self nextResponder] mouseDown:event];
    return;
   }
   [super mouseDown:event];
}

@end
