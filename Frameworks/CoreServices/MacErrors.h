/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Error codes of the classic managers still in use.
 */

#ifndef __MACERRORS__
#define __MACERRORS__

enum {
    paramErr = -50,
    unimpErr = -4,
    memFullErr = -108,
    nilHandleErr = -109,
    memWZErr = -111,
    memLockedErr = -117,
    fnfErr = -43,
    /* The value and meaning of the APSL MacOSErrorStrings.h
       (libsecurity_keychain): a file with the same name exists. */
    dupFNErr = -48,
    dirNFErr = -120,
    ioErr = -36,
    eofErr = -39,
    permErr = -54,
    wrPermErr = -61,
    nsvErr = -35,
    bdNamErr = -37,
    tmfoErr = -42,
    opWrErr = -49,
    fnOpnErr = -38,
    resNotFound = -192,
    resFNotFound = -193,
    addResFailed = -194,
    rmvResFailed = -196,
    resAttrErr = -198,
    mapReadErr = -199,
    gestaltUnknownErr = -5550,
    gestaltUndefSelectorErr = -5551,
    gestaltDupSelectorErr = -5552,
    gestaltLocationErr = -5553,
    afpAccessDenied = -5000,
    procNotFound = -600,
    connectionInvalid = -609,
    diffVolErr = -1303,
    errFSRefsDifferent = -1420
};

/* Date and time conversions (DateTimeUtils.h). */
enum {
    kUTCUnderflowErr = -8850,
    kUTCOverflowErr = -8851,
    kIllegalClockValueErr = -8852
};

/* The Text Encoding Converter (TextEncodingConverter.h). The values and
   their meaning from the published CarbonHeaders' MacErrors.h (APSL 2.0
   by its own header; "Version: CarbonCore-769~1"), the tree's
   Developer/Minkar.sdk/usr/include/MacErrors.h (SHA-256
   43a31868f8b86a3b1167e406bfcd787a4c10acb8c32bdf8c5890d6f7c91c4f4a),
   lines 2061, 2067, 2068 and 2080, by their comments there: malformed
   input; no conversion path (by its name only, it has no comment); an
   output too small for the first input element; an output with no room
   for the next one, a partial conversion. */
enum {
    kTextMalformedInputErr = -8739,
    kTECNoConversionPathErr = -8749,
    kTECBufferBelowMinimumSizeErr = -8750,
    kTECOutputBufferFullStatus = -8785
};

#endif
