/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * -[NSURL initWithString:encodingInvalidCharacters:] and
 * +[NSURL URLWithString:encodingInvalidCharacters:] (API 23).
 *
 * Written from the session's knowledge of the public documentation pages
 * of those two methods (Foundation, NSURL), without network access to
 * fetch them; to be checked by the audit. What the pages say: with YES,
 * when the string is not a valid URL, NSURL tries to encode it to make one
 * (characters that are not valid are percent-encoded, and a host that can
 * be IDNA-encoded is); with NO, nothing is encoded, and a string that is
 * not a valid URL gives nil, as -initWithString: does.
 *
 * The string is taken apart as RFC 3986 (appendix B) does: scheme,
 * authority (user information, host, port), path, query and fragment.
 * Each part keeps the characters its grammar allows (RFC 3986, sections
 * 3.1 to 3.5) and the percent escapes already in it; any other byte of
 * its UTF-8 form becomes "%XX". A host that is not ASCII is converted
 * with IDNA (UTS #46, ICU's uidna_nameToASCII, in libicucore), and
 * percent-encoded when that fails. The result is parsed by
 * -initWithString:, so a string that still is not a URL gives nil.
 *
 * Not done: a host in brackets (an IP literal) is kept as written, and
 * -initWithString: does not take brackets, so such a URL gives nil; a
 * port that is not made of digits cannot be encoded, and gives nil.
 */

#import <Foundation/NSURL.h>
#import <Foundation/NSString.h>
#import <Foundation/NSData.h>
#import <Foundation/NSCharacterSet.h>
#include <dispatch/dispatch.h>
#include <stdlib.h>
#include <string.h>
#include <unicode/uidna.h>

/* What each part of a URL may hold besides percent escapes (RFC 3986). */
enum {
    NSURLAllowUnreserved = 1 << 0,   /* ALPHA DIGIT - . _ ~ */
    NSURLAllowSubDelims  = 1 << 1,   /* ! $ & ' ( ) * + , ; = */
    NSURLAllowColon      = 1 << 2,
    NSURLAllowAt         = 1 << 3,
    NSURLAllowSlash      = 1 << 4,
    NSURLAllowQuestion   = 1 << 5,
};

#define NSURLUserInfoChars (NSURLAllowUnreserved | NSURLAllowSubDelims | NSURLAllowColon)
#define NSURLHostChars     (NSURLAllowUnreserved | NSURLAllowSubDelims)
#define NSURLPathChars     (NSURLAllowUnreserved | NSURLAllowSubDelims | NSURLAllowColon | NSURLAllowAt | NSURLAllowSlash)
#define NSURLQueryChars    (NSURLPathChars | NSURLAllowQuestion)

static BOOL NSURLIsAlpha(unsigned c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}

static BOOL NSURLIsDigit(unsigned c) {
    return c >= '0' && c <= '9';
}

static BOOL NSURLIsHex(unsigned c) {
    return NSURLIsDigit(c) || (c >= 'A' && c <= 'F') || (c >= 'a' && c <= 'f');
}

static BOOL NSURLAllowed(unsigned c, unsigned allowed) {
    if ((allowed & NSURLAllowUnreserved) &&
        (NSURLIsAlpha(c) || NSURLIsDigit(c) || c == '-' || c == '.' || c == '_' || c == '~'))
        return YES;
    if ((allowed & NSURLAllowSubDelims) && c != 0 && strchr("!$&'()*+,;=", (int)c) != NULL)
        return YES;
    if ((allowed & NSURLAllowColon) && c == ':')
        return YES;
    if ((allowed & NSURLAllowAt) && c == '@')
        return YES;
    if ((allowed & NSURLAllowSlash) && c == '/')
        return YES;
    if ((allowed & NSURLAllowQuestion) && c == '?')
        return YES;
    return NO;
}

/* part with every byte its grammar does not allow percent-encoded; a '%'
 * that starts an escape ("%" and two hex digits) is kept. nil when part is
 * not valid Unicode (an unpaired surrogate has no UTF-8 form). */
static NSString *NSURLPercentEncode(NSString *part, unsigned allowed) {
    static const char hex[] = "0123456789ABCDEF";
    NSData *utf8 = [part dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    const unsigned char *bytes;
    NSUInteger length, i, o = 0;
    char *out;
    NSString *result;

    if (utf8 == nil)
        return ([part length] == 0) ? @"" : nil;
    bytes = [utf8 bytes];
    length = [utf8 length];
    out = malloc(length * 3 + 1);
    if (out == NULL)
        return nil;
    for (i = 0; i < length; i++) {
        unsigned c = bytes[i];

        if (c < 0x80 && NSURLAllowed(c, allowed))
            out[o++] = (char)c;
        else if (c == '%' && i + 2 < length && NSURLIsHex(bytes[i + 1]) && NSURLIsHex(bytes[i + 2]))
            out[o++] = '%';
        else {
            out[o++] = '%';
            out[o++] = hex[c >> 4];
            out[o++] = hex[c & 0xF];
        }
    }
    out[o] = '\0';
    result = [[[NSString alloc] initWithBytes:out length:o encoding:NSASCIIStringEncoding] autorelease];
    free(out);
    return result;
}

static BOOL NSURLIsASCII(NSString *string) {
    NSUInteger i, length = [string length];

    for (i = 0; i < length; i++)
        if ([string characterAtIndex:i] >= 0x80)
            return NO;
    return YES;
}

/* The host converted with IDNA (UTS #46, nontransitional, as URLs use
 * it), or nil when ICU finds an error in it. */
static NSString *NSURLIDNAEncodeHost(NSString *host) {
    static UIDNA *idna;
    static dispatch_once_t once;
    UIDNAInfo info = UIDNA_INFO_INITIALIZER;
    UErrorCode error = U_ZERO_ERROR;
    NSUInteger length = [host length];
    unichar *source, *dest;
    int32_t capacity, written;
    NSString *result = nil;

    dispatch_once(&once, ^{
        UErrorCode openError = U_ZERO_ERROR;

        idna = uidna_openUTS46(UIDNA_CHECK_BIDI | UIDNA_CHECK_CONTEXTJ | UIDNA_NONTRANSITIONAL_TO_ASCII, &openError);
        if (U_FAILURE(openError))
            idna = NULL;
    });
    if (idna == NULL || length == 0 || length > (INT32_MAX - 16) / 4)
        return nil;

    source = malloc(length * sizeof(unichar));
    if (source == NULL)
        return nil;
    [host getCharacters:source];
    capacity = (int32_t)length * 4 + 16;
    dest = malloc((size_t)capacity * sizeof(unichar));
    if (dest == NULL) {
        free(source);
        return nil;
    }
    written = uidna_nameToASCII(idna, (const UChar *)source, (int32_t)length,
                                (UChar *)dest, capacity, &info, &error);
    if (error == U_BUFFER_OVERFLOW_ERROR && written > capacity) {
        unichar *bigger = realloc(dest, (size_t)written * sizeof(unichar));

        if (bigger != NULL) {
            dest = bigger;
            capacity = written;
            error = U_ZERO_ERROR;
            info = (UIDNAInfo)UIDNA_INFO_INITIALIZER;
            written = uidna_nameToASCII(idna, (const UChar *)source, (int32_t)length,
                                        (UChar *)dest, capacity, &info, &error);
        }
    }
    if (U_SUCCESS(error) && info.errors == 0 && written > 0 && written <= capacity)
        result = [NSString stringWithCharacters:dest length:(NSUInteger)written];
    free(dest);
    free(source);
    return result;
}

static BOOL NSURLAllDigits(NSString *string) {
    NSUInteger i, length = [string length];

    for (i = 0; i < length; i++)
        if (!NSURLIsDigit([string characterAtIndex:i]))
            return NO;
    return YES;
}

/* The authority (what follows "//" up to the path): user information,
 * host and port, each encoded; nil when it cannot be made valid. */
static NSString *NSURLEncodeAuthority(NSString *authority) {
    NSMutableString *result = [NSMutableString string];
    NSRange at = [authority rangeOfString:@"@" options:NSBackwardsSearch];
    NSString *hostPort = authority, *host, *port = nil, *encoded;

    if (at.location != NSNotFound) {
        // RFC 3986 has no '@' in the user information: the last one ends it.
        encoded = NSURLPercentEncode([authority substringToIndex:at.location], NSURLUserInfoChars);
        if (encoded == nil)
            return nil;
        [result appendString:encoded];
        [result appendString:@"@"];
        hostPort = [authority substringFromIndex:NSMaxRange(at)];
    }

    if ([hostPort hasPrefix:@"["]) {
        // An IP literal, kept as written.
        NSRange close = [hostPort rangeOfString:@"]"];

        if (close.location == NSNotFound)
            return nil;
        host = [hostPort substringToIndex:NSMaxRange(close)];
        if (NSMaxRange(close) < [hostPort length]) {
            if ([hostPort characterAtIndex:NSMaxRange(close)] != ':')
                return nil;
            port = [hostPort substringFromIndex:NSMaxRange(close) + 1];
        }
        [result appendString:host];
    } else {
        NSRange colon = [hostPort rangeOfString:@":" options:NSBackwardsSearch];

        host = hostPort;
        if (colon.location != NSNotFound) {
            host = [hostPort substringToIndex:colon.location];
            port = [hostPort substringFromIndex:NSMaxRange(colon)];
        }
        encoded = nil;
        if (!NSURLIsASCII(host))
            encoded = NSURLIDNAEncodeHost(host);
        if (encoded == nil)
            encoded = NSURLPercentEncode(host, NSURLHostChars);
        if (encoded == nil)
            return nil;
        [result appendString:encoded];
    }

    if (port != nil) {
        // A port is digits only (RFC 3986, 3.2.3): nothing to encode in it.
        if (!NSURLAllDigits(port))
            return nil;
        [result appendString:@":"];
        [result appendString:port];
    }
    return result;
}

/* The length of the scheme at the start of string (RFC 3986, 3.1), and 0
 * when it does not start with one followed by ':'. */
static NSUInteger NSURLSchemeLength(NSString *string) {
    NSUInteger i, length = [string length];

    if (length == 0 || !NSURLIsAlpha([string characterAtIndex:0]))
        return 0;
    for (i = 1; i < length; i++) {
        unichar c = [string characterAtIndex:i];

        if (c == ':')
            return i;
        if (!(NSURLIsAlpha(c) || NSURLIsDigit(c) || c == '+' || c == '-' || c == '.'))
            return 0;
    }
    return 0;
}

/* string with the characters that are not valid in its parts encoded, or
 * nil when that cannot make it a URL. */
static NSString *NSURLEncodeInvalidCharacters(NSString *string) {
    NSMutableString *result = [NSMutableString string];
    NSUInteger schemeLength = NSURLSchemeLength(string);
    NSString *rest = string, *encoded;
    NSRange end;

    if (schemeLength > 0) {
        [result appendString:[string substringToIndex:schemeLength + 1]];
        rest = [string substringFromIndex:schemeLength + 1];
    }

    if ([rest hasPrefix:@"//"]) {
        NSString *authority;

        rest = [rest substringFromIndex:2];
        end = [rest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
        authority = (end.location == NSNotFound) ? rest : [rest substringToIndex:end.location];
        rest = (end.location == NSNotFound) ? @"" : [rest substringFromIndex:end.location];
        if ((encoded = NSURLEncodeAuthority(authority)) == nil)
            return nil;
        [result appendString:@"//"];
        [result appendString:encoded];
    }

    end = [rest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]];
    encoded = NSURLPercentEncode((end.location == NSNotFound) ? rest : [rest substringToIndex:end.location],
                                 NSURLPathChars);
    if (encoded == nil)
        return nil;
    [result appendString:encoded];
    rest = (end.location == NSNotFound) ? @"" : [rest substringFromIndex:end.location];

    if ([rest hasPrefix:@"?"]) {
        rest = [rest substringFromIndex:1];
        end = [rest rangeOfString:@"#"];
        encoded = NSURLPercentEncode((end.location == NSNotFound) ? rest : [rest substringToIndex:end.location],
                                     NSURLQueryChars);
        if (encoded == nil)
            return nil;
        [result appendString:@"?"];
        [result appendString:encoded];
        rest = (end.location == NSNotFound) ? @"" : [rest substringFromIndex:end.location];
    }

    if ([rest hasPrefix:@"#"]) {
        // A fragment runs to the end; a later '#' is not valid in it.
        encoded = NSURLPercentEncode([rest substringFromIndex:1], NSURLQueryChars);
        if (encoded == nil)
            return nil;
        [result appendString:@"#"];
        [result appendString:encoded];
    }
    return result;
}

@implementation NSURL (NSURLEncodingInvalidCharacters)

- (instancetype)initWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters {
    NSString *string = URLString;

    if (encodingInvalidCharacters && URLString != nil) {
        // Encoded only when the string is not a valid URL as it is.
        NSURL *probe = [[NSURL alloc] initWithString:URLString];

        if (probe != nil)
            [probe release];
        else if ((string = NSURLEncodeInvalidCharacters(URLString)) == nil) {
            [self release];
            return nil;
        }
    }
    // nil raises here, as for -initWithString:.
    return [self initWithString:string];
}

+ (instancetype)URLWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters {
    return [[[self alloc] initWithString:URLString encodingInvalidCharacters:encodingInvalidCharacters] autorelease];
}

@end
