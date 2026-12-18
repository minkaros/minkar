#import <AppKit/NSCIImageRep.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSGraphicsContextFunctions.h>
#import <CoreImage/CIContext.h>

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause):
   NSCIImageRep, after AppKit's documentation of the class. Its size is the
   image's extent; it draws through a CIContext made on the current
   graphics context. An image with an infinite or empty extent draws
   nothing. */
@implementation NSCIImageRep

+(instancetype)imageRepWithCIImage:(CIImage *)image {
   return [[[self alloc] initWithCIImage:image] autorelease];
}

-(instancetype)initWithCIImage:(CIImage *)image {
   if((self=[super init])==nil)
    return nil;
   _CIImage=[image retain];

   CGRect extent=[image extent];

   if(!CGRectIsInfinite(extent) && !CGRectIsNull(extent)){
    [self setSize:NSMakeSize(extent.size.width,extent.size.height)];
    [self setPixelsWide:(NSInteger)extent.size.width];
    [self setPixelsHigh:(NSInteger)extent.size.height];
   }
   [self setAlpha:YES];
   [self setColorSpaceName:NSCalibratedRGBColorSpace];
   [self setBitsPerSample:8];
   return self;
}

-(void)dealloc {
   [_CIImage release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   NSCIImageRep *copy=[super copyWithZone:zone];

   copy->_CIImage=[_CIImage retain];
   return copy;
}

-(CIImage *)CIImage {
   return _CIImage;
}

-(BOOL)drawInRect:(NSRect)rect {
   CGContextRef context=NSCurrentGraphicsPort();
   CGRect       extent=[_CIImage extent];

   if(context==NULL || _CIImage==nil || CGRectIsInfinite(extent) || CGRectIsNull(extent) || CGRectIsEmpty(extent))
    return NO;
   [[CIContext contextWithCGContext:context options:nil] drawImage:_CIImage inRect:rect fromRect:extent];
   return YES;
}

-(BOOL)draw {
   NSSize size=[self size];

   return [self drawInRect:NSMakeRect(0,0,size.width,size.height)];
}

@end


@implementation CIImage(CIImageRepAdditions)

-initWithBitmapImageRep:(NSBitmapImageRep *)bitmapImageRep {
   return [self initWithCGImage:[bitmapImageRep CGImage]];
}

@end
