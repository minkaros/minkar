/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <AppKit/NSTextContent.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSTextView.h>
#import <objc/runtime.h>

/* MINKAR-INTERFACE-UNSOURCED: the strings; the documentation gives the
   names only. Each holds its own name (decided 16 Dec 2026); see
   Docs/Licensing.md. */
NSTextContentType const NSTextContentTypeUsername=@"NSTextContentTypeUsername";
NSTextContentType const NSTextContentTypePassword=@"NSTextContentTypePassword";
NSTextContentType const NSTextContentTypeOneTimeCode=@"NSTextContentTypeOneTimeCode";
NSTextContentType const NSTextContentTypeName=@"NSTextContentTypeName";
NSTextContentType const NSTextContentTypeTelephoneNumber=@"NSTextContentTypeTelephoneNumber";
NSTextContentType const NSTextContentTypeEmailAddress=@"NSTextContentTypeEmailAddress";
NSTextContentType const NSTextContentTypeURL=@"NSTextContentTypeURL";

static char contentTypeKey;

#define TEXT_CONTENT(cls) \
@implementation cls (NSTextContent) \
-(NSTextContentType)contentType { \
   return objc_getAssociatedObject(self,&contentTypeKey); \
} \
-(void)setContentType:(NSTextContentType)type { \
   objc_setAssociatedObject(self,&contentTypeKey,type,OBJC_ASSOCIATION_COPY); \
} \
@end

TEXT_CONTENT(NSTextField)
TEXT_CONTENT(NSTextView)
