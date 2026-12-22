#include <mach/mach_time.h>
#import <QuartzCore/CABase.h>
#import <Foundation/NSString.h>

static double conversionFactor(){
   struct mach_timebase_info timebase;
   kern_return_t error;
   
   if((mach_timebase_info(&timebase))!=KERN_SUCCESS){
    NSLog(@"mach_timebase_info returned %d",error);
    return 1;
   }

   return  0.000000001 * ((double)timebase.numer/(double)timebase.denom);
}

CFTimeInterval CACurrentMediaTime(void) {
   uint64_t value=mach_absolute_time();

   return ((double) value)*conversionFactor();
}


/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause). */
CAFrameRateRange CAFrameRateRangeMake(float minimum, float maximum, float preferred) {
   CAFrameRateRange range={ minimum, maximum, preferred };
   return range;
}

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the members of CAFrameRateRangeDefault: the
   documentation gives the name, not the numbers. All three are 0, the
   value a range nobody set has (CAMetalDisplayLink's starts so); Minkar
   reads it as "the display's own rate". Searched for in group
   cr/unsourced-9 (20 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
const CAFrameRateRange CAFrameRateRangeDefault={ 0, 0, 0 };

bool CAFrameRateRangeIsEqualToRange(CAFrameRateRange range, CAFrameRateRange other) {
   return range.minimum==other.minimum && range.maximum==other.maximum && range.preferred==other.preferred;
}
