#import <Foundation/NSObject.h>
#import <QuartzCore/CABase.h>
#import <QuartzCore/CAMediaTiming.h>
#import <QuartzCore/CAAction.h>
#include <os/availability.h>

@class CAMediaTimingFunction, CAAnimation;

CA_EXPORT NSString *const kCATransitionFade;
CA_EXPORT NSString *const kCATransitionMoveIn;
CA_EXPORT NSString *const kCATransitionPush;
CA_EXPORT NSString *const kCATransitionReveal;

CA_EXPORT NSString *const kCATransitionFromLeft;
CA_EXPORT NSString *const kCATransitionFromRight;
CA_EXPORT NSString *const kCATransitionFromTop;
CA_EXPORT NSString *const kCATransitionFromBottom;

/* Minkar: what an animation's delegate is told (API 10.12's protocol). */
@protocol CAAnimationDelegate <NSObject>
@optional
- (void)animationDidStart:(CAAnimation *)animation;
- (void)animationDidStop:(CAAnimation *)animation finished:(BOOL)finished;
@end

@interface CAAnimation : NSObject <NSCopying, CAMediaTiming, CAAction> {
    id _delegate;
    BOOL _removedOnCompletion;
    CAMediaTimingFunction *_timingFunction;
    BOOL _autoreverses;
    CFTimeInterval _beginTime;
    CFTimeInterval _duration;
    NSString *_fillMode;
    float _repeatCount;
    CFTimeInterval _repeatDuration;
    float _speed;
    CFTimeInterval _timeOffset;
}

+ animation;

@property(retain) id delegate;

@property(getter=isRemovedOnCompletion) BOOL removedOnCompletion;

@property(retain) CAMediaTimingFunction *timingFunction;

/* The frame rates the animation would rather be shown at (CAAnimation
   reference documentation, its preferredFrameRateRange page, written from
   the session's knowledge of that page, without network access to fetch
   it; to be checked by the audit). CAFrameRateRangeDefault by default;
   copies keep it. Kept outside the instance variables. Minkar's
   compositor shows every frame at the display's rate, which the range
   allows as a hint. */
@property CAFrameRateRange preferredFrameRateRange API_AVAILABLE(macos(12.0));

@end

@interface NSObject (CAAnimationDelegate)
- (void)animationDidStart:(CAAnimation *)animation;
- (void)animationDidStop:(CAAnimation *)animation finished:(BOOL)finished;
@end

#import <QuartzCore/CAPropertyAnimation.h>
#import <QuartzCore/CABasicAnimation.h>
#import <QuartzCore/CATransition.h>
#import <QuartzCore/CAAnimationGroup.h>
