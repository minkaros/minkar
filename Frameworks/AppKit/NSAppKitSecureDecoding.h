/* Copyright (c) 2026 The Minkar contributors
   SPDX-License-Identifier: BSD-2-Clause

   Helpers for AppKit's secure decoding (private, not installed).

   A class answers YES to +supportsSecureCoding only when its initWithCoder:
   reads every object with decodeObjectOfClass:forKey: or
   decodeObjectOfClasses:forKey:, bounds every number, count, length and
   range it takes from the archive before using it, and gives nil for data
   that is not valid, without leaving an object half made. */

#import <Foundation/NSCoder.h>
#import <Foundation/NSError.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/FoundationErrors.h>
#include <math.h>

/* Reports data that cannot be read. The documentation of failWithError:
   (and of NSCoderReadCorruptError): the coder records the error, or raises
   when its failure policy is to raise. A coder that is neither secure nor
   set to record errors (a nib, an old unarchiver) is not made to raise:
   the caller just gives nil, as it did before. */
static inline void NSAppKitDecodingFailed(NSCoder *coder, NSString *reason) {
   if([coder requiresSecureCoding] ||
      [coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn){
    NSDictionary *info=[NSDictionary dictionaryWithObject:reason forKey:NSDebugDescriptionErrorKey];

    [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:info]];
   }
}

/* Whether decoding already failed (a value decoded after that is 0 or nil
   and must not be taken as the archive's). */
static inline BOOL NSAppKitDecodingHasFailed(NSCoder *coder) {
   return [coder decodingFailurePolicy]==NSDecodingFailurePolicySetErrorAndReturn && [coder error]!=nil;
}

/* A finite number in [min,max]. */
static inline BOOL NSAppKitDecodedNumberIsValid(double value, double min, double max) {
   return isfinite(value) && value>=min && value<=max;
}

@class NSBitmapImageRep, NSData;

/* A bitmap from an archived TIFF, its every image's size bounded from its
   header before it is decoded (NSBitmapImageRep.m); nil for data that is
   not such a TIFF. */
__attribute__((visibility("hidden")))
NSBitmapImageRep *_NSBitmapImageRepFromArchivedTIFF(NSData *data);
