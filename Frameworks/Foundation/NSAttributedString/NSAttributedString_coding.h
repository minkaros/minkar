/* Copyright (c) 2026 The Minkar contributors
   SPDX-License-Identifier: BSD-2-Clause

   The keyed archive of an attributed string, shared by its classes
   (private to Foundation). */

#import <Foundation/NSAttributedString.h>

@class NSCoder;

/* The attributed string a keyed archive holds (autoreleased), or nil when
   it cannot be read; the coder is told why. */
__attribute__((visibility("hidden")))
NSAttributedString *NSAttributedStringDecodeFromCoder(NSCoder *coder);
