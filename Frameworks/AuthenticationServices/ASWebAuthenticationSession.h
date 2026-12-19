/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <AuthenticationServices/ASAuthorization.h>

NS_ASSUME_NONNULL_BEGIN

/* What an OpenID request asks for (ASAuthorizationOpenIDRequest). */
typedef NSString *ASAuthorizationOpenIDOperation NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT ASAuthorizationOpenIDOperation const ASAuthorizationOperationLogin;
FOUNDATION_EXPORT ASAuthorizationOpenIDOperation const ASAuthorizationOperationRefresh;

@class ASWebAuthenticationSession;

@protocol ASWebAuthenticationPresentationContextProviding <NSObject>
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session;
@end

typedef void (^ASWebAuthenticationSessionCompletionHandler)(NSURL *_Nullable callbackURL, NSError *_Nullable error);

/*
 * Signing in through a web page in the user's browser, which hands the
 * session the callback URL. Minkar's browser has no such session server
 * yet: canStart is NO and start returns NO (a noisy stub), as the
 * documentation has a session that cannot start do.
 */
@interface ASWebAuthenticationSession : NSObject
- (instancetype)initWithURL:(NSURL *)URL
          callbackURLScheme:(nullable NSString *)callbackURLScheme
          completionHandler:(ASWebAuthenticationSessionCompletionHandler)completionHandler;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@property (nonatomic, weak) id<ASWebAuthenticationPresentationContextProviding> presentationContextProvider;
@property (nonatomic) BOOL prefersEphemeralWebBrowserSession;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *additionalHeaderFields;
@property (nonatomic, readonly) BOOL canStart;
- (BOOL)start;
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
