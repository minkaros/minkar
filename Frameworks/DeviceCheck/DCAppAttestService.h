/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * App Attest: not supported (supported is NO), so every request fails
 * with DCErrorFeatureUnsupported, as the documentation says to expect
 * when the service is not supported.
 */

#import <Foundation/Foundation.h>
#import <DeviceCheck/DCError.h>

NS_ASSUME_NONNULL_BEGIN

@interface DCAppAttestService : NSObject
@property (class, readonly) DCAppAttestService *sharedService;
@property (getter=isSupported, readonly) BOOL supported;
- (void)generateKeyWithCompletionHandler:(void (^)(NSString * _Nullable keyId, NSError * _Nullable error))completionHandler;
- (void)attestKey:(NSString *)keyId clientDataHash:(NSData *)clientDataHash
    completionHandler:(void (^)(NSData * _Nullable attestationObject, NSError * _Nullable error))completionHandler;
- (void)generateAssertion:(NSString *)keyId clientDataHash:(NSData *)clientDataHash
    completionHandler:(void (^)(NSData * _Nullable assertionObject, NSError * _Nullable error))completionHandler;
@end

NS_ASSUME_NONNULL_END
