/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class SKProduct;

@interface SKPayment : NSObject <NSCopying, NSMutableCopying>
+ (instancetype)paymentWithProduct:(SKProduct *)product;
@property (nonatomic, copy, readonly) NSString *productIdentifier;
@property (nonatomic, copy, readonly, nullable) NSData *requestData;
@property (nonatomic, readonly) NSInteger quantity;
@property (nonatomic, copy, readonly, nullable) NSString *applicationUsername;
@property (nonatomic, readonly) BOOL simulatesAskToBuyInSandbox;
@end

@interface SKMutablePayment : SKPayment
@property (nonatomic, copy, readwrite) NSString *productIdentifier;
@property (nonatomic, copy, readwrite, nullable) NSData *requestData;
@property (nonatomic, readwrite) NSInteger quantity;
@property (nonatomic, copy, readwrite, nullable) NSString *applicationUsername;
@property (nonatomic, readwrite) BOOL simulatesAskToBuyInSandbox;
@end

NS_ASSUME_NONNULL_END
