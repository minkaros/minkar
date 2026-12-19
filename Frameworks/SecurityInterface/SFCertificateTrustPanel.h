/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <SecurityInterface/SFCertificatePanel.h>

NS_ASSUME_NONNULL_BEGIN

/* Shows a trust's certificates and the result of evaluating it, with a
   message, and asks whether to go on. */
@interface SFCertificateTrustPanel : SFCertificatePanel
+ (SFCertificateTrustPanel *)sharedCertificateTrustPanel;
- (NSInteger)runModalForTrust:(SecTrustRef)trust message:(nullable NSString *)message;
- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(nullable id)delegate
             didEndSelector:(nullable SEL)didEndSelector contextInfo:(nullable void *)contextInfo
                      trust:(SecTrustRef)trust message:(nullable NSString *)message;
- (void)setInformativeText:(nullable NSString *)informativeText;
- (nullable NSString *)informativeText;
@end

NS_ASSUME_NONNULL_END
