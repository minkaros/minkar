#import <QuartzCore/CATransition.h>
#import <Foundation/NSZone.h>
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <QuartzCore/CALayer.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of the transition types and
   subtypes (kCATransitionFade ... kCATransitionFromBottom) and of the
   kCATransition action key: the documentation gives the names, not the
   strings. Each holds its own name (decided 16 Dec 2026; group
   cr/iina-utm-libs, 19 Dec 2026, as IINA imports kCATransition,
   kCATransitionPush, kCATransitionFromLeft and kCATransitionFromRight,
   which CAAnimation.h declared and nothing defined). Searched for in group
   cr/unsourced-9 (20 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
NSString *const kCATransitionFade=@"kCATransitionFade";
NSString *const kCATransitionMoveIn=@"kCATransitionMoveIn";
NSString *const kCATransitionPush=@"kCATransitionPush";
NSString *const kCATransitionReveal=@"kCATransitionReveal";
NSString *const kCATransitionFromLeft=@"kCATransitionFromLeft";
NSString *const kCATransitionFromRight=@"kCATransitionFromRight";
NSString *const kCATransitionFromTop=@"kCATransitionFromTop";
NSString *const kCATransitionFromBottom=@"kCATransitionFromBottom";
NSString *const kCATransition=@"kCATransition";

@implementation CATransition

-init {
   if((self=[super init])==nil)
    return nil;
   _type=[kCATransitionFade copy];
   _endProgress=1;
   return self;
}

-(void)dealloc {
   [_type release];
   [_subtype release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   CATransition *copy=[super copyWithZone:zone];

   [copy->_type release];
   copy->_type=[_type copy];
   copy->_subtype=[_subtype copy];
   copy->_startProgress=_startProgress;
   copy->_endProgress=_endProgress;
   return copy;
}

-(NSString *)type {
   return _type;
}

-(void)setType:(NSString *)value {
   value=[value copy];
   [_type release];
   _type=value;
}

-(NSString *)subtype {
   return _subtype;
}

-(void)setSubtype:(NSString *)value {
   value=[value copy];
   [_subtype release];
   _subtype=value;
}

-(float)startProgress {
  return _startProgress;
}

-(void)setStartProgress:(float)value {
   _startProgress=value;
}

-(float)endProgress {
   return _endProgress;
}

-(void)setEndProgress:(float)value {
   _endProgress=value;
}

@end
