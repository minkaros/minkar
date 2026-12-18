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

@implementation NSImageView

-(void)dealloc {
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
   // Because animation isn't implemented yet ...
   return NO;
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

-(void)setAnimates:(BOOL)flag {
   if(flag!=NO)
    ;// NSUnimplementedMethod(); ignore until implemented
}

-(void)setEditable:(BOOL)flag {
   [_cell setEditable:flag];
}

-(void)setImage:(NSImage *)image {
	[_cell setImage:image];
	[self invalidateIntrinsicContentSize];
	[self setNeedsDisplay:YES];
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
