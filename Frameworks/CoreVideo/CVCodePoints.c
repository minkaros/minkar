/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The color primaries, transfer functions and Y'CbCr matrices of the
 * image buffer attachments, from and to the integer code points of
 * ISO/IEC 23091-2 (ITU-T H.273: ColourPrimaries, TransferCharacteristics,
 * MatrixCoefficients). Written in a clean room (group cr/iina-utm-libs,
 * 19 Dec 2026) from the public documentation of
 * CVColorPrimariesGetStringForIntegerCodePoint,
 * CVTransferFunctionGetStringForIntegerCodePoint,
 * CVYCbCrMatrixGetStringForIntegerCodePoint and their inverses, and from
 * Recommendation ITU-T H.273's tables: each code point goes to the
 * constant that names the same standard (or the same chromaticities,
 * curve or matrix); a code point with no such constant gives NULL, and a
 * string with no code point 2, "unspecified". IINA imports the first
 * three.
 */

#include "CVPixelBuffer.h"

typedef struct {
    int codePoint;
    const CFStringRef *constant;
} CodePoint;

/* H.273, table 2. 4 (BT.470 M), 8 (generic film), 10 (CIE 1931 XYZ) have
   no constant. 6 (SMPTE 170M) and 7 (SMPTE 240M) have the same
   primaries, SMPTE C; 22's chromaticities (0.630/0.340, 0.295/0.605,
   0.155/0.077) are the P22 phosphors'. Both directions take the first
   entry for a constant. */
static const CodePoint primaries[] = {
    { 1, &kCVImageBufferColorPrimaries_ITU_R_709_2 },
    { 5, &kCVImageBufferColorPrimaries_EBU_3213 },
    { 6, &kCVImageBufferColorPrimaries_SMPTE_C },
    { 7, &kCVImageBufferColorPrimaries_SMPTE_C },
    { 9, &kCVImageBufferColorPrimaries_ITU_R_2020 },
    { 11, &kCVImageBufferColorPrimaries_DCI_P3 },
    { 12, &kCVImageBufferColorPrimaries_P3_D65 },
    { 22, &kCVImageBufferColorPrimaries_P22 },
};

/* H.273, table 3. 6 (SMPTE 170M) is BT.709's curve; 14 and 15 are
   BT.2020's at 10 and 12 bits. */
static const CodePoint transferFunctions[] = {
    { 1, &kCVImageBufferTransferFunction_ITU_R_709_2 },
    { 6, &kCVImageBufferTransferFunction_ITU_R_709_2 },
    { 7, &kCVImageBufferTransferFunction_SMPTE_240M_1995 },
    { 8, &kCVImageBufferTransferFunction_Linear },
    { 13, &kCVImageBufferTransferFunction_sRGB },
    { 14, &kCVImageBufferTransferFunction_ITU_R_2020 },
    { 15, &kCVImageBufferTransferFunction_ITU_R_2020 },
    { 16, &kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ },
    { 17, &kCVImageBufferTransferFunction_SMPTE_ST_428_1 },
    { 18, &kCVImageBufferTransferFunction_ITU_R_2100_HLG },
};

/* H.273, table 4. 5 (BT.470 BG) and 6 (SMPTE 170M) are BT.601's matrix;
   9 is BT.2020's non-constant luminance one. */
static const CodePoint matrices[] = {
    { 1, &kCVImageBufferYCbCrMatrix_ITU_R_709_2 },
    { 5, &kCVImageBufferYCbCrMatrix_ITU_R_601_4 },
    { 6, &kCVImageBufferYCbCrMatrix_ITU_R_601_4 },
    { 7, &kCVImageBufferYCbCrMatrix_SMPTE_240M_1995 },
    { 9, &kCVImageBufferYCbCrMatrix_ITU_R_2020 },
};

#define COUNT(a) (sizeof(a) / sizeof((a)[0]))
/* H.273's "unspecified". */
#define UNSPECIFIED 2

static CFStringRef stringFor(const CodePoint *table, size_t count, int codePoint) {
    for (size_t i = 0; i < count; i++)
        if (table[i].codePoint == codePoint)
            return *table[i].constant;
    return NULL;
}

static int codePointFor(const CodePoint *table, size_t count, CFStringRef string) {
    if (string != NULL)
        for (size_t i = 0; i < count; i++)
            if (CFEqual(*table[i].constant, string))
                return table[i].codePoint;
    return UNSPECIFIED;
}

CFStringRef CVColorPrimariesGetStringForIntegerCodePoint(int colorPrimariesCodePoint) {
    return stringFor(primaries, COUNT(primaries), colorPrimariesCodePoint);
}

CFStringRef CVTransferFunctionGetStringForIntegerCodePoint(int transferFunctionCodePoint) {
    return stringFor(transferFunctions, COUNT(transferFunctions), transferFunctionCodePoint);
}

CFStringRef CVYCbCrMatrixGetStringForIntegerCodePoint(int yCbCrMatrixCodePoint) {
    return stringFor(matrices, COUNT(matrices), yCbCrMatrixCodePoint);
}

int CVColorPrimariesGetIntegerCodePointForString(CFStringRef colorPrimariesString) {
    return codePointFor(primaries, COUNT(primaries), colorPrimariesString);
}

int CVTransferFunctionGetIntegerCodePointForString(CFStringRef transferFunctionString) {
    return codePointFor(transferFunctions, COUNT(transferFunctions), transferFunctionString);
}

int CVYCbCrMatrixGetIntegerCodePointForString(CFStringRef yCbCrMatrixString) {
    return codePointFor(matrices, COUNT(matrices), yCbCrMatrixString);
}
