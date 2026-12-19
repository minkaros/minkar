/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <AppKit/AppKit.h>
#import <Security/Security.h>

NS_ASSUME_NONNULL_BEGIN

/* Asks the user to choose one of a list of identities. */
@interface SFChooseIdentityPanel : NSPanel
+ (SFChooseIdentityPanel *)sharedChooseIdentityPanel;
- (NSInteger)runModalForIdentities:(NSArray *)identities message:(nullable NSString *)message;
- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(nullable id)delegate
             didEndSelector:(nullable SEL)didEndSelector contextInfo:(nullable void *)contextInfo
                 identities:(NSArray *)identities message:(nullable NSString *)message;
- (SecIdentityRef)identity;
- (void)setPolicies:(nullable id)policies;
- (NSArray *)policies;
- (void)setDefaultButtonTitle:(nullable NSString *)title;
- (void)setAlternateButtonTitle:(nullable NSString *)title;
- (void)setShowsHelp:(BOOL)showsHelp;
- (BOOL)showsHelp;
- (void)setHelpAnchor:(nullable NSString *)anchor;
- (nullable NSString *)helpAnchor;
- (void)setInformativeText:(nullable NSString *)informativeText;
- (nullable NSString *)informativeText;
- (void)setDomain:(nullable NSString *)domainString;
- (nullable NSString *)domain;
@end

NS_ASSUME_NONNULL_END
