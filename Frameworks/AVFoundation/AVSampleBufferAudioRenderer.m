/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The audio sample buffer renderer and the render synchronizer (VSCodium
 * imports them, 19 Dec 2026). See the header.
 */

#import <AVFoundation/AVSampleBufferAudioRenderer.h>
#import <AVFoundation/AVError.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED: the strings of the two notifications: the
   documentation gives the names, not the strings. Each holds its own name
   (decided 16 Dec 2026). */
NSNotificationName const AVSampleBufferAudioRendererOutputConfigurationDidChangeNotification =
    @"AVSampleBufferAudioRendererOutputConfigurationDidChangeNotification";
NSNotificationName const AVSampleBufferAudioRendererWasFlushedAutomaticallyNotification =
    @"AVSampleBufferAudioRendererWasFlushedAutomaticallyNotification";

@implementation AVSampleBufferAudioRenderer {
    CMTimebaseRef _timebase;    /* retained */
    AVQueuedSampleBufferRenderingStatus _status;
    NSError *_error;
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        CMTimebaseCreateWithSourceClock(kCFAllocatorDefault, CMClockGetHostTimeClock(), &_timebase);
        _volume = 1;
    }
    return self;
}

- (void)dealloc {
    if (_timebase != NULL)
        CFRelease(_timebase);
}

- (CMTimebaseRef)timebase {
    return _timebase;
}

/* Used by the synchronizer: its timebase is the renderer's. */
- (void)_setTimebase:(CMTimebaseRef)timebase {
    if (timebase != NULL)
        CFRetain(timebase);
    if (_timebase != NULL)
        CFRelease(_timebase);
    _timebase = timebase;
}

- (AVQueuedSampleBufferRenderingStatus)status {
    @synchronized (self) {
        return _status;
    }
}

- (NSError *)error {
    @synchronized (self) {
        return _error;
    }
}

- (void)enqueueSampleBuffer:(CMSampleBufferRef)sampleBuffer {
    NSUnimplementedMethod();
    @synchronized (self) {
        _status = AVQueuedSampleBufferRenderingStatusFailed;
        if (_error == nil)
            _error = [NSError errorWithDomain:AVFoundationErrorDomain code:AVErrorUnknown userInfo:nil];
    }
}

- (void)flush {
}

- (void)flushFromSourceTime:(CMTime)time completionHandler:(void (^)(BOOL))completionHandler {
    dispatch_async(dispatch_get_main_queue(), ^{
        completionHandler(YES);
    });
}

/* Nothing is queued: it is always ready for more. */
- (BOOL)isReadyForMoreMediaData {
    return YES;
}

- (BOOL)hasSufficientMediaDataForReliablePlaybackStart {
    return NO;
}

- (void)requestMediaDataWhenReadyOnQueue:(dispatch_queue_t)queue usingBlock:(void (^)(void))block {
    dispatch_async(queue, block);
}

- (void)stopRequestingMediaData {
}

@end

@interface AVSampleBufferRenderSynchronizerObserver : NSObject
@property (strong) dispatch_source_t timer;
@end

@implementation AVSampleBufferRenderSynchronizerObserver
@end

@implementation AVSampleBufferRenderSynchronizer {
    CMTimebaseRef _timebase;    /* retained */
    NSMutableArray *_renderers;
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        CMTimebaseCreateWithSourceClock(kCFAllocatorDefault, CMClockGetHostTimeClock(), &_timebase);
        _renderers = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    if (_timebase != NULL)
        CFRelease(_timebase);
}

- (CMTimebaseRef)timebase {
    return _timebase;
}

- (float)rate {
    return (float)CMTimebaseGetRate(_timebase);
}

- (void)setRate:(float)rate {
    CMTimebaseSetRate(_timebase, rate);
}

- (void)setRate:(float)rate time:(CMTime)time {
    CMTimebaseSetRateAndAnchorTime(_timebase, rate, time, CMClockGetTime(CMClockGetHostTimeClock()));
}

- (CMTime)currentTime {
    return CMTimebaseGetTime(_timebase);
}

- (NSArray *)renderers {
    @synchronized (self) {
        return [_renderers copy];
    }
}

/* A renderer added plays to the synchronizer's timebase. */
- (void)addRenderer:(id<AVQueuedSampleBufferRendering>)renderer {
    @synchronized (self) {
        if ([_renderers containsObject:renderer])
            return;
        [_renderers addObject:renderer];
    }
    if ([renderer respondsToSelector:@selector(_setTimebase:)])
        [(id)renderer _setTimebase:_timebase];
    else if ([renderer respondsToSelector:@selector(setControlTimebase:)])
        [(AVSampleBufferDisplayLayer *)renderer setControlTimebase:_timebase];
}

- (void)removeRenderer:(id<AVQueuedSampleBufferRendering>)renderer atTime:(CMTime)time
     completionHandler:(void (^)(BOOL))completionHandler {
    BOOL removed;
    @synchronized (self) {
        removed = [_renderers containsObject:renderer];
        [_renderers removeObject:renderer];
    }
    if (completionHandler != nil)
        dispatch_async(dispatch_get_main_queue(), ^{
            completionHandler(removed);
        });
}

/* The block gets the timebase's time every interval, while the rate is
   not 0 (as playback goes on). */
- (id)addPeriodicTimeObserverForInterval:(CMTime)interval queue:(dispatch_queue_t)queue
                              usingBlock:(void (^)(CMTime))block {
    AVSampleBufferRenderSynchronizerObserver *observer = [AVSampleBufferRenderSynchronizerObserver new];
    double seconds = CMTimeGetSeconds(interval);
    CMTimebaseRef timebase = _timebase;
    if (!(seconds > 0))
        [NSException raise:NSInvalidArgumentException format:@"the interval must be positive"];
    observer.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue ?: dispatch_get_main_queue());
    CFRetain(timebase);
    dispatch_source_set_timer(observer.timer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)),
                              (uint64_t)(seconds * NSEC_PER_SEC), (uint64_t)(seconds * NSEC_PER_SEC) / 10);
    dispatch_source_set_event_handler(observer.timer, ^{
        if (CMTimebaseGetRate(timebase) != 0)
            block(CMTimebaseGetTime(timebase));
    });
    dispatch_source_set_cancel_handler(observer.timer, ^{
        CFRelease(timebase);
    });
    dispatch_resume(observer.timer);
    return observer;
}

- (void)removeTimeObserver:(id)observer {
    if ([observer isKindOfClass:[AVSampleBufferRenderSynchronizerObserver class]])
        dispatch_source_cancel(((AVSampleBufferRenderSynchronizerObserver *)observer).timer);
}

@end
