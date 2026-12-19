/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ASWebAuthenticationSession (VSCodium imports it, 19 Dec 2026). See the
 * header: no session can start yet.
 */

#import <AuthenticationServices/ASWebAuthenticationSession.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED: the strings of the two operations; no
   allowed input gives them, so each is its own name. */
ASAuthorizationOpenIDOperation const ASAuthorizationOperationLogin = @"ASAuthorizationOperationLogin";
ASAuthorizationOpenIDOperation const ASAuthorizationOperationRefresh = @"ASAuthorizationOperationRefresh";

@implementation ASWebAuthenticationSession {
    NSURL *_URL;
    NSString *_callbackURLScheme;
    ASWebAuthenticationSessionCompletionHandler _completionHandler;
}

- (instancetype)initWithURL:(NSURL *)URL
          callbackURLScheme:(NSString *)callbackURLScheme
          completionHandler:(ASWebAuthenticationSessionCompletionHandler)completionHandler {
    if ((self = [super init]) != nil) {
        _URL = [URL copy];
        _callbackURLScheme = [callbackURLScheme copy];
        _completionHandler = [completionHandler copy];
    }
    return self;
}

- (BOOL)canStart {
    return NO;
}

- (BOOL)start {
    NSUnimplementedMethod();
    return NO;
}

/* A session that did not start has nothing to cancel. */
- (void)cancel {
}

@end
