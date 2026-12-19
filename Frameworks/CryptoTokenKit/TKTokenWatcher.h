/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Watches the tokens that are present. Minkar has no token drivers: no
 * token is ever present.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class TKTokenWatcherTokenInfo;

@interface TKTokenWatcher : NSObject
@property (readonly) NSArray<NSString *> *tokenIDs;
- (instancetype)init;
- (instancetype)initWithInsertionHandler:(void (^)(NSString *tokenID))insertionHandler;
- (void)setInsertionHandler:(void (^)(NSString *tokenID))insertionHandler;
- (void)addRemovalHandler:(void (^)(NSString *tokenID))removalHandler forTokenID:(NSString *)tokenID;
- (nullable TKTokenWatcherTokenInfo *)tokenInfoForTokenID:(NSString *)tokenID;
@end

NS_ASSUME_NONNULL_END
