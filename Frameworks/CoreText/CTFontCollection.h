/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Font collections: the fonts available, as descriptors.
 */

#import <CoreText/CoreTextExport.h>
#import <CoreText/CTFontDescriptor.h>
#import <CoreFoundation/CoreFoundation.h>

typedef const struct __CTFontCollection *CTFontCollectionRef;

/* MINKAR-INTERFACE-UNSOURCED: the string of the option's name; the
   documentation gives the name, not the string. See Docs/Licensing.md. */
CORETEXT_EXPORT const CFStringRef kCTFontCollectionRemoveDuplicatesOption;

CORETEXT_EXPORT CFTypeID CTFontCollectionGetTypeID(void);
CORETEXT_EXPORT CTFontCollectionRef CTFontCollectionCreateFromAvailableFonts(CFDictionaryRef options);
CORETEXT_EXPORT CTFontCollectionRef CTFontCollectionCreateWithFontDescriptors(CFArrayRef queryDescriptors,
                                                                              CFDictionaryRef options);
CORETEXT_EXPORT CFArrayRef CTFontCollectionCreateMatchingFontDescriptors(CTFontCollectionRef collection);
CORETEXT_EXPORT CFArrayRef CTFontCollectionCreateMatchingFontDescriptorsForFamily(CTFontCollectionRef collection,
                                                                                  CFStringRef familyName,
                                                                                  CFDictionaryRef options);
