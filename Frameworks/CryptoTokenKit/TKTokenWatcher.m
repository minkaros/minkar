/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See TKTokenWatcher.h.
 */

#import <CryptoTokenKit/TKTokenWatcher.h>

@implementation TKTokenWatcher

- (instancetype)init {
    return [super init];
}

- (instancetype)initWithInsertionHandler:(void (^)(NSString *))insertionHandler {
    return [self init];
}

- (NSArray<NSString *> *)tokenIDs {
    return @[];
}

/* No token is present or will be inserted. */
- (void)setInsertionHandler:(void (^)(NSString *))insertionHandler {
}

/* The token is not present: it is already removed. */
- (void)addRemovalHandler:(void (^)(NSString *))removalHandler forTokenID:(NSString *)tokenID {
    if (removalHandler == nil)
        return;
    NSString *token = [tokenID copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ removalHandler(token); });
}

- (TKTokenWatcherTokenInfo *)tokenInfoForTokenID:(NSString *)tokenID {
    return nil;
}

@end
