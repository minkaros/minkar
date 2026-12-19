/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * SFCertificatePanel, SFCertificateTrustPanel and SFChooseIdentityPanel
 * (VSCodium imports the three classes, 19 Dec 2026), from the public
 * documentation of each class (its methods and what they return: the
 * default button gives NSModalResponseOK, the alternate one
 * NSModalResponseCancel), written from the session's knowledge of those
 * pages without network access; the audit is to check each page.
 *
 * Each panel is an alert (NSAlert) made when it is run: the certificates
 * are listed by their subject summaries, the trust panel adds whether the
 * trust evaluates as trusted (and why not), and the identity panel offers
 * the identities in a pop-up button. Certificates cannot be inspected
 * field by field (there is no SFCertificateView), and the trust panel does
 * not change trust settings, which the tree's Security does not keep.
 */

#import <SecurityInterface/SFCertificatePanel.h>
#import <SecurityInterface/SFCertificateTrustPanel.h>
#import <SecurityInterface/SFChooseIdentityPanel.h>
#import <objc/message.h>

static NSString *L(NSString *english)
{
    return [[NSBundle bundleForClass:[SFCertificatePanel class]] localizedStringForKey:english value:english table:nil];
}

static NSString *summary(id certificate)
{
    NSString *s = CFBridgingRelease(SecCertificateCopySubjectSummary((__bridge SecCertificateRef)certificate));
    return s.length ? s : L(@"Unnamed certificate");
}

static NSArray *trustCertificates(SecTrustRef trust)
{
    NSMutableArray *list = [NSMutableArray array];
    CFIndex n = trust ? SecTrustGetCertificateCount(trust) : 0;
    for (CFIndex i = 0; i < n; i++) {
        SecCertificateRef c = SecTrustGetCertificateAtIndex(trust, i);
        if (c)
            [list addObject:(__bridge id)c];
    }
    return list;
}

static NSArray *asArray(id policies)
{
    if (policies == nil)
        return @[];
    if ([policies isKindOfClass:[NSArray class]])
        return [policies copy];
    return @[ policies ];
}

/* The alert's first button is the default (OK), its second the alternate
   (Cancel). */
static NSInteger response(NSModalResponse r)
{
    return r == NSAlertFirstButtonReturn ? NSModalResponseOK : NSModalResponseCancel;
}

static void didEnd(id delegate, SEL selector, id panel, NSInteger code, void *contextInfo)
{
    if (delegate != nil && selector != NULL)
        ((void (*)(id, SEL, id, NSInteger, void *))objc_msgSend)(delegate, selector, panel, code, contextInfo);
}

@implementation SFCertificatePanel {
@protected
    NSArray *_policies;
    NSString *_defaultTitle, *_alternateTitle, *_helpAnchor;
    BOOL _showsHelp;
}

+ (SFCertificatePanel *)sharedCertificatePanel
{
    static SFCertificatePanel *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init
{
    return [self initWithContentRect:NSMakeRect(0, 0, 400, 200) styleMask:NSTitledWindowMask
                              backing:NSBackingStoreBuffered defer:YES];
}

/* The first certificate's name is the message; the rest of the group, if
   shown, the informative text. */
- (NSAlert *)_alertForCertificates:(NSArray *)certificates showGroup:(BOOL)showGroup
{
    NSAlert *alert = [NSAlert new];
    NSMutableArray *names = [NSMutableArray array];
    for (id c in certificates) {
        [names addObject:summary(c)];
        if (!showGroup)
            break;
    }
    alert.messageText = names.count ? names[0] : L(@"No certificates.");
    if (names.count > 1)
        alert.informativeText = [[names subarrayWithRange:NSMakeRange(1, names.count - 1)] componentsJoinedByString:@"\n"];
    [alert addButtonWithTitle:_defaultTitle ?: L(@"OK")];
    if (_alternateTitle)
        [alert addButtonWithTitle:_alternateTitle];
    alert.showsHelp = _showsHelp;
    alert.helpAnchor = _helpAnchor;
    return alert;
}

- (NSInteger)runModalForTrust:(SecTrustRef)trust showGroup:(BOOL)showGroup
{
    return [self runModalForCertificates:trustCertificates(trust) showGroup:showGroup];
}

- (NSInteger)runModalForCertificates:(NSArray *)certificates showGroup:(BOOL)showGroup
{
    return response([[self _alertForCertificates:certificates showGroup:showGroup] runModal]);
}

- (void)_beginSheet:(NSAlert *)alert window:(NSWindow *)window delegate:(id)delegate
           selector:(SEL)selector contextInfo:(void *)contextInfo
{
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse r) {
        didEnd(delegate, selector, self, response(r), contextInfo);
    }];
}

- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(id)delegate didEndSelector:(SEL)didEndSelector
                contextInfo:(void *)contextInfo trust:(SecTrustRef)trust showGroup:(BOOL)showGroup
{
    [self beginSheetForWindow:docWindow modalDelegate:delegate didEndSelector:didEndSelector contextInfo:contextInfo
                 certificates:trustCertificates(trust) showGroup:showGroup];
}

- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(id)delegate didEndSelector:(SEL)didEndSelector
                contextInfo:(void *)contextInfo certificates:(NSArray *)certificates showGroup:(BOOL)showGroup
{
    [self _beginSheet:[self _alertForCertificates:certificates showGroup:showGroup]
               window:docWindow delegate:delegate selector:didEndSelector contextInfo:contextInfo];
}

- (void)setPolicies:(id)policies { _policies = asArray(policies); }
- (NSArray *)policies { return _policies ?: @[]; }
- (void)setDefaultButtonTitle:(NSString *)title { _defaultTitle = [title copy]; }
- (void)setAlternateButtonTitle:(NSString *)title { _alternateTitle = [title copy]; }
- (void)setShowsHelp:(BOOL)showsHelp { _showsHelp = showsHelp; }
- (BOOL)showsHelp { return _showsHelp; }
- (void)setHelpAnchor:(NSString *)anchor { _helpAnchor = [anchor copy]; }
- (NSString *)helpAnchor { return _helpAnchor; }

@end

@implementation SFCertificateTrustPanel {
    NSString *_informativeText;
}

+ (SFCertificateTrustPanel *)sharedCertificateTrustPanel
{
    static SFCertificateTrustPanel *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

/* The trust's certificates, its evaluation and the informative text. */
- (NSAlert *)_alertForTrust:(SecTrustRef)trust message:(NSString *)message
{
    if (_policies.count && trust)
        SecTrustSetPolicies(trust, (__bridge CFArrayRef)_policies);
    CFErrorRef error = NULL;
    BOOL trusted = trust && SecTrustEvaluateWithError(trust, &error);
    NSString *why = error ? [(__bridge NSError *)error localizedDescription] : nil;
    if (error)
        CFRelease(error);
    NSAlert *alert = [NSAlert new];
    alert.messageText = message ?: L(@"Do you want to continue?");
    NSMutableArray *lines = [NSMutableArray array];
    if (_informativeText.length)
        [lines addObject:_informativeText];
    for (id c in trustCertificates(trust))
        [lines addObject:summary(c)];
    [lines addObject:trusted ? L(@"This certificate is trusted.")
                             : [NSString stringWithFormat:L(@"This certificate is not trusted: %@"),
                                                          why ?: L(@"it could not be evaluated.")]];
    alert.informativeText = [lines componentsJoinedByString:@"\n"];
    alert.alertStyle = trusted ? NSInformationalAlertStyle : NSWarningAlertStyle;
    [alert addButtonWithTitle:_defaultTitle ?: L(@"Continue")];
    [alert addButtonWithTitle:_alternateTitle ?: L(@"Cancel")];
    alert.showsHelp = _showsHelp;
    alert.helpAnchor = _helpAnchor;
    return alert;
}

- (NSInteger)runModalForTrust:(SecTrustRef)trust message:(NSString *)message
{
    return response([[self _alertForTrust:trust message:message] runModal]);
}

- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(id)delegate didEndSelector:(SEL)didEndSelector
                contextInfo:(void *)contextInfo trust:(SecTrustRef)trust message:(NSString *)message
{
    [self _beginSheet:[self _alertForTrust:trust message:message]
               window:docWindow delegate:delegate selector:didEndSelector contextInfo:contextInfo];
}

- (void)setInformativeText:(NSString *)informativeText { _informativeText = [informativeText copy]; }
- (NSString *)informativeText { return _informativeText; }

@end

@implementation SFChooseIdentityPanel {
    NSArray *_policies;
    NSString *_defaultTitle, *_alternateTitle, *_helpAnchor, *_informativeText, *_domain;
    BOOL _showsHelp;
    id _identity;
    NSArray *_identities;
    NSPopUpButton *_popUp;
}

+ (SFChooseIdentityPanel *)sharedChooseIdentityPanel
{
    static SFChooseIdentityPanel *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init
{
    return [self initWithContentRect:NSMakeRect(0, 0, 400, 200) styleMask:NSTitledWindowMask
                              backing:NSBackingStoreBuffered defer:YES];
}

- (NSAlert *)_alertForIdentities:(NSArray *)identities message:(NSString *)message
{
    _identities = [identities copy];
    _identity = nil;
    id preferred = nil;
    if (_domain.length)
        preferred = CFBridgingRelease(SecIdentityCopyPreferred((__bridge CFStringRef)_domain, NULL, NULL));
    _popUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 300, 26) pullsDown:NO];
    NSInteger selected = 0;
    for (NSUInteger i = 0; i < _identities.count; i++) {
        SecCertificateRef c = NULL;
        SecIdentityCopyCertificate((__bridge SecIdentityRef)_identities[i], &c);
        [_popUp addItemWithTitle:[NSString stringWithFormat:@"%lu. %@", (unsigned long)i + 1,
                                                                        c ? summary((__bridge id)c) : L(@"Unnamed certificate")]];
        if (preferred && CFEqual((__bridge CFTypeRef)preferred, (__bridge CFTypeRef)_identities[i]))
            selected = (NSInteger)i;
        if (c)
            CFRelease(c);
    }
    [_popUp selectItemAtIndex:selected];
    NSAlert *alert = [NSAlert new];
    alert.messageText = message ?: L(@"Choose an identity.");
    alert.informativeText = _identities.count ? (_informativeText ?: @"") : L(@"There are no identities to choose from.");
    if (_identities.count)
        alert.accessoryView = _popUp;
    [alert addButtonWithTitle:_defaultTitle ?: L(@"Continue")];
    [alert addButtonWithTitle:_alternateTitle ?: L(@"Cancel")];
    alert.showsHelp = _showsHelp;
    alert.helpAnchor = _helpAnchor;
    return alert;
}

/* With OK, the chosen identity; with a domain, it is kept as that
   domain's preferred identity. */
- (NSInteger)_finish:(NSModalResponse)r
{
    NSInteger code = response(r);
    if (code == NSModalResponseOK && _identities.count) {
        NSInteger i = _popUp.indexOfSelectedItem;
        _identity = _identities[(i >= 0 && (NSUInteger)i < _identities.count) ? (NSUInteger)i : 0];
        if (_domain.length)
            SecIdentitySetPreferred((__bridge SecIdentityRef)_identity, (__bridge CFStringRef)_domain, NULL);
    } else if (code == NSModalResponseOK) {
        code = NSModalResponseCancel;
    }
    return code;
}

- (NSInteger)runModalForIdentities:(NSArray *)identities message:(NSString *)message
{
    return [self _finish:[[self _alertForIdentities:identities message:message] runModal]];
}

- (void)beginSheetForWindow:(NSWindow *)docWindow modalDelegate:(id)delegate didEndSelector:(SEL)didEndSelector
                contextInfo:(void *)contextInfo identities:(NSArray *)identities message:(NSString *)message
{
    [[self _alertForIdentities:identities message:message] beginSheetModalForWindow:docWindow
                                                                   completionHandler:^(NSModalResponse r) {
        didEnd(delegate, didEndSelector, self, [self _finish:r], contextInfo);
    }];
}

- (SecIdentityRef)identity { return (__bridge SecIdentityRef)_identity; }
- (void)setPolicies:(id)policies { _policies = asArray(policies); }
- (NSArray *)policies { return _policies ?: @[]; }
- (void)setDefaultButtonTitle:(NSString *)title { _defaultTitle = [title copy]; }
- (void)setAlternateButtonTitle:(NSString *)title { _alternateTitle = [title copy]; }
- (void)setShowsHelp:(BOOL)showsHelp { _showsHelp = showsHelp; }
- (BOOL)showsHelp { return _showsHelp; }
- (void)setHelpAnchor:(NSString *)anchor { _helpAnchor = [anchor copy]; }
- (NSString *)helpAnchor { return _helpAnchor; }
- (void)setInformativeText:(NSString *)informativeText { _informativeText = [informativeText copy]; }
- (NSString *)informativeText { return _informativeText; }
- (void)setDomain:(NSString *)domainString { _domain = [domainString copy]; }
- (NSString *)domain { return _domain; }

@end
