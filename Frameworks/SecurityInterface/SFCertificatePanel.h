/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <AppKit/AppKit.h>
#import <Security/Security.h>

NS_ASSUME_NONNULL_BEGIN

/* Shows certificates, or a trust's certificates, and their names. */
@interface SFCertificatePanel : NSPanel
+ (SFCertificatePanel *)sharedCertificatePanel;
- (NSInteger)runModalForTrust:(SecTrustRef)trust showGroup:(BOOL)showGroup;
- (NSInteger)runModalForCertificates:(NSArray *)certificates showGroup:(BOOL)showGroup;
- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(nullable id)delegate
             didEndSelector:(nullable SEL)didEndSelector contextInfo:(nullable void *)contextInfo
                      trust:(SecTrustRef)trust showGroup:(BOOL)showGroup;
- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(nullable id)delegate
             didEndSelector:(nullable SEL)didEndSelector contextInfo:(nullable void *)contextInfo
               certificates:(NSArray *)certificates showGroup:(BOOL)showGroup;
- (void)setPolicies:(nullable id)policies;
- (NSArray *)policies;
- (void)setDefaultButtonTitle:(nullable NSString *)title;
- (void)setAlternateButtonTitle:(nullable NSString *)title;
- (void)setShowsHelp:(BOOL)showsHelp;
- (BOOL)showsHelp;
- (void)setHelpAnchor:(nullable NSString *)anchor;
- (nullable NSString *)helpAnchor;
@end

NS_ASSUME_NONNULL_END
