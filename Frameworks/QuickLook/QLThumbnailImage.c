/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * QLThumbnailImageCreate: a document's thumbnail, made in the calling
 * process, synchronously, with no thread of its own.
 *
 * The file's content type comes from LaunchServices (its extension), else
 * from the type declarations of the installed generators, else from the
 * URL's type identifier resource. The thumbnail comes, in this order:
 *
 *  - from a Quick Look generator for that type: a .qlgenerator bundle in
 *    ~/Library/QuickLook, /Library/QuickLook or /System/Library/QuickLook
 *    whose CFBundleDocumentTypes name the type (LSItemContentTypes) or one
 *    it conforms to, loaded as a CFPlugIn of kQLGeneratorTypeID and asked
 *    through kQLGeneratorCallbacksInterfaceID with a thumbnail request;
 *    the image the generator sets is the thumbnail;
 *  - when there is no generator for the type, or it sets no image: for an
 *    image ImageIO opens, its thumbnail from CGImageSource; for a PDF, its
 *    first page drawn on white;
 *  - else there is none, and the result is NULL (the caller draws the
 *    file's icon).
 *
 * The thumbnail fits in maxThumbnailSize (in points) times the scale
 * factor (kQLThumbnailOptionScaleFactorKey, 1 without it), in pixels,
 * keeping its aspect ratio; it is made smaller, never larger, than the
 * image or page at that scale. kQLThumbnailOptionIconModeKey is handed to
 * the generator in the options; Minkar draws no icon decoration around a
 * thumbnail, so in that mode the image is the same.
 */

#include "QuickLook.h"
#include <CoreServices/CoreServices.h>
#include <dirent.h>
#include <limits.h>
#include <math.h>
#include <pwd.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define RELEASE(x) do { if ((x) != NULL) { CFRelease(x); (x) = NULL; } } while (0)

/* The largest side of a thumbnail, in pixels: Minkar's own limit, so a
   huge maximum size does not allocate without bound. */
#define MAX_SIDE 16384

static const char kSuffix[] = ".qlgenerator";

/* An installed generator: its bundle and its Info.plist. */
typedef struct {
    CFURLRef url;
    CFDictionaryRef info;
} Generator;

typedef struct {
    Generator *items;
    CFIndex count;
} Generators;

static Boolean sameString(CFTypeRef a, CFStringRef b) {
    return a != NULL && CFGetTypeID(a) == CFStringGetTypeID() &&
           CFStringCompare((CFStringRef)a, b, kCFCompareCaseInsensitive) == kCFCompareEqualTo;
}

static CFTypeRef valueOfType(CFDictionaryRef dictionary, CFStringRef key, CFTypeID type) {
    CFTypeRef value;

    if (dictionary == NULL || CFGetTypeID(dictionary) != CFDictionaryGetTypeID())
        return NULL;
    value = CFDictionaryGetValue(dictionary, key);
    return value != NULL && CFGetTypeID(value) == type ? value : NULL;
}

/* Whether a bundle's Info.plist names the generator plug-in type among
   its CFPlugInTypes. */
static Boolean isGenerator(CFDictionaryRef info) {
    CFDictionaryRef types = valueOfType(info, CFSTR("CFPlugInTypes"), CFDictionaryGetTypeID());
    Boolean found = false;
    CFIndex n;

    if (types == NULL)
        return false;
    n = CFDictionaryGetCount(types);
    if (n > 0) {
        const void **keys = calloc((size_t)n, sizeof(void *));
        if (keys == NULL)
            return false;
        CFDictionaryGetKeysAndValues(types, keys, NULL);
        for (CFIndex i = 0; i < n && !found; i++) {
            if (CFGetTypeID(keys[i]) != CFStringGetTypeID())
                continue;
            CFUUIDRef uuid = CFUUIDCreateFromString(NULL, (CFStringRef)keys[i]);
            found = uuid != NULL && CFEqual(uuid, kQLGeneratorTypeID);
            RELEASE(uuid);
        }
        free(keys);
    }
    return found;
}

static CFComparisonResult compareNames(const void *a, const void *b, void *context) {
    (void)context;
    return CFStringCompare((CFStringRef)a, (CFStringRef)b, 0);
}

static void addFolder(Generators *list, const char *folder) {
    DIR *dir = opendir(folder);
    CFMutableArrayRef names;
    struct dirent *entry;

    if (dir == NULL)
        return;
    names = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    while ((entry = readdir(dir)) != NULL) {
        size_t length = strlen(entry->d_name);
        if (entry->d_name[0] == '.' || length <= sizeof(kSuffix) - 1 ||
            strcasecmp(entry->d_name + length - (sizeof(kSuffix) - 1), kSuffix) != 0)
            continue;
        CFStringRef name = CFStringCreateWithFileSystemRepresentation(NULL, entry->d_name);
        if (name != NULL) {
            CFArrayAppendValue(names, name);
            CFRelease(name);
        }
    }
    closedir(dir);
    /* readdir's order is the file system's: by name instead. */
    CFArraySortValues(names, CFRangeMake(0, CFArrayGetCount(names)), compareNames, NULL);

    for (CFIndex i = 0; i < CFArrayGetCount(names); i++) {
        char name[PATH_MAX], path[PATH_MAX];
        if (!CFStringGetFileSystemRepresentation(CFArrayGetValueAtIndex(names, i), name, sizeof(name)) ||
            (size_t)snprintf(path, sizeof(path), "%s/%s", folder, name) >= sizeof(path))
            continue;
        CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)path, (CFIndex)strlen(path), true);
        CFDictionaryRef info = url != NULL ? CFBundleCopyInfoDictionaryForURL(url) : NULL;
        Generator *grown = isGenerator(info) ? realloc(list->items, (size_t)(list->count + 1) * sizeof(Generator)) : NULL;
        if (grown == NULL) {
            RELEASE(url);
            RELEASE(info);
            continue;
        }
        list->items = grown;
        list->items[list->count].url = url;
        list->items[list->count].info = info;
        list->count++;
    }
    CFRelease(names);
}

/* The installed generators, the user's first, then the local ones, then
   the system's; by name within a folder. */
static void findGenerators(Generators *list) {
    const char *home = getenv("HOME");
    char folder[PATH_MAX];

    list->items = NULL;
    list->count = 0;
    if (home == NULL || home[0] == '\0') {
        struct passwd *user = getpwuid(getuid());
        home = user != NULL ? user->pw_dir : NULL;
    }
    if (home != NULL && (size_t)snprintf(folder, sizeof(folder), "%s/Library/QuickLook", home) < sizeof(folder))
        addFolder(list, folder);
    addFolder(list, "/Library/QuickLook");
    addFolder(list, "/System/Library/QuickLook");
}

static void freeGenerators(Generators *list) {
    for (CFIndex i = 0; i < list->count; i++) {
        RELEASE(list->items[i].url);
        RELEASE(list->items[i].info);
    }
    free(list->items);
    list->items = NULL;
    list->count = 0;
}

/* Whether a generator's document types name type (exactly, or a type it
   conforms to when conforming). */
static Boolean handles(const Generator *generator, CFStringRef type, Boolean conforming) {
    CFArrayRef documents = valueOfType(generator->info, CFSTR("CFBundleDocumentTypes"), CFArrayGetTypeID());

    for (CFIndex d = 0; documents != NULL && d < CFArrayGetCount(documents); d++) {
        CFArrayRef types = valueOfType(CFArrayGetValueAtIndex(documents, d), CFSTR("LSItemContentTypes"),
                                       CFArrayGetTypeID());
        for (CFIndex t = 0; types != NULL && t < CFArrayGetCount(types); t++) {
            CFTypeRef declared = CFArrayGetValueAtIndex(types, t);
            if (sameString(declared, type))
                return true;
            if (conforming && CFGetTypeID(declared) == CFStringGetTypeID() &&
                UTTypeConformsTo(type, (CFStringRef)declared))
                return true;
        }
    }
    return false;
}

/* The generator for type: the first that names it, else the first that
   names a type it conforms to; NULL if none. */
static const Generator *generatorFor(const Generators *list, CFStringRef type) {
    for (int conforming = 0; conforming <= 1; conforming++)
        for (CFIndex i = 0; i < list->count; i++)
            if (handles(&list->items[i], type, conforming))
                return &list->items[i];
    return NULL;
}

/* Whether a declaration's filename extension tags include extension. */
static Boolean declaresExtension(CFDictionaryRef declaration, CFStringRef extension) {
    CFDictionaryRef tags = valueOfType(declaration, kUTTypeTagSpecificationKey, CFDictionaryGetTypeID());
    CFTypeRef value = tags != NULL ? CFDictionaryGetValue(tags, kUTTagClassFilenameExtension) : NULL;

    if (value == NULL)
        return false;
    if (CFGetTypeID(value) == CFStringGetTypeID())
        return sameString(value, extension);
    if (CFGetTypeID(value) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(value); i++)
            if (sameString(CFArrayGetValueAtIndex(value, i), extension))
                return true;
    return false;
}

/* The type a generator declares for extension in its Info.plist
   (UTExportedTypeDeclarations, then UTImportedTypeDeclarations), for the
   types LaunchServices does not know; NULL if none does. */
static CFStringRef copyGeneratorType(const Generators *list, CFStringRef extension) {
    const CFStringRef keys[] = { kUTExportedTypeDeclarationsKey, kUTImportedTypeDeclarationsKey };

    for (CFIndex i = 0; i < list->count; i++)
        for (size_t k = 0; k < sizeof(keys) / sizeof(keys[0]); k++) {
            CFArrayRef declarations = valueOfType(list->items[i].info, keys[k], CFArrayGetTypeID());
            for (CFIndex d = 0; declarations != NULL && d < CFArrayGetCount(declarations); d++) {
                CFDictionaryRef declaration = CFArrayGetValueAtIndex(declarations, d);
                CFStringRef identifier = valueOfType(declaration, kUTTypeIdentifierKey, CFStringGetTypeID());
                if (identifier != NULL && declaresExtension(declaration, extension))
                    return CFRetain(identifier);
            }
        }
    return NULL;
}

/* The file's content type. */
static CFStringRef copyContentType(CFURLRef url, const Generators *list) {
    CFStringRef extension = CFURLCopyPathExtension(url);
    CFStringRef type = NULL, dynamic = NULL, resource = NULL;

    if (extension != NULL && CFStringGetLength(extension) > 0) {
        type = UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension, extension, NULL);
        if (type != NULL && UTTypeIsDynamic(type)) {
            dynamic = type;
            type = copyGeneratorType(list, extension);
        }
    }
    RELEASE(extension);
    if (type != NULL) {
        RELEASE(dynamic);
        return type;
    }
    if (!CFURLCopyResourcePropertyForKey(url, kCFURLTypeIdentifierKey, &resource, NULL))
        resource = NULL;
    if (resource != NULL && CFGetTypeID(resource) != CFStringGetTypeID())
        RELEASE(resource);
    /* The resource's answer is the generic public.data for any extension
       it does not know: the dynamic type says more. */
    if (resource != NULL && (dynamic == NULL || !sameString(resource, CFSTR("public.data")))) {
        RELEASE(dynamic);
        return resource;
    }
    RELEASE(resource);
    return dynamic;
}

/* The image a generator sets for url, or NULL. */
static CGImageRef generatorImage(const Generator *generator, CFURLRef url, CFStringRef type, CGSize maxSize,
                                 CFDictionaryRef options) {
    CFPlugInRef plugIn = CFPlugInCreate(NULL, generator->url);
    CFArrayRef factories = plugIn != NULL ? CFPlugInFindFactoriesForPlugInTypeInPlugIn(kQLGeneratorTypeID, plugIn) : NULL;
    CGImageRef image = NULL;

    if (factories != NULL && CFArrayGetCount(factories) > 0) {
        CFUUIDRef factory = CFArrayGetValueAtIndex(factories, 0);
        IUnknownVTbl **unknown = CFPlugInInstanceCreate(NULL, factory, kQLGeneratorTypeID);
        QLGeneratorInterfaceStruct **callbacks = NULL;

        if (unknown != NULL) {
            if ((*unknown)->QueryInterface(unknown, CFUUIDGetUUIDBytes(kQLGeneratorCallbacksInterfaceID),
                                           (LPVOID *)&callbacks) != S_OK)
                callbacks = NULL;
            (*unknown)->Release(unknown);
        }
        if (callbacks != NULL) {
            QLThumbnailRequestRef request = _QLThumbnailRequestCreate(url, type, maxSize, options,
                                                                      CFPlugInGetBundle(plugIn));
            if (request != NULL && (*callbacks)->GenerateThumbnailForURL != NULL) {
                /* Its status is not what decides: the image it set is. */
                (void)(*callbacks)->GenerateThumbnailForURL(callbacks, request, url, type, options, maxSize);
                image = _QLThumbnailRequestCopyImage(request);
            }
            RELEASE(request);
            (*callbacks)->Release(callbacks);
        }
    }
    RELEASE(factories);
    RELEASE(plugIn);
    return image;
}

static CGContextRef createBitmap(size_t width, size_t height) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
                                                 kCGImageAlphaPremultipliedLast);

    CGColorSpaceRelease(space);
    if (context != NULL)
        CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    return context;
}

/* width × height scaled to fit in maxWidth × maxHeight, never larger than
   limit times itself, keeping the ratio; at least 1 × 1. */
static void fit(double width, double height, size_t maxWidth, size_t maxHeight, double limit, size_t *outWidth,
                size_t *outHeight) {
    double scale = fmin(fmin((double)maxWidth / width, (double)maxHeight / height), limit);
    double w = floor(width * scale + 0.5), h = floor(height * scale + 0.5);

    *outWidth = (size_t)fmin(fmax(w, 1), (double)maxWidth);
    *outHeight = (size_t)fmin(fmax(h, 1), (double)maxHeight);
}

/* image if it fits in maxWidth × maxHeight pixels, else a copy scaled down
   to fit; consumes image. */
static CGImageRef fitImage(CGImageRef image, size_t maxWidth, size_t maxHeight) {
    size_t width, height, w, h;
    CGContextRef context;
    CGImageRef scaled = NULL;

    if (image == NULL)
        return NULL;
    width = CGImageGetWidth(image);
    height = CGImageGetHeight(image);
    if (width == 0 || height == 0) {
        CGImageRelease(image);
        return NULL;
    }
    if (width <= maxWidth && height <= maxHeight)
        return image;
    fit((double)width, (double)height, maxWidth, maxHeight, 1, &w, &h);
    context = createBitmap(w, h);
    if (context != NULL) {
        CGContextDrawImage(context, CGRectMake(0, 0, w, h), image);
        scaled = CGBitmapContextCreateImage(context);
        CGContextRelease(context);
    }
    CGImageRelease(image);
    return scaled;
}

/* An image ImageIO opens: its thumbnail, at most maxSide pixels on its
   longer side. */
static CGImageRef imageThumbnail(CFURLRef url, CFStringRef type, size_t maxSide) {
    CGImageSourceRef source;
    CGImageRef image = NULL;

    if (!UTTypeConformsTo(type, kUTTypeImage))
        return NULL;
    source = CGImageSourceCreateWithURL(url, NULL);
    if (source == NULL)
        return NULL;
    if (CGImageSourceGetCount(source) > 0) {
        double side = (double)maxSide;
        CFNumberRef maximum = CFNumberCreate(NULL, kCFNumberDoubleType, &side);
        const void *keys[] = { kCGImageSourceCreateThumbnailFromImageAlways,
                               kCGImageSourceCreateThumbnailWithTransform, kCGImageSourceThumbnailMaxPixelSize };
        const void *values[] = { kCFBooleanTrue, kCFBooleanTrue, maximum };
        CFDictionaryRef options = maximum != NULL
            ? CFDictionaryCreate(NULL, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks)
            : NULL;

        if (options != NULL)
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options);
        RELEASE(options);
        RELEASE(maximum);
    }
    CFRelease(source);
    return image;
}

/* A PDF: its first page on white, fitted in maxWidth × maxHeight pixels
   and no larger than the page at scale. */
static CGImageRef pdfThumbnail(CFURLRef url, CFStringRef type, size_t maxWidth, size_t maxHeight, double scale) {
    CGPDFDocumentRef document;
    CGPDFPageRef page;
    CGRect box;
    CGContextRef context;
    CGImageRef image = NULL;
    double width, height;
    size_t w, h;
    int angle;

    if (!UTTypeConformsTo(type, kUTTypePDF))
        return NULL;
    document = CGPDFDocumentCreateWithURL(url);
    if (document == NULL)
        return NULL;
    page = CGPDFDocumentGetNumberOfPages(document) > 0 ? CGPDFDocumentGetPage(document, 1) : NULL;
    if (page == NULL) {
        CGPDFDocumentRelease(document);
        return NULL;
    }
    box = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
    if (CGRectIsEmpty(box))
        box = CGPDFPageGetBoxRect(page, kCGPDFMediaBox);
    angle = ((CGPDFPageGetRotationAngle(page) % 360) + 360) % 360;
    angle -= angle % 90;
    if (CGRectIsEmpty(box) || CGRectIsInfinite(box)) {
        CGPDFDocumentRelease(document);
        return NULL;
    }
    box = CGRectStandardize(box);
    width = angle % 180 == 0 ? box.size.width : box.size.height;
    height = angle % 180 == 0 ? box.size.height : box.size.width;
    fit(width, height, maxWidth, maxHeight, scale, &w, &h);

    context = createBitmap(w, h);
    if (context != NULL) {
        /* The page's box, turned by its rotation (clockwise), fills the
           bitmap. */
        CGAffineTransform turn = CGAffineTransformIdentity;
        if (angle == 90)
            turn = CGAffineTransformMake(0, -1, 1, 0, 0, box.size.width);
        else if (angle == 180)
            turn = CGAffineTransformMake(-1, 0, 0, -1, box.size.width, box.size.height);
        else if (angle == 270)
            turn = CGAffineTransformMake(0, 1, -1, 0, box.size.height, 0);

        CGContextSetRGBFillColor(context, 1, 1, 1, 1);
        CGContextFillRect(context, CGRectMake(0, 0, w, h));
        CGContextScaleCTM(context, (CGFloat)w / width, (CGFloat)h / height);
        CGContextConcatCTM(context, turn);
        CGContextTranslateCTM(context, -box.origin.x, -box.origin.y);
        CGContextClipToRect(context, box);
        CGContextDrawPDFPage(context, page);
        image = CGBitmapContextCreateImage(context);
        CGContextRelease(context);
    }
    CGPDFDocumentRelease(document);
    return image;
}

static double scaleFactor(CFDictionaryRef options) {
    CFNumberRef number = valueOfType(options, kQLThumbnailOptionScaleFactorKey, CFNumberGetTypeID());
    double scale = 1;

    if (number != NULL && CFNumberGetValue(number, kCFNumberDoubleType, &scale) && isfinite(scale) && scale > 0)
        return scale;
    return 1;
}

/* side points at scale, in pixels (a fraction of a pixel left out). */
static size_t pixels(CGFloat side, double scale) {
    double value = floor((double)side * scale + 1e-6);

    if (!isfinite(value) || value < 1)
        return 0;
    return value > MAX_SIDE ? MAX_SIDE : (size_t)value;
}

CGImageRef QLThumbnailImageCreate(CFAllocatorRef allocator, CFURLRef url, CGSize maxThumbnailSize, CFDictionaryRef options) {
    char path[PATH_MAX];
    struct stat st;
    double scale = scaleFactor(options);
    size_t maxWidth = pixels(maxThumbnailSize.width, scale), maxHeight = pixels(maxThumbnailSize.height, scale);
    Generators generators;
    const Generator *generator;
    CFStringRef type;
    CGImageRef image = NULL;

    (void)allocator; /* a CGImage takes no allocator */
    if (url == NULL || maxWidth == 0 || maxHeight == 0 ||
        !CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, sizeof(path)) || stat(path, &st) != 0)
        return NULL;

    findGenerators(&generators);
    type = copyContentType(url, &generators);
    if (type == NULL) {
        freeGenerators(&generators);
        return NULL;
    }
    generator = generatorFor(&generators, type);
    if (generator != NULL)
        image = fitImage(generatorImage(generator, url, type, maxThumbnailSize, options), maxWidth, maxHeight);
    freeGenerators(&generators);

    if (image == NULL && S_ISREG(st.st_mode)) {
        image = fitImage(imageThumbnail(url, type, maxWidth > maxHeight ? maxWidth : maxHeight), maxWidth, maxHeight);
        if (image == NULL)
            image = pdfThumbnail(url, type, maxWidth, maxHeight, scale);
    }
    CFRelease(type);
    return image;
}
