/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAGradientLayer.h>
#import <math.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings; the documentation gives the
   names only. Each holds its own name (decided 16 Dec 2026); see
   Docs/Licensing.md. Searched for in group cr/unsourced-9 (20 Dec 2026)
   without a source; not searched again (Docs/Licensing.md). */
NSString *const kCAGradientLayerAxial=@"kCAGradientLayerAxial";
NSString *const kCAGradientLayerRadial=@"kCAGradientLayerRadial";
NSString *const kCAGradientLayerConic=@"kCAGradientLayerConic";

@implementation CAGradientLayer

-init {
   self=[super init];
   if(self!=nil){
    _startPoint=CGPointMake(0.5,0);
    _endPoint=CGPointMake(0.5,1);
    _type=[kCAGradientLayerAxial copy];
    [self setNeedsDisplayOnBoundsChange:YES];
   }
   return self;
}

/* Minkar: a copy of another gradient layer (for its presentation layer). */
-initWithLayer:(id)other {
   CAGradientLayer *layer=other;

   self=[super initWithLayer:other];
   if(self==nil || ![layer isKindOfClass:[CAGradientLayer class]])
    return self;
   _colors=[layer->_colors copy];
   _locations=[layer->_locations copy];
   _startPoint=layer->_startPoint;
   _endPoint=layer->_endPoint;
   _type=[layer->_type copy];
   return self;
}

-(void)dealloc {
   [_colors release];
   [_locations release];
   [_type release];
   [super dealloc];
}

-(NSArray *)colors { return _colors; }
-(void)setColors:(NSArray *)colors {
   colors=[colors copy]; [_colors release]; _colors=colors;
   [self setNeedsDisplay];
}

-(NSArray *)locations { return _locations; }
-(void)setLocations:(NSArray *)locations {
   locations=[locations copy]; [_locations release]; _locations=locations;
   [self setNeedsDisplay];
}

-(CGPoint)startPoint { return _startPoint; }
-(void)setStartPoint:(CGPoint)point { _startPoint=point; [self setNeedsDisplay]; }

-(CGPoint)endPoint { return _endPoint; }
-(void)setEndPoint:(CGPoint)point { _endPoint=point; [self setNeedsDisplay]; }

-(CAGradientLayerType)type { return _type; }
-(void)setType:(CAGradientLayerType)type {
   type=[type copy]; [_type release]; _type=type;
   [self setNeedsDisplay];
}

/* The stop locations: the given ones, or evenly spaced from 0 to 1. */
static void stopLocations(NSArray *locations,NSUInteger count,CGFloat *result) {
   for(NSUInteger i=0;i<count;i++){
    if([locations count]==count)
     result[i]=[[locations objectAtIndex:i] doubleValue];
    else
     result[i]=(count>1)?(CGFloat)i/(count-1):0;
   }
}

/* A color's red, green, blue and alpha (gray colors have two components). */
static void rgba(CGColorRef color,CGFloat *result) {
   size_t         n=CGColorGetNumberOfComponents(color);
   const CGFloat *c=CGColorGetComponents(color);

   if(n>=4){
    result[0]=c[0]; result[1]=c[1]; result[2]=c[2]; result[3]=c[3];
   }
   else if(n==2){
    result[0]=result[1]=result[2]=c[0]; result[3]=c[1];
   }
   else {
    result[0]=result[1]=result[2]=0; result[3]=1;
   }
}

/* The color at t (0 to 1) between the stops. */
static void colorAt(CGFloat t,NSUInteger count,const CGFloat *locs,const CGFloat *comps,CGFloat *result) {
   if(t<=locs[0]){
    memcpy(result,comps,4*sizeof(CGFloat));
    return;
   }
   for(NSUInteger i=1;i<count;i++){
    if(t<=locs[i]){
     CGFloat span=locs[i]-locs[i-1];
     CGFloat f=(span>0)?(t-locs[i-1])/span:1;
     for(int k=0;k<4;k++)
      result[k]=comps[4*(i-1)+k]+(comps[4*i+k]-comps[4*(i-1)+k])*f;
     return;
    }
   }
   memcpy(result,comps+4*(count-1),4*sizeof(CGFloat));
}

-(void)drawInContext:(CGContextRef)context {
   NSUInteger count=[_colors count];

   if(count==0){
    [super drawInContext:context];
    return;
   }

   CGRect     bounds=[self bounds];
   CGFloat    locs[count];
   CGFloat    comps[4*count];
   CGPoint    start=CGPointMake(bounds.origin.x+_startPoint.x*bounds.size.width,bounds.origin.y+_startPoint.y*bounds.size.height);
   CGPoint    end=CGPointMake(bounds.origin.x+_endPoint.x*bounds.size.width,bounds.origin.y+_endPoint.y*bounds.size.height);

   stopLocations(_locations,count,locs);
   for(NSUInteger i=0;i<count;i++)
    rgba((CGColorRef)[_colors objectAtIndex:i],comps+4*i);

   CGContextSaveGState(context);
   CGContextClipToRect(context,bounds);

   if([_type isEqualToString:kCAGradientLayerConic]){
    /* Wedges around the center, each in the color of its middle angle. */
    const NSUInteger steps=360;
    CGFloat          a0=atan2(end.y-start.y,end.x-start.x);
    CGFloat          radius=hypot(bounds.size.width,bounds.size.height)*2;

    CGContextSetShouldAntialias(context,NO);
    for(NSUInteger i=0;i<steps;i++){
     CGFloat c[4];
     CGFloat from=a0+2*M_PI*i/steps,to=a0+2*M_PI*(i+1)/steps;

     colorAt((i+0.5)/steps,count,locs,comps,c);
     CGContextSetRGBFillColor(context,c[0],c[1],c[2],c[3]);
     CGContextBeginPath(context);
     CGContextMoveToPoint(context,start.x,start.y);
     CGContextAddLineToPoint(context,start.x+radius*cos(from),start.y+radius*sin(from));
     CGContextAddLineToPoint(context,start.x+radius*cos(to),start.y+radius*sin(to));
     CGContextClosePath(context);
     CGContextFillPath(context);
    }
   }
   else {
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGGradientRef   gradient=CGGradientCreateWithColorComponents(space,comps,locs,count);
    CGGradientDrawingOptions options=kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation;

    if([_type isEqualToString:kCAGradientLayerRadial]){
     CGFloat rx=fabs(end.x-start.x),ry=fabs(end.y-start.y);

     if(rx>0 && ry>0){
      CGContextTranslateCTM(context,start.x,start.y);
      CGContextScaleCTM(context,1,ry/rx);
      CGContextDrawRadialGradient(context,gradient,CGPointZero,0,CGPointZero,rx,options);
     }
    }
    else
     CGContextDrawLinearGradient(context,gradient,start,end,options);

    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
   }
   CGContextRestoreGState(context);
}

@end
