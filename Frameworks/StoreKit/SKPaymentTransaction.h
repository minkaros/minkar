/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class SKPayment;

typedef NS_ENUM(NSInteger, SKPaymentTransactionState) {
    SKPaymentTransactionStatePurchasing = 0,
    SKPaymentTransactionStatePurchased,
    SKPaymentTransactionStateFailed,
    SKPaymentTransactionStateRestored,
    SKPaymentTransactionStateDeferred,
};

@interface SKPaymentTransaction : NSObject
@property (nonatomic, readonly) SKPayment *payment;
@property (nonatomic, readonly) SKPaymentTransactionState transactionState;
@property (nonatomic, readonly, nullable) NSString *transactionIdentifier;
@property (nonatomic, readonly, nullable) NSDate *transactionDate;
@property (nonatomic, readonly, nullable) NSError *error;
@property (nonatomic, readonly, nullable) SKPaymentTransaction *originalTransaction;
@end

NS_ASSUME_NONNULL_END
