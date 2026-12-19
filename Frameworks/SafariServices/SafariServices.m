/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See SafariServices.h.
 */

#import <SafariServices/SafariServices.h>
#import <Foundation/NSRaise.h>

static NSError *unsupported(void) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
}

@implementation SFSafariApplication

+ (void)getActiveWindowWithCompletionHandler:(void (^)(id))completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        completionHandler(nil);
}

+ (void)getAllWindowsWithCompletionHandler:(void (^)(NSArray *))completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        completionHandler(@[]);
}

+ (void)openWindowWithURL:(NSURL *)url completionHandler:(void (^)(id))completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        completionHandler(nil);
}

+ (void)getHostApplicationWithCompletionHandler:(void (^)(NSRunningApplication *))completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        completionHandler(nil);
}

+ (void)showPreferencesForExtensionWithIdentifier:(NSString *)identifier
                                completionHandler:(void (^)(NSError *))completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        completionHandler(unsupported());
}

+ (void)dispatchMessageWithName:(NSString *)messageName
      toExtensionWithIdentifier:(NSString *)identifier
                       userInfo:(NSDictionary<NSString *, id> *)userInfo
              completionHandler:(void (^)(NSError *))completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        completionHandler(unsupported());
}

+ (void)setToolbarItemsNeedUpdate {
    NSUnimplementedMethod();
}

@end

@implementation SFSafariExtensionHandler
@end
