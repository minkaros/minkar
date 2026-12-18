/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See TextEncodingConverter.h for the sources of the layout.
 * MINKAR-INTERFACE-UNSOURCED: the converter's own status codes (no
 * conversion path, malformed input, a full output); no source in the tree
 * gives them, so its failures are paramErr.
 */

#include "TextEncodingConverter.h"
#include "MacErrors.h"
#include <stdlib.h>

#define kBaseMask 0xFFFFu
#define kVariantShift 16
#define kVariantMask 0x3FFu
#define kFormatShift 26
#define kFormatMask 0x3Fu

struct OpaqueTECObjectRef {
    CFStringEncoding input;
    CFStringEncoding output;
};

TextEncoding CreateTextEncoding(TextEncodingBase encodingBase, TextEncodingVariant encodingVariant,
                                TextEncodingFormat encodingFormat) {
    return (encodingBase & kBaseMask) | ((encodingVariant & kVariantMask) << kVariantShift) |
           ((encodingFormat & kFormatMask) << kFormatShift);
}

/* The CFString encoding of a text encoding: its variant left out, and the
   host's byte order for Unicode's 16- and 32-bit formats. */
static CFStringEncoding cfEncodingOf(TextEncoding encoding) {
    TextEncodingBase base = encoding & kBaseMask;
    TextEncodingFormat format = (encoding >> kFormatShift) & kFormatMask;

    if (base == kTextEncodingUnicodeDefault) {
        switch (format) {
        case kUnicode16BitFormat:
            return CFByteOrderGetCurrent() == CFByteOrderLittleEndian ? kCFStringEncodingUTF16LE
                                                                      : kCFStringEncodingUTF16BE;
        case kUnicodeUTF32Format:
            return CFByteOrderGetCurrent() == CFByteOrderLittleEndian ? kCFStringEncodingUTF32LE
                                                                      : kCFStringEncodingUTF32BE;
        }
    }
    return base | (format << kFormatShift);
}

OSStatus TECCreateConverter(TECObjectRef *newEncodingConverter, TextEncoding inputEncoding,
                            TextEncoding outputEncoding) {
    struct OpaqueTECObjectRef *converter;

    if (newEncodingConverter == NULL)
        return paramErr;
    *newEncodingConverter = NULL;
    CFStringEncoding input = cfEncodingOf(inputEncoding), output = cfEncodingOf(outputEncoding);
    if (!CFStringIsEncodingAvailable(input) || !CFStringIsEncodingAvailable(output))
        return paramErr;
    if ((converter = malloc(sizeof(*converter))) == NULL)
        return memFullErr;
    converter->input = input;
    converter->output = output;
    *newEncodingConverter = converter;
    return noErr;
}

/* The input's longest start that reads as whole characters (at most three
   bytes short of all of it: a character's incomplete end). */
static CFStringRef copyReadable(CFStringEncoding encoding, ConstTextPtr bytes, ByteCount length, ByteCount *used) {
    for (ByteCount cut = 0; cut <= 3 && cut <= length; cut++) {
        CFStringRef string = CFStringCreateWithBytes(NULL, bytes, (CFIndex)(length - cut), encoding, false);
        if (string != NULL) {
            *used = length - cut;
            return string;
        }
    }
    return NULL;
}

OSStatus TECConvertText(TECObjectRef encodingConverter, ConstTextPtr inputBuffer, ByteCount inputBufferLength,
                        ByteCount *actualInputLength, TextPtr outputBuffer, ByteCount outputBufferLength,
                        ByteCount *actualOutputLength) {
    ByteCount used = 0;
    CFIndex written = 0;

    if (actualInputLength != NULL)
        *actualInputLength = 0;
    if (actualOutputLength != NULL)
        *actualOutputLength = 0;
    if (encodingConverter == NULL || (inputBuffer == NULL && inputBufferLength > 0) || outputBuffer == NULL)
        return paramErr;
    if (inputBufferLength == 0)
        return noErr;
    CFStringRef string = copyReadable(encodingConverter->input, inputBuffer, inputBufferLength, &used);
    if (string == NULL)
        return paramErr;
    CFIndex length = CFStringGetLength(string);
    CFIndex converted = CFStringGetBytes(string, CFRangeMake(0, length), encodingConverter->output, 0, false,
                                         outputBuffer, (CFIndex)outputBufferLength, &written);
    if (converted < length) {
        /* Not all of it fits (or a character has no form in the output):
           the input of what was converted, measured in its encoding. Never
           half of a surrogate pair. */
        if (converted > 0 && CFStringIsSurrogateHighCharacter(CFStringGetCharacterAtIndex(string, converted - 1)))
            converted--;
        if (converted == 0) {
            CFRelease(string);
            return paramErr;
        }
        CFStringGetBytes(string, CFRangeMake(0, converted), encodingConverter->output, 0, false,
                         outputBuffer, (CFIndex)outputBufferLength, &written);
        CFIndex inputBytes = 0;
        CFStringGetBytes(string, CFRangeMake(0, converted), encodingConverter->input, 0, false, NULL, 0, &inputBytes);
        used = (ByteCount)inputBytes;
    }
    CFRelease(string);
    if (actualInputLength != NULL)
        *actualInputLength = used;
    if (actualOutputLength != NULL)
        *actualOutputLength = (ByteCount)written;
    return noErr;
}
