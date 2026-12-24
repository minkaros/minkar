/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A collection of the available fonts: one descriptor for each face
 * fontconfig knows, by its PostScript name, in the order the font manager
 * lists them. With the remove-duplicates option a name comes once.
 * A collection made from query descriptors holds the faces that match any
 * of them (CTFontDescriptorCreateMatchingFontDescriptors), each once.
 */

#import <Foundation/Foundation.h>
#import <CoreText/CTFontCollection.h>
#import <CoreText/CTFontManager.h>
#import "CTTypes.h"

const CFStringRef kCTFontCollectionRemoveDuplicatesOption = CFSTR("kCTFontCollectionRemoveDuplicatesOption");

@interface CTFontCollection : NSObject {
@public
    BOOL _removeDuplicates;
    BOOL _queried;          /* made from query descriptors */
    CFArrayRef _queries;
}
@end

@implementation CTFontCollection
- (void)dealloc {
    if (_queries != NULL)
        CFRelease(_queries);
    [super dealloc];
}
@end

CT_DEFINE_TYPE(CTFontCollection, "CTFontCollection")

static void readOptions(CTFontCollection *collection, CFDictionaryRef options);

CTFontCollectionRef CTFontCollectionCreateFromAvailableFonts(CFDictionaryRef options) {
    CTFontCollection *collection = [CTFontCollection new];
    readOptions(collection, options);
    return (CTFontCollectionRef)collection;
}

/* No query descriptors: an empty collection. */
CTFontCollectionRef CTFontCollectionCreateWithFontDescriptors(CFArrayRef queryDescriptors, CFDictionaryRef options) {
    CTFontCollection *collection = [CTFontCollection new];
    readOptions(collection, options);
    collection->_queried = YES;
    if (queryDescriptors != NULL && CFGetTypeID(queryDescriptors) == CFArrayGetTypeID())
        collection->_queries = CFArrayCreateCopy(NULL, queryDescriptors);
    return (CTFontCollectionRef)collection;
}

static void readOptions(CTFontCollection *collection, CFDictionaryRef options) {
    CFTypeRef remove = options != NULL ? CFDictionaryGetValue(options, kCTFontCollectionRemoveDuplicatesOption) : NULL;

    if (remove != NULL && CFGetTypeID(remove) == CFBooleanGetTypeID())
        collection->_removeDuplicates = CFBooleanGetValue((CFBooleanRef)remove);
    else if (remove != NULL && CFGetTypeID(remove) == CFNumberGetTypeID()) {
        int value = 0;
        CFNumberGetValue((CFNumberRef)remove, kCFNumberIntType, &value);
        collection->_removeDuplicates = value != 0;
    }
}

/* The faces that match any query, each once (by PostScript name). */
static CFArrayRef copyQueried(CTFontCollection *self) {
    CFMutableArrayRef result = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFMutableSetRef seen = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
    CFIndex count = self->_queries != NULL ? CFArrayGetCount(self->_queries) : 0;
    for (CFIndex i = 0; i < count; i++) {
        CTFontDescriptorRef query = CFArrayGetValueAtIndex(self->_queries, i);
        if (query == NULL || CFGetTypeID(query) != CTFontDescriptorGetTypeID())
            continue;
        CFArrayRef matches = CTFontDescriptorCreateMatchingFontDescriptors(query, NULL);
        for (CFIndex j = 0; matches != NULL && j < CFArrayGetCount(matches); j++) {
            CTFontDescriptorRef match = CFArrayGetValueAtIndex(matches, j);
            CFStringRef name = CTFontDescriptorCopyAttribute(match, kCTFontNameAttribute);
            if (name == NULL || !CFSetContainsValue(seen, name)) {
                if (name != NULL)
                    CFSetAddValue(seen, name);
                CFArrayAppendValue(result, match);
            }
            if (name != NULL)
                CFRelease(name);
        }
        if (matches != NULL)
            CFRelease(matches);
    }
    CFRelease(seen);
    if (CFArrayGetCount(result) == 0) {
        CFRelease(result);
        return NULL;
    }
    return result;
}

CFArrayRef CTFontCollectionCreateMatchingFontDescriptors(CTFontCollectionRef collection) {
    CTFontCollection *self = (CTFontCollection *)collection;
    if (self != nil && self->_queried)
        return copyQueried(self);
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

/* The collection's descriptors whose family is familyName; NULL when
   there is none. options: as for the collection's own matching. */
CFArrayRef CTFontCollectionCreateMatchingFontDescriptorsForFamily(CTFontCollectionRef collection, CFStringRef familyName,
                                                                  CFDictionaryRef options) {
    (void)options;
    if (collection == NULL || familyName == NULL)
        return NULL;
    CFArrayRef all = CTFontCollectionCreateMatchingFontDescriptors(collection);
    if (all == NULL)
        return NULL;
    CFMutableArrayRef found = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0, n = CFArrayGetCount(all); i < n; i++) {
        CTFontDescriptorRef descriptor = (CTFontDescriptorRef)CFArrayGetValueAtIndex(all, i);
        CFStringRef family = CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute);
        if (family != NULL) {
            if (CFStringCompare(family, familyName, kCFCompareCaseInsensitive) == kCFCompareEqualTo)
                CFArrayAppendValue(found, descriptor);
            CFRelease(family);
        }
    }
    CFRelease(all);
    if (CFArrayGetCount(found) == 0) {
        CFRelease(found);
        /* A family the system lacks has the faces drawn in its place, as
           NSFontManager gives them (the table is AppKit's, with the fonts). */
        Class fonts = NSClassFromString(@"O2Font_FT");
        NSString *other = [fonts respondsToSelector:@selector(familyStandingInForFamily:)] ?
            [fonts performSelector:@selector(familyStandingInForFamily:) withObject:(id)familyName] : nil;
        if (other != nil && [other caseInsensitiveCompare:(NSString *)familyName] != NSOrderedSame)
            return CTFontCollectionCreateMatchingFontDescriptorsForFamily(collection, (CFStringRef)other, options);
        return NULL;
    }
    return found;
}
