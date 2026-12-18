/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What a text field or view holds (API 20), a hint for automatic filling.
 * Minkar fills nothing in automatically: the type is kept and reported.
 */

#import <Foundation/Foundation.h>
#import <AppKit/AppKitExport.h>

typedef NSString *NSTextContentType NS_TYPED_ENUM;

APPKIT_EXPORT NSTextContentType const NSTextContentTypeUsername NS_SWIFT_NAME(username);
APPKIT_EXPORT NSTextContentType const NSTextContentTypePassword NS_SWIFT_NAME(password);
APPKIT_EXPORT NSTextContentType const NSTextContentTypeOneTimeCode NS_SWIFT_NAME(oneTimeCode);
APPKIT_EXPORT NSTextContentType const NSTextContentTypeName NS_SWIFT_NAME(name);
APPKIT_EXPORT NSTextContentType const NSTextContentTypeTelephoneNumber NS_SWIFT_NAME(telephoneNumber);
APPKIT_EXPORT NSTextContentType const NSTextContentTypeEmailAddress NS_SWIFT_NAME(emailAddress);
APPKIT_EXPORT NSTextContentType const NSTextContentTypeURL NS_SWIFT_NAME(URL);

@protocol NSTextContent
@property (copy) NSTextContentType contentType;
@end
