/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * StoreKit without a store. What needs the store is a noisy stub
 * (NSUnimplementedMethod) that fails the way the documentation describes
 * a failure, on the main queue: nothing is ever bought or restored.
 */

#import <StoreKit/StoreKit.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
NSErrorDomain const SKErrorDomain = @"SKErrorDomain";

static NSError *storeError(SKErrorCode code, NSString *description) {
    return [NSError errorWithDomain:SKErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : description}];
}

@implementation SKRequest {
    BOOL _cancelled;
}

- (void)start {
    NSUnimplementedMethod();
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_cancelled)
            return;
        id<SKRequestDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(request:didFailWithError:)])
            [delegate request:self didFailWithError:storeError(SKErrorUnknown, @"There is no app store")];
    });
}

- (void)cancel {
    _cancelled = YES;
}

@end

@implementation SKProductsRequest {
    NSSet<NSString *> *_productIdentifiers;
}

@dynamic delegate;

- (instancetype)initWithProductIdentifiers:(NSSet<NSString *> *)productIdentifiers {
    if ((self = [super init]) != nil)
        _productIdentifiers = [productIdentifiers copy];
    return self;
}

@end

@implementation SKProductsResponse

- (NSArray<SKProduct *> *)products {
    return @[];
}

- (NSArray<NSString *> *)invalidProductIdentifiers {
    return @[];
}

@end

@implementation SKProduct
@end

/* The properties are read-only in SKPayment's interface; their setters
   are here, and SKMutablePayment makes them public. */
@interface SKPayment ()
@property (nonatomic, copy, readwrite) NSString *productIdentifier;
@property (nonatomic, copy, readwrite) NSData *requestData;
@property (nonatomic, readwrite) NSInteger quantity;
@property (nonatomic, copy, readwrite) NSString *applicationUsername;
@property (nonatomic, readwrite) BOOL simulatesAskToBuyInSandbox;
@end

@implementation SKPayment

- (instancetype)init {
    if ((self = [super init]) != nil)
        _quantity = 1;
    return self;
}

+ (instancetype)paymentWithProduct:(SKProduct *)product {
    SKPayment *payment = [[self alloc] init];
    payment.productIdentifier = product.productIdentifier;
    return payment;
}

- (id)copyInto:(SKPayment *)copy {
    copy.productIdentifier = self.productIdentifier;
    copy.requestData = self.requestData;
    copy.quantity = self.quantity;
    copy.applicationUsername = self.applicationUsername;
    copy.simulatesAskToBuyInSandbox = self.simulatesAskToBuyInSandbox;
    return copy;
}

- (id)copyWithZone:(NSZone *)zone {
    return [self copyInto:[[SKPayment alloc] init]];
}

- (id)mutableCopyWithZone:(NSZone *)zone {
    return [self copyInto:[[SKMutablePayment alloc] init]];
}

@end

@implementation SKMutablePayment
@dynamic productIdentifier, requestData, quantity, applicationUsername, simulatesAskToBuyInSandbox;
@end

@implementation SKPaymentTransaction

- (instancetype)initFailedWithPayment:(SKPayment *)payment error:(NSError *)error {
    if ((self = [super init]) != nil) {
        _payment = [payment copy];
        _transactionState = SKPaymentTransactionStateFailed;
        _error = error;
    }
    return self;
}

@end

@implementation SKPaymentQueue {
    NSMutableArray<SKPaymentTransaction *> *_transactions;
    NSHashTable<id<SKPaymentTransactionObserver>> *_observers;
}

+ (instancetype)defaultQueue {
    static SKPaymentQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = [[SKPaymentQueue alloc] init]; });
    return queue;
}

/* There is no store to pay. */
+ (BOOL)canMakePayments {
    return NO;
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _transactions = [NSMutableArray array];
        _observers = [NSHashTable weakObjectsHashTable];
    }
    return self;
}

- (NSArray<SKPaymentTransaction *> *)transactions {
    @synchronized(self) {
        return [_transactions copy];
    }
}

- (NSArray<id<SKPaymentTransactionObserver>> *)transactionObservers {
    @synchronized(self) {
        return [_observers allObjects];
    }
}

- (void)addTransactionObserver:(id<SKPaymentTransactionObserver>)observer {
    @synchronized(self) {
        [_observers addObject:observer];
    }
}

- (void)removeTransactionObserver:(id<SKPaymentTransactionObserver>)observer {
    @synchronized(self) {
        [_observers removeObject:observer];
    }
}

- (void)addPayment:(SKPayment *)payment {
    NSUnimplementedMethod();
    SKPaymentTransaction *transaction =
        [[SKPaymentTransaction alloc] initFailedWithPayment:payment
                                                      error:storeError(SKErrorPaymentNotAllowed, @"There is no app store")];
    @synchronized(self) {
        [_transactions addObject:transaction];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        for (id<SKPaymentTransactionObserver> observer in self.transactionObservers)
            [observer paymentQueue:self updatedTransactions:@[ transaction ]];
    });
}

- (void)finishTransaction:(SKPaymentTransaction *)transaction {
    BOOL removed;
    @synchronized(self) {
        removed = [_transactions containsObject:transaction];
        [_transactions removeObject:transaction];
    }
    if (!removed)
        return;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (id<SKPaymentTransactionObserver> observer in self.transactionObservers)
            if ([observer respondsToSelector:@selector(paymentQueue:removedTransactions:)])
                [observer paymentQueue:self removedTransactions:@[ transaction ]];
    });
}

- (void)restoreCompletedTransactions {
    [self restoreCompletedTransactionsWithApplicationUsername:nil];
}

- (void)restoreCompletedTransactionsWithApplicationUsername:(NSString *)username {
    NSUnimplementedMethod();
    NSError *error = storeError(SKErrorUnknown, @"There is no app store");
    dispatch_async(dispatch_get_main_queue(), ^{
        for (id<SKPaymentTransactionObserver> observer in self.transactionObservers)
            if ([observer respondsToSelector:@selector(paymentQueue:restoreCompletedTransactionsFailedWithError:)])
                [observer paymentQueue:self restoreCompletedTransactionsFailedWithError:error];
    });
}

@end
