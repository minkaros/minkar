/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSShadow.h>
#import <AppKit/NSGraphicsContext.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSColor.h>
#import <Foundation/NSException.h>
#import "NSAppKitSecureDecoding.h"

@interface NSColor(NSAppKitPrivate)
-(CGColorRef)CGColorRef;
@end

@implementation NSShadow

-init {
   _offset=NSMakeSize(0,0); // what is the default?
   _color=[[NSColor colorWithGenericGamma22White:0 alpha:1.0/3.0] retain];
   _blurRadius=0;
   return self;
}

-(void)dealloc {
   [_color release];
   [super dealloc];
}

/* Archiving (the documentation of NSSecureCoding).
   MINKAR-INTERFACE-UNSOURCED: the keys a shadow is archived under; the
   tree did not archive shadows and no public source gives the
   reference's keys, so each holds its own name. The color is read with
   its class; the offset and the blur radius are finite and at most
   MAX_DECODED_SHADOW_LENGTH points (Minkar's own bound: the blur radius
   sizes what is drawn), the radius not negative. */
+(BOOL)supportsSecureCoding {
   return YES;
}

#define MAX_DECODED_SHADOW_LENGTH 100000.0

-(void)encodeWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   [coder encodeDouble:_offset.width forKey:@"NSShadowOffsetWidth"];
   [coder encodeDouble:_offset.height forKey:@"NSShadowOffsetHeight"];
   [coder encodeDouble:_blurRadius forKey:@"NSShadowBlurRadius"];
   [coder encodeObject:_color forKey:@"NSShadowColor"];
}

-initWithCoder:(NSCoder *)coder {
   double   width,height,radius;
   NSColor *color;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"NSShadow can not initWithCoder:%@",[coder class]];
    return nil;
   }
   if((self=[self init])==nil)
    return nil;
   width=[coder decodeDoubleForKey:@"NSShadowOffsetWidth"];
   height=[coder decodeDoubleForKey:@"NSShadowOffsetHeight"];
   radius=[coder decodeDoubleForKey:@"NSShadowBlurRadius"];
   color=[coder decodeObjectOfClass:[NSColor class] forKey:@"NSShadowColor"];
   if(!NSAppKitDecodedNumberIsValid(width,-MAX_DECODED_SHADOW_LENGTH,MAX_DECODED_SHADOW_LENGTH) ||
      !NSAppKitDecodedNumberIsValid(height,-MAX_DECODED_SHADOW_LENGTH,MAX_DECODED_SHADOW_LENGTH) ||
      !NSAppKitDecodedNumberIsValid(radius,0,MAX_DECODED_SHADOW_LENGTH) || NSAppKitDecodingHasFailed(coder)){
    NSAppKitDecodingFailed(coder,@"The shadow could not be read");
    [self release];
    return nil;
   }
   _offset=NSMakeSize(width,height);
   _blurRadius=radius;
   /* No color in the archive: the default one init gave. */
   if(color!=nil)
    [self setShadowColor:color];
   return self;
}

-copyWithZone:(NSZone *)zone {
   NSShadow *copy=NSCopyObject(self,0,zone);
   
   copy->_color=[_color copy];
   
   return copy;
}

-(NSSize)shadowOffset {
   return _offset;
}

-(NSColor *)shadowColor {
   return _color;
}

-(CGFloat)shadowBlurRadius {
   return _blurRadius;
}

-(void)setShadowOffset:(NSSize)offset {
   _offset=offset;
}

-(void)setShadowColor:(NSColor *)color {
   color=[color copy];
   [_color release];
   _color=color;
}

-(void)setShadowBlurRadius:(CGFloat)radius {
   _blurRadius=radius;
}

-(void)set {
   CGContextRef context=[[NSGraphicsContext currentContext] graphicsPort];
   CGColorRef   color=[_color CGColorRef];
   
   CGContextSetShadowWithColor(context,_offset,_blurRadius,color);

   CGColorRelease(color);
}

@end
