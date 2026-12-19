/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A product from the store. Minkar has no store, so it never gives one.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SKProduct : NSObject
@property (nonatomic, readonly) NSString *productIdentifier;
@property (nonatomic, readonly) NSString *localizedTitle;
@property (nonatomic, readonly) NSString *localizedDescription;
@property (nonatomic, readonly) NSDecimalNumber *price;
@property (nonatomic, readonly) NSLocale *priceLocale;
@property (nonatomic, readonly) BOOL isFamilyShareable;
@property (nonatomic, readonly) BOOL isDownloadable;
@property (nonatomic, readonly, nullable) NSString *subscriptionGroupIdentifier;
@end

NS_ASSUME_NONNULL_END
