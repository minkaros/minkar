/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/NSURLProtocol.h>

@class NSMutableArray, NSThread, NSURLSessionDataTask;

/* The https loader of NSURLConnection (and so of NSData and NSString with
 * a URL): the request goes through NSURLSession, which speaks TLS, and its
 * answer reaches the client on the thread and in the run loop modes the
 * connection was scheduled in. */
@interface NSURLProtocol_session : NSURLProtocol {
    NSMutableArray *_modes;
    NSThread *_thread;
    NSURLSessionDataTask *_task;
    BOOL _stopped;
}
@end
