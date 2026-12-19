/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * SafariServices.framework: what IINA imports (group cr/iina-utm-libs,
 * 19 Dec 2026), from the public documentation of SFSafariApplication and
 * SFSafariExtensionHandler. Minkar has no Safari, so no extension is
 * installed in one: SFSafariApplication's class methods are noisy stubs
 * that call their completion handler with no window or application, or
 * with an error (NSCocoaErrorDomain, NSFeatureUnsupportedError).
 * SFSafariExtensionHandler is the base class an extension subclasses; on
 * Minkar it is never instantiated by a browser.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class NSRunningApplication;

@interface SFSafariApplication : NSObject
+ (void)getActiveWindowWithCompletionHandler:(void (^)(id _Nullable activeWindow))completionHandler;
+ (void)getAllWindowsWithCompletionHandler:(void (^)(NSArray *windows))completionHandler;
+ (void)openWindowWithURL:(NSURL *)url completionHandler:(nullable void (^)(id _Nullable window))completionHandler;
+ (void)getHostApplicationWithCompletionHandler:(void (^)(NSRunningApplication *_Nullable hostApplication))completionHandler;
+ (void)showPreferencesForExtensionWithIdentifier:(NSString *)identifier
                                completionHandler:(nullable void (^)(NSError *_Nullable error))completionHandler;
+ (void)dispatchMessageWithName:(NSString *)messageName
      toExtensionWithIdentifier:(NSString *)identifier
                       userInfo:(nullable NSDictionary<NSString *, id> *)userInfo
              completionHandler:(nullable void (^)(NSError *_Nullable error))completionHandler;
+ (void)setToolbarItemsNeedUpdate;
@end

@interface SFSafariExtensionHandler : NSObject
@end

NS_ASSUME_NONNULL_END
