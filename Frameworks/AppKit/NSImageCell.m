/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <sys/param.h>
#import <AppKit/NSImageCell.h>
#import <AppKit/NSImageView.h>
#import <AppKit/NSImageSymbolConfiguration.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSColor.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AppKit/NSGraphicsContext.h>
#import <Foundation/NSKeyedArchiver.h>

@implementation NSImageCell

-(void)encodeWithCoder:(NSCoder *)coder
{
   [super encodeWithCoder:coder];
   [coder encodeBool:_animates forKey:@"NSAnimates"];
   [coder encodeInt:_imageAlignment forKey:@"NSAlign"];
   [coder encodeInt:_imageScaling forKey:@"NSScale"];
   [coder encodeInt:_frameStyle forKey:@"NSStyle"];

}

-(id)initWithCoder:(NSCoder *)coder
{
   [super initWithCoder:coder];
   if([coder allowsKeyedCoding])
   {
      NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
      _animates       = [keyed decodeBoolForKey:@"NSAnimates"];
      _imageAlignment = [keyed decodeIntForKey:@"NSAlign"];
      _imageScaling   = [keyed decodeIntForKey:@"NSScale"];
      _frameStyle     = [keyed decodeIntForKey:@"NSStyle"];
   }
   else
      [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class],[coder class]];
   return self;

}

-(NSImage *)_imageValue {
   id result=[self image];

   if(result!=nil)
    return result;

   result=[self objectValue];
   if(![result isKindOfClass:[NSImage class]])
    result=nil;

   return result;
}

-(NSImageAlignment)imageAlignment {
    return _imageAlignment;
}

-(NSImageFrameStyle)imageFrameStyle {
    return _frameStyle;
}

-(NSImageScaling)imageScaling {
    return _imageScaling;
}

-(void)setImageAlignment:(NSImageAlignment)alignment {
    _imageAlignment = alignment;
}

-(void)setImageFrameStyle:(NSImageFrameStyle)frameStyle {
    _frameStyle = frameStyle;
}

-(void)setImageScaling:(NSImageScaling)imageScaling {
    _imageScaling = imageScaling;
}

// This function is duplicated in NSButtonCell, consolidate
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

-(NSRect)_scaledAndAlignedImageFrame:(NSRect)frame {
    NSSize imageSize=scaledImageSizeInFrameSize([[self _imageValue] size],frame.size,_imageScaling);

    switch (_imageAlignment) {
        default:
        case NSImageAlignCenter:
            frame.origin.x += (frame.size.width/2)-(imageSize.width/2);
            frame.origin.y += (frame.size.height/2)-(imageSize.height/2);
            break;

        case NSImageAlignTop:
            frame.origin.x += (frame.size.width/2)-(imageSize.width/2);
            frame.origin.y += frame.size.height-imageSize.height;
            break;

        case NSImageAlignTopLeft:
            frame.origin.y += frame.size.height-imageSize.height;
            break;

        case NSImageAlignTopRight:
            frame.origin.x += frame.size.width-imageSize.width;
            frame.origin.y += frame.size.height-imageSize.height;
            break;

        case NSImageAlignLeft:
            frame.origin.y += (frame.size.height/2)-(imageSize.height/2);
            break;

        case NSImageAlignBottom:
            frame.origin.x += (frame.size.width/2)-(imageSize.width/2);
            break;

        case NSImageAlignBottomLeft:
            break;

        case NSImageAlignBottomRight:
            frame.origin.x += frame.size.width-imageSize.width;
            break;

        case NSImageAlignRight:
            frame.origin.x += frame.size.width-imageSize.width;
            frame.origin.y += (frame.size.height/2)-(imageSize.height/2);
            break;
    }

   frame.size=imageSize;
   return frame;
}

-(void)drawInteriorWithFrame:(NSRect)controlFrame inView:(NSView *)control {
    if([self _imageValue]!=nil) {

        CGContextRef ctx=[[NSGraphicsContext currentContext] graphicsPort];
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx,controlFrame);

        NSRect drawInRect=[self _scaledAndAlignedImageFrame:controlFrame];

        if([control isFlipped]){
            CGAffineTransform flip={1,0,0,-1,0,controlFrame.size.height};

            CGContextConcatCTM(ctx,flip);
        }

        NSImage *image=[self _imageValue];

        /* An image view's tint colors a template image. */
        if([control isKindOfClass:[NSImageView class]] && [image isTemplate] && [(NSImageView *)control contentTintColor]!=nil)
            image=[image imageWithTintColor:[(NSImageView *)control contentTintColor]];
        [image drawInRect:drawInRect fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];

        CGContextRestoreGState(ctx);
    }
}

/* How far each frame style insets the image, as drawWithFrame: draws it. */
static CGFloat frameInset(NSImageFrameStyle style) {
   switch(style){
    case NSImageFramePhoto: return 2;
    case NSImageFrameGrayBezel: return 6;
    case NSImageFrameGroove: return 4;
    case NSImageFrameButton: return 4;
    default: return 0;
   }
}

/* The image's size and the frame around it. */
-(NSSize)cellSize {
   CGFloat  inset=frameInset(_frameStyle);
   NSImage *image=[self _imageValue];
   NSSize   size=(image!=nil)?[image size]:NSZeroSize;

   return NSMakeSize(size.width+2*inset,size.height+2*inset);
}

-(void)drawWithFrame:(NSRect)frame inView:(NSView *)control {

   switch(_frameStyle){

    case NSImageFrameNone:
     break;

    case NSImageFramePhoto:;
     NSRect shadow=frame;
     shadow.size.height--;
     shadow.size.width--;
     shadow.origin.x++;
     [[NSColor darkGrayColor] set];
     NSRectFillUsingOperation(shadow,NSCompositeSourceOver);
     shadow.origin.x--;
     shadow.origin.y++;
     [[NSColor whiteColor] set];
     NSRectFillUsingOperation(shadow,NSCompositeCopy);
     frame=NSInsetRect(frame,2,2);
     break;

    /* A light grey rounded well with a thin border (gray bezel), a thin
       rounded outline (groove) or a push button's face (button), as the
       reference platform draws image frames now. */
    case NSImageFrameGrayBezel:{
     NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame,0.5,0.5) xRadius:4 yRadius:4];

     [_NSControlGray(0.84) setFill];
     [path fill];
     [_NSControlGray(0.76) setStroke];
     [path stroke];
     frame=NSInsetRect(frame,6,6);
    }
     break;

    case NSImageFrameGroove:{
     NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame,0.5,0.5) xRadius:4 yRadius:4];

     [_NSControlGray(0.72) setStroke];
     [path stroke];
     frame=NSInsetRect(frame,4,4);
    }
     break;

    case NSImageFrameButton:
     [_NSGraphicsStyleForView(control) drawPushButtonNormalInRect:frame defaulted:NO];
     frame=NSInsetRect(frame,4,4);
     break;
   }

   [self drawInteriorWithFrame:frame inView:control];
}

@end

/* Minkar: whether an image view animates is kept in its cell, as a nib
   keeps it (NSAnimates); NSImageView reads and sets it here. */
@implementation NSImageCell (MinkarAnimates)

-(BOOL)_animates {
   return _animates;
}

-(void)_setAnimates:(BOOL)flag {
   _animates=flag;
}

@end
