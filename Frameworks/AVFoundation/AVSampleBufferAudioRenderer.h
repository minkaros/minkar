/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <AVFoundation/AVSampleBufferDisplayLayer.h>

NS_ASSUME_NONNULL_BEGIN

/*
 * Audio from sample buffers. Minkar does not play queued audio sample
 * buffers yet: enqueueing one is a noisy stub, and the renderer fails
 * (status Failed, AVErrorUnknown), as the documentation has a renderer
 * that cannot render do. Volume, mute and the output device are kept.
 */
/* Posted when the output's configuration changes, and when the renderer
   flushes by itself: Minkar's renderer does neither, so neither is posted
   (group cr/iina-utm-libs, 19 Dec 2026; IINA observes them). */
FOUNDATION_EXPORT NSNotificationName const AVSampleBufferAudioRendererOutputConfigurationDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const AVSampleBufferAudioRendererWasFlushedAutomaticallyNotification;

@interface AVSampleBufferAudioRenderer : NSObject <AVQueuedSampleBufferRendering>
@property (readonly) AVQueuedSampleBufferRenderingStatus status;
@property (readonly, nullable) NSError *error;
@property (copy, nullable) NSString *audioOutputDeviceUniqueID;
@property float volume;
@property (getter=isMuted) BOOL muted;
- (void)flushFromSourceTime:(CMTime)time completionHandler:(void (^)(BOOL flushSucceeded))completionHandler;
@end

/*
 * The clock that renderers play to: a timebase on the host clock, set by
 * rate and time. Renderers added share its timebase.
 */
@interface AVSampleBufferRenderSynchronizer : NSObject
@property (readonly, retain) __attribute__((NSObject)) CMTimebaseRef timebase;
@property float rate;
- (void)setRate:(float)rate time:(CMTime)time;
- (CMTime)currentTime;
@property (readonly) NSArray<id<AVQueuedSampleBufferRendering>> *renderers;
- (void)addRenderer:(id<AVQueuedSampleBufferRendering>)renderer;
- (void)removeRenderer:(id<AVQueuedSampleBufferRendering>)renderer atTime:(CMTime)time
     completionHandler:(nullable void (^)(BOOL didRemoveRenderer))completionHandler;
- (id)addPeriodicTimeObserverForInterval:(CMTime)interval queue:(nullable dispatch_queue_t)queue
                              usingBlock:(void (^)(CMTime time))block;
- (void)removeTimeObserver:(id)observer;
@end

NS_ASSUME_NONNULL_END
