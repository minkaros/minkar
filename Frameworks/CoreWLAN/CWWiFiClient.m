/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See CWWiFiClient.h.
 */

#import <CoreWLAN/CWWiFiClient.h>

@implementation CWWiFiClient

+ (CWWiFiClient *)sharedWiFiClient {
    static CWWiFiClient *client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ client = [[CWWiFiClient alloc] init]; });
    return client;
}

+ (NSArray<NSString *> *)interfaceNames {
    return @[];
}

- (instancetype)init {
    return [super init];
}

- (CWInterface *)interface {
    return nil;
}

- (CWInterface *)interfaceWithName:(NSString *)interfaceName {
    return nil;
}

- (NSArray<CWInterface *> *)interfaces {
    return @[];
}

/* Accepted: no interface exists to report an event. */
- (BOOL)startMonitoringEventWithType:(CWEventType)type error:(NSError **)error {
    return YES;
}

- (BOOL)stopMonitoringEventWithType:(CWEventType)type error:(NSError **)error {
    return YES;
}

- (BOOL)stopMonitoringAllEventsAndReturnError:(NSError **)error {
    return YES;
}

@end
