/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A collection of the available fonts: one descriptor for each face
 * fontconfig knows, by its PostScript name, in the order the font manager
 * lists them. With the remove-duplicates option a name comes once.
 */

#import <Foundation/Foundation.h>
#import <CoreText/CTFontCollection.h>
#import <CoreText/CTFontManager.h>
#import "CTTypes.h"

const CFStringRef kCTFontCollectionRemoveDuplicatesOption = CFSTR("kCTFontCollectionRemoveDuplicatesOption");

@interface CTFontCollection : NSObject {
@public
    BOOL _removeDuplicates;
}
@end

@implementation CTFontCollection
@end

CT_DEFINE_TYPE(CTFontCollection, "CTFontCollection")

CTFontCollectionRef CTFontCollectionCreateFromAvailableFonts(CFDictionaryRef options) {
    CTFontCollection *collection = [CTFontCollection new];
    CFTypeRef remove = options != NULL ? CFDictionaryGetValue(options, kCTFontCollectionRemoveDuplicatesOption) : NULL;

    if (remove != NULL && CFGetTypeID(remove) == CFBooleanGetTypeID())
        collection->_removeDuplicates = CFBooleanGetValue((CFBooleanRef)remove);
    else if (remove != NULL && CFGetTypeID(remove) == CFNumberGetTypeID()) {
        int value = 0;
        CFNumberGetValue((CFNumberRef)remove, kCFNumberIntType, &value);
        collection->_removeDuplicates = value != 0;
    }
    return (CTFontCollectionRef)collection;
}

CFArrayRef CTFontCollectionCreateMatchingFontDescriptors(CTFontCollectionRef collection) {
    CTFontCollection *self = (CTFontCollection *)collection;
    CFArrayRef names = CTFontManagerCopyAvailablePostScriptNames();
    CFMutableArrayRef result = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFMutableSetRef seen = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);

    if (self == nil || names == NULL) {
        if (names != NULL)
            CFRelease(names);
        CFRelease(seen);
        CFRelease(result);
        return NULL;
    }
    for (CFIndex i = 0; i < CFArrayGetCount(names); i++) {
        CFStringRef name = CFArrayGetValueAtIndex(names, i);

        if (self->_removeDuplicates) {
            if (CFSetContainsValue(seen, name))
                continue;
            CFSetAddValue(seen, name);
        }
        /* Each face with all its attributes (family, style, traits), as a
           matched descriptor has them: callers read the traits without
           asking first. */
        CTFontDescriptorRef named = CTFontDescriptorCreateWithNameAndSize(name, 0);
        CTFontDescriptorRef descriptor = named != NULL ? CTFontDescriptorCreateMatchingFontDescriptor(named, NULL) : NULL;
        if (descriptor == NULL && named != NULL)
            descriptor = CFRetain(named);
        if (named != NULL)
            CFRelease(named);
        if (descriptor != NULL) {
            CFArrayAppendValue(result, descriptor);
            CFRelease(descriptor);
        }
    }
    CFRelease(seen);
    CFRelease(names);
    if (CFArrayGetCount(result) == 0) {
        CFRelease(result);
        return NULL;
    }
    return result;
}
