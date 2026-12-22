/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See DCAppAttestService.h. The requests are noisy stubs: they say so
 * once in the system log.
 */

#import <DeviceCheck/DCAppAttestService.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
NSErrorDomain const DCErrorDomain = @"DCErrorDomain";

static void fail(void (^handler)(id, NSError *)) {
    if (handler == nil)
        return;
    NSError *error = [NSError errorWithDomain:DCErrorDomain code:DCErrorFeatureUnsupported userInfo:nil];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ handler(nil, error); });
}

@implementation DCAppAttestService

+ (DCAppAttestService *)sharedService {
    static DCAppAttestService *service;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ service = [[DCAppAttestService alloc] init]; });
    return service;
}

- (BOOL)isSupported {
    return NO;
}

- (void)generateKeyWithCompletionHandler:(void (^)(NSString *, NSError *))completionHandler {
    NSUnimplementedMethod();
    fail(completionHandler);
}

- (void)attestKey:(NSString *)keyId clientDataHash:(NSData *)clientDataHash
    completionHandler:(void (^)(NSData *, NSError *))completionHandler {
    NSUnimplementedMethod();
    fail(completionHandler);
}

- (void)generateAssertion:(NSString *)keyId clientDataHash:(NSData *)clientDataHash
    completionHandler:(void (^)(NSData *, NSError *))completionHandler {
    NSUnimplementedMethod();
    fail(completionHandler);
}

@end
