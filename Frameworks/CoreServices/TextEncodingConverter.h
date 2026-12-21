/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Text Encoding Converter: a text encoding's base, variant and format
 * in one number, and converters between two encodings, on CFString.
 *
 * The layout and the values come from the tree's CoreFoundation (APSL):
 * CFString.h gives kCFStringEncodingUnicode (0x0100,
 * kTextEncodingUnicodeDefault with kTextEncodingDefaultFormat) and the
 * UTF-8, UTF-16 and UTF-32 encodings with their formats in bits 26 and up
 * (CFString.c reads the format there); CFUniChar.h gives the UTF-16, UTF-8
 * and UTF-32 format numbers (0, 2, 3). The variant takes the bits in
 * between, 16 to 25. A CFStringEncoding is a text encoding of the default
 * variant. The variants (Unicode normalization forms among them) are kept
 * in the number and not applied.
 */

#ifndef __TEXTENCODINGCONVERTER__
#define __TEXTENCODINGCONVERTER__

#include <CoreFoundation/CoreFoundation.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef UInt32 TextEncodingBase;
typedef UInt32 TextEncodingVariant;
typedef UInt32 TextEncodingFormat;
typedef UInt32 TextEncoding;
typedef UInt8 *TextPtr;
typedef const UInt8 *ConstTextPtr;
typedef struct OpaqueTECObjectRef *TECObjectRef;

enum {
    kTextEncodingUnicodeDefault = 0x0100,
    kTextEncodingDefaultVariant = 0,
    kTextEncodingDefaultFormat = 0,
    kUnicode16BitFormat = 0,
    kUnicodeUTF8Format = 2,
    kUnicodeUTF32Format = 3,
    kUnicodeUTF16BEFormat = 4,
    kUnicodeUTF16LEFormat = 5,
    kUnicodeUTF32BEFormat = 6,
    kUnicodeUTF32LEFormat = 7
};

TextEncoding CreateTextEncoding(TextEncodingBase encodingBase, TextEncodingVariant encodingVariant,
                                TextEncodingFormat encodingFormat);
/* noErr; paramErr without a place for the converter, kTECNoConversionPathErr
   when either encoding has no converter. */
OSStatus TECCreateConverter(TECObjectRef *newEncodingConverter, TextEncoding inputEncoding,
                            TextEncoding outputEncoding);
/* Converts what fits in the output from the input's start; an incomplete
   character at the input's end is left for the next call. noErr;
   kTECOutputBufferFullStatus when the output has no room for the next
   character (what was converted is given); kTECBufferBelowMinimumSizeErr
   when it has none for the first; kTextMalformedInputErr when the input
   cannot be read in its encoding; paramErr for a bad argument, and when
   the first character has no form in the output (one that is not first
   ends the conversion there with noErr). See MacErrors.h for the codes'
   source. */
OSStatus TECConvertText(TECObjectRef encodingConverter, ConstTextPtr inputBuffer, ByteCount inputBufferLength,
                        ByteCount *actualInputLength, TextPtr outputBuffer, ByteCount outputBufferLength,
                        ByteCount *actualOutputLength);

#ifdef __cplusplus
}
#endif

#endif
