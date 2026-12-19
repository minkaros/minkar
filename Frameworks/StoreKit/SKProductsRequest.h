/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <StoreKit/SKRequest.h>

NS_ASSUME_NONNULL_BEGIN

@class SKProduct, SKProductsRequest, SKProductsResponse;

@protocol SKProductsRequestDelegate <SKRequestDelegate>
@required
- (void)productsRequest:(SKProductsRequest *)request didReceiveResponse:(SKProductsResponse *)response;
@end

@interface SKProductsRequest : SKRequest
@property (nonatomic, weak, nullable) id<SKProductsRequestDelegate> delegate;
- (instancetype)initWithProductIdentifiers:(NSSet<NSString *> *)productIdentifiers;
@end

@interface SKProductsResponse : NSObject
@property (nonatomic, readonly) NSArray<SKProduct *> *products;
@property (nonatomic, readonly) NSArray<NSString *> *invalidProductIdentifiers;
@end

NS_ASSUME_NONNULL_END
