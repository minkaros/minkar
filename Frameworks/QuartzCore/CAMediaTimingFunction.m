#import <QuartzCore/CAMediaTimingFunction.h>
#import <Foundation/NSString.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSError.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/FoundationErrors.h>
#include <math.h>

NSString * const kCAMediaTimingFunctionLinear=@"kCAMediaTimingFunctionLinear";
NSString * const kCAMediaTimingFunctionEaseIn=@"kCAMediaTimingFunctionEaseIn";
NSString * const kCAMediaTimingFunctionEaseOut=@"kCAMediaTimingFunctionEaseOut";
NSString * const kCAMediaTimingFunctionEaseInEaseOut=@"kCAMediaTimingFunctionEaseInEaseOut";
NSString * const kCAMediaTimingFunctionDefault=@"kCAMediaTimingFunctionDefault";

@implementation CAMediaTimingFunction

-initWithControlPoints:(float)c1x :(float)c1y :(float)c2x :(float)c2y {
   _c1x=c1x;
   _c1y=c1y;
   _c2x=c2x;
   _c2y=c2y;
   return self;
}

+functionWithControlPoints:(float)c1x :(float)c1y :(float)c2x :(float)c2y {
   return [[[self alloc] initWithControlPoints:c1x:c1y:c2x:c2y] autorelease];
}

+functionWithName:(NSString *)name {
   if([name isEqualToString:kCAMediaTimingFunctionLinear])
    return [self functionWithControlPoints:0:0:1:1];
   if([name isEqualToString:kCAMediaTimingFunctionEaseIn])
    return [self functionWithControlPoints:0.5:0:1:1];
   if([name isEqualToString:kCAMediaTimingFunctionEaseOut])
    return [self functionWithControlPoints:0:0:0.5:1];
   if([name isEqualToString:kCAMediaTimingFunctionEaseInEaseOut])
    return [self functionWithControlPoints:0.5:0:0.5:1];
   if([name isEqualToString:kCAMediaTimingFunctionDefault])
    return [self functionWithControlPoints:0.25:0.1:0.25:1];
    
   return nil;
}

-(void)getControlPointAtIndex:(size_t)index values:(float[2])ptr {

   switch(index){
   
    default:
    case 0:
     ptr[0]=0;
     ptr[1]=0;
     break;
     
    case 1:
     ptr[0]=_c1x;
     ptr[1]=_c1y;
     break;

    case 2:
     ptr[0]=_c2x;
     ptr[1]=_c2y;
     break;

    case 3:
     ptr[0]=1;
     ptr[1]=1;
     break;
     
   }
}

/* Archiving (the documentation of NSSecureCoding).
   MINKAR-INTERFACE-UNSOURCED: the key the control points are archived
   under; the tree did not archive timing functions and no public source
   gives the reference's key, so it holds its own name. The two inner
   control points are four numbers: each x from 0 to 1, as the
   documentation of functionWithControlPoints:::: requires, each y finite
   and at most MAX_DECODED_TIMING_Y from 0 (Minkar's own bound; a y outside
   0 to 1 overshoots). */
#define MAX_DECODED_TIMING_Y 1000.0

+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSArray *points=[NSArray arrayWithObjects:[NSNumber numberWithFloat:_c1x],[NSNumber numberWithFloat:_c1y],
    [NSNumber numberWithFloat:_c2x],[NSNumber numberWithFloat:_c2y],nil];

   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   [coder encodeObject:points forKey:@"CAMediaTimingFunctionControlPoints"];
}

static BOOL inRange(id value,double min,double max){
   double number;

   if(![value isKindOfClass:[NSNumber class]])
    return NO;
   number=[value doubleValue];
   return isfinite(number) && number>=min && number<=max;
}

-initWithCoder:(NSCoder *)coder {
   NSArray *points;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"CAMediaTimingFunction can not initWithCoder:%@",[coder class]];
    return nil;
   }
   points=[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class],[NSNumber class],nil]
                                forKey:@"CAMediaTimingFunctionControlPoints"];
   if(![points isKindOfClass:[NSArray class]] || [points count]!=4 ||
      !inRange([points objectAtIndex:0],0,1) || !inRange([points objectAtIndex:1],-MAX_DECODED_TIMING_Y,MAX_DECODED_TIMING_Y) ||
      !inRange([points objectAtIndex:2],0,1) || !inRange([points objectAtIndex:3],-MAX_DECODED_TIMING_Y,MAX_DECODED_TIMING_Y) ||
      ([coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn && [coder error]!=nil)){
    if([coder requiresSecureCoding] || [coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn)
     [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError
       userInfo:[NSDictionary dictionaryWithObject:@"The timing function could not be read" forKey:NSDebugDescriptionErrorKey]]];
    [self release];
    return nil;
   }
   return [self initWithControlPoints:[[points objectAtIndex:0] floatValue]:[[points objectAtIndex:1] floatValue]
                                     :[[points objectAtIndex:2] floatValue]:[[points objectAtIndex:3] floatValue]];
}

@end
