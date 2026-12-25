/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSTextAttachmentCell.h>
#import <AppKit/NSTextAttachment.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSRaise.h>
#include <math.h>

/* Minkar: the cell of a text attachment, as the documentation of
   NSTextAttachmentCell describes it: it shows its image (the attachment's
   image, or the icon of its file), as large as the image, its bottom on the
   text's baseline; it draws itself darkened while highlighted, and tracks a
   click or a drag for its text view, whose delegate hears of it. */

/* NSTextViewDelegate's methods for attachment cells, as their
   documentation names them. */
@interface NSObject (MinkarTextAttachmentCellDelegate)
-(void)textView:(NSTextView *)textView clickedOnCell:(id <NSTextAttachmentCell>)cell inRect:(NSRect)cellFrame atIndex:(NSUInteger)charIndex;
-(void)textView:(NSTextView *)textView doubleClickedOnCell:(id <NSTextAttachmentCell>)cell inRect:(NSRect)cellFrame atIndex:(NSUInteger)charIndex;
-(void)textView:(NSTextView *)view draggedCell:(id <NSTextAttachmentCell>)cell inRect:(NSRect)rect event:(NSEvent *)event atIndex:(NSUInteger)charIndex;
@end

/* How far the pointer moves with the button down before a press becomes
   a drag. */
static const CGFloat kDragDistance=3;

@implementation NSTextAttachmentCell

-(NSTextAttachment *)attachment {
   return _attachment;
}

-(void)setAttachment:(NSTextAttachment *)attachment {
   _attachment=attachment;
}

-(NSSize)cellSize {
   NSImage *image=[self image];

   return (image!=nil)?[image size]:NSZeroSize;
}

/* The image's bottom on the baseline. */
-(NSPoint)cellBaselineOffset {
   return NSZeroPoint;
}

-(NSRect)cellFrameForTextContainer:(NSTextContainer *)textContainer proposedLineFragment:(NSRect)proposedRect glyphPosition:(NSPoint)glyphPoint characterIndex:(NSUInteger)characterIndex {
   NSRect result;

   result.origin=[self cellBaselineOffset];
   result.size=[self cellSize];
   return result;
}

-(BOOL)wantsToTrackMouse {
   return YES;
}

-(BOOL)wantsToTrackMouseForEvent:(NSEvent *)event inRect:(NSRect)rect ofView:(NSView *)view atCharacterIndex:(NSUInteger)characterIndex {
   return [self wantsToTrackMouse];
}

/* Until the button comes up (or, without untilMouseUp, the pointer leaves
   the cell): a release over the cell is a click, a double click with a
   second click, and moving the pointer with the button down is a drag; the
   text view's delegate is told, with the cell's frame and the character's
   index. YES when the mouse went up, as the documentation says. */
-(BOOL)trackMouse:(NSEvent *)event inRect:(NSRect)rect ofView:(NSView *)view atCharacterIndex:(NSUInteger)characterIndex untilMouseUp:(BOOL)untilMouseUp {
   NSWindow *window=[view window];
   id        delegate=[view isKindOfClass:[NSTextView class]]?[(NSTextView *)view delegate]:nil;
   NSPoint   start=[event locationInWindow];
   NSEvent  *current=event;

   [self highlight:YES withFrame:rect inView:view];
   while(window!=nil){
    NSPoint point;

    current=[window nextEventMatchingMask:NSLeftMouseUpMask|NSLeftMouseDraggedMask];
    point=[current locationInWindow];
    if([current type]==NSLeftMouseDragged){
     if(hypot(point.x-start.x,point.y-start.y)>=kDragDistance &&
        [delegate respondsToSelector:@selector(textView:draggedCell:inRect:event:atIndex:)]){
      [self highlight:NO withFrame:rect inView:view];
      [delegate textView:(NSTextView *)view draggedCell:self inRect:rect event:event atIndex:characterIndex];
      return YES;
     }
     if(!untilMouseUp && !NSMouseInRect([view convertPoint:point fromView:nil],rect,[view isFlipped])){
      [self highlight:NO withFrame:rect inView:view];
      return NO;
     }
     continue;
    }
    break;
   }
   [self highlight:NO withFrame:rect inView:view];
   if(window==nil || NSMouseInRect([view convertPoint:[current locationInWindow] fromView:nil],rect,[view isFlipped])){
    if([event clickCount]>=2 && [delegate respondsToSelector:@selector(textView:doubleClickedOnCell:inRect:atIndex:)])
     [delegate textView:(NSTextView *)view doubleClickedOnCell:self inRect:rect atIndex:characterIndex];
    else if([delegate respondsToSelector:@selector(textView:clickedOnCell:inRect:atIndex:)])
     [delegate textView:(NSTextView *)view clickedOnCell:self inRect:rect atIndex:characterIndex];
   }
   return YES;
}

-(BOOL)trackMouse:(NSEvent *)event inRect:(NSRect)rect ofView:(NSView *)view untilMouseUp:(BOOL)untilMouseUp {
   return [self trackMouse:event inRect:rect ofView:view atCharacterIndex:NSNotFound untilMouseUp:untilMouseUp];
}

-(void)highlight:(BOOL)highlight withFrame:(NSRect)frame inView:(NSView *)view {
   if(_isHighlighted==highlight)
    return;
   _isHighlighted=highlight;
   [view setNeedsDisplayInRect:frame];
}

-(void)drawWithFrame:(NSRect)frame inView:(NSView *)view characterIndex:(NSUInteger)characterIndex layoutManager:(NSLayoutManager *)layoutManager {
   [self drawWithFrame:frame inView:view characterIndex:characterIndex];
}

-(void)drawWithFrame:(NSRect)frame inView:(NSView *)view characterIndex:(NSUInteger)characterIndex {
   [self drawWithFrame:frame inView:view];
}

/* The image in the frame; highlighted, with a dark veil over it. */
-(void)drawWithFrame:(NSRect)frame inView:(NSView *)view {
   NSImage *image=[self image];

   if(image==nil)
    return;
   [image drawInRect:frame fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0 respectFlipped:YES hints:nil];
   if(_isHighlighted){
    [[NSColor colorWithCalibratedWhite:0 alpha:0.33] set];
    NSRectFillUsingOperation(frame,NSCompositeSourceAtop);
   }
}

@end
