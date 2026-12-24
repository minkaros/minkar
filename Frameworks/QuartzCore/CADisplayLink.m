/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CADisplayLink (UTM and VSCodium ask NSView, NSWindow and NSScreen for
 * one, group cr/appkit-selectors-4). Written from the class's public
 * documentation: added to a run loop in one or more modes it calls its
 * target once a frame; paused it does not; invalidated it leaves every
 * run loop and releases its target. Here each mode a link is added to gets
 * a timer of the frame's length, aligned to the frame clock NSScreen's
 * lastDisplayUpdateTimestamp uses.
 */

#import <QuartzCore/CADisplayLinkPrivate.h>
#include <math.h>

/* What the timers call: the link, not retained, so that the link (which
   owns the timers) can go when it is invalidated. */
@interface _CADisplayLinkTick : NSObject {
@public
    CADisplayLink *_link;
}
@end

@interface CADisplayLink () {
    id _target;
    SEL _selector;
    CFTimeInterval (^_refreshInterval)(void);
    BOOL (^_shouldFire)(void);
    NSMutableArray *_timers;        /* one for each run loop and mode */
    NSMutableArray *_places;        /* [run loop, mode] of each timer */
    _CADisplayLinkTick *_tick;
    CFTimeInterval _timestamp;
    CFTimeInterval _duration;
    CFTimeInterval _lastFired;
    BOOL _paused;
    BOOL _invalid;
    CAFrameRateRange _range;
}
- (void)_frame;
@end

@implementation _CADisplayLinkTick

- (void)fire:(NSTimer *)timer {
    [_link _frame];
}

@end

@implementation CADisplayLink

- (instancetype)_initWithTarget:(id)target selector:(SEL)selector
                refreshInterval:(CFTimeInterval (^)(void))refreshInterval
                     shouldFire:(BOOL (^)(void))shouldFire {
    if ((self = [super init]) != nil) {
        _target = [target retain];
        _selector = selector;
        _refreshInterval = [refreshInterval copy];
        _shouldFire = [shouldFire copy];
        _timers = [[NSMutableArray alloc] init];
        _places = [[NSMutableArray alloc] init];
        _tick = [[_CADisplayLinkTick alloc] init];
        _tick->_link = self;
        _range = CAFrameRateRangeMake(0, 0, 0);
        _duration = [self _displayInterval];
    }
    return self;
}

- (void)dealloc {
    [self invalidate];
    [_timers release];
    [_places release];
    [_tick release];
    [_refreshInterval release];
    [_shouldFire release];
    [super dealloc];
}

/* The display's frame length, a 60 Hz frame when it does not say. */
- (CFTimeInterval)_displayInterval {
    CFTimeInterval interval = _refreshInterval != nil ? _refreshInterval() : 0;

    return interval > 0 ? interval : 1.0 / 60;
}

/* How often the target is called: the display's rate, or the preferred
   one when it is slower. */
- (CFTimeInterval)_callInterval {
    CFTimeInterval display = [self _displayInterval];
    float rate = _range.preferred > 0 ? _range.preferred : _range.maximum;

    if (rate > 0 && 1.0 / rate > display)
        return 1.0 / rate;
    return display;
}

- (NSTimer *)_newTimer {
    CFTimeInterval interval = [self _displayInterval];
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval next = (floor(now / interval) + 1) * interval;
    NSDate *start = [NSDate dateWithTimeIntervalSinceNow:next - now];

    return [[NSTimer alloc] initWithFireDate:start interval:interval target:_tick
                                    selector:@selector(fire:) userInfo:nil repeats:YES];
}

- (void)addToRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode {
    NSArray *place;
    NSTimer *timer;

    if (_invalid || runloop == nil || mode == nil)
        return;
    place = [NSArray arrayWithObjects:runloop, mode, nil];
    if ([_places containsObject:place])
        return;
    timer = [self _newTimer];
    [runloop addTimer:timer forMode:mode];
    [_timers addObject:timer];
    [_places addObject:place];
    [timer release];
    /* The run loop keeps the link while it is added to it. */
    if ([_timers count] == 1)
        [self retain];
}

- (void)removeFromRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode {
    NSUInteger index = [_places indexOfObject:[NSArray arrayWithObjects:runloop, mode, nil]];

    if (runloop == nil || mode == nil || index == NSNotFound)
        return;
    [[_timers objectAtIndex:index] invalidate];
    [_timers removeObjectAtIndex:index];
    [_places removeObjectAtIndex:index];
    if ([_timers count] == 0)
        [self release];
}

- (void)invalidate {
    id target;

    if (_invalid)
        return;
    _invalid = YES;
    target = _target;
    _target = nil;
    [self retain];
    while ([_timers count] > 0) {
        NSArray *place = [_places objectAtIndex:0];

        [self removeFromRunLoop:[place objectAtIndex:0] forMode:[place objectAtIndex:1]];
    }
    [target release];
    [self release];
}

/* A frame: the target is called unless the link is paused, its view is
   not on screen, or the preferred rate skips this frame. */
- (void)_frame {
    CFTimeInterval interval, now, call;

    if (_invalid || _paused)
        return;
    interval = [self _displayInterval];
    now = CACurrentMediaTime();
    call = [self _callInterval];
    if (_lastFired > 0 && now - _lastFired < call - interval / 2)
        return;
    if (_shouldFire != nil && !_shouldFire())
        return;
    _duration = interval;
    _timestamp = floor(now / interval) * interval;
    _lastFired = now;
    [[self retain] autorelease];
    [_target performSelector:_selector withObject:self];
}

- (CFTimeInterval)timestamp {
    return _timestamp;
}

- (CFTimeInterval)duration {
    return _duration;
}

- (CFTimeInterval)targetTimestamp {
    return _timestamp + [self _callInterval];
}

- (BOOL)isPaused {
    return _paused;
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
}

- (CAFrameRateRange)preferredFrameRateRange {
    return _range;
}

- (void)setPreferredFrameRateRange:(CAFrameRateRange)range {
    _range = range;
}

- (NSInteger)preferredFramesPerSecond {
    return (NSInteger)lroundf(_range.preferred);
}

- (void)setPreferredFramesPerSecond:(NSInteger)framesPerSecond {
    float rate = framesPerSecond > 0 ? (float)framesPerSecond : 0;

    _range = CAFrameRateRangeMake(rate, rate, rate);
}

@end
