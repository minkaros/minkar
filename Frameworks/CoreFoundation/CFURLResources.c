/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * CFURL resource properties of file URLs, from stat(2):
 * CFURLResourceIsReachable, CFURLCopyResourcePropertyForKey and
 * CFURLCopyResourcePropertiesForKeys, with the file system keys that
 * stat answers. The keys have macOS's values, which are NSURL's.
 * A key that is not supported has no value (true, and NULL), as for a
 * property the resource does not have. Values are not cached.
 */

#include <CoreFoundation/CFURL.h>
#include <CoreFoundation/CFDate.h>
#include <CoreFoundation/CFNumber.h>
#include <CoreFoundation/CFError.h>
#include <CoreFoundation/CFDictionary.h>
#include <CoreFoundation/CFArray.h>

#include <sys/param.h>
#include <sys/stat.h>
#include <sys/mount.h>
#include <sys/attr.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <stdlib.h>

#define KEY(name, value)	const CFStringRef name = CFSTR(value)

KEY(kCFURLNameKey,				"NSURLNameKey");
KEY(kCFURLPathKey,				"_NSURLPathKey");
KEY(kCFURLIsRegularFileKey,			"NSURLIsRegularFileKey");
KEY(kCFURLIsDirectoryKey,			"NSURLIsDirectoryKey");
KEY(kCFURLIsSymbolicLinkKey,			"NSURLIsSymbolicLinkKey");
KEY(kCFURLIsVolumeKey,				"NSURLIsVolumeKey");
KEY(kCFURLIsHiddenKey,				"NSURLIsHiddenKey");
KEY(kCFURLIsReadableKey,			"NSURLIsReadableKey");
KEY(kCFURLIsWritableKey,			"NSURLIsWritableKey");
KEY(kCFURLIsExecutableKey,			"NSURLIsExecutableKey");
KEY(kCFURLIsSystemImmutableKey,			"NSURLIsSystemImmutableKey");
KEY(kCFURLIsUserImmutableKey,			"NSURLIsUserImmutableKey");
KEY(kCFURLCreationDateKey,			"NSURLCreationDateKey");
KEY(kCFURLContentAccessDateKey,			"NSURLContentAccessDateKey");
KEY(kCFURLContentModificationDateKey,		"NSURLContentModificationDateKey");
KEY(kCFURLAttributeModificationDateKey,		"NSURLAttributeModificationDateKey");
KEY(kCFURLLinkCountKey,				"NSURLLinkCountKey");
KEY(kCFURLParentDirectoryURLKey,		"NSURLParentDirectoryURLKey");
KEY(kCFURLFileResourceTypeKey,			"NSURLFileResourceTypeKey");
KEY(kCFURLFileSizeKey,				"NSURLFileSizeKey");
KEY(kCFURLFileAllocatedSizeKey,			"NSURLFileAllocatedSizeKey");
KEY(kCFURLTotalFileSizeKey,			"NSURLTotalFileSizeKey");
KEY(kCFURLTotalFileAllocatedSizeKey,		"NSURLTotalFileAllocatedSizeKey");
KEY(kCFURLLocalizedNameKey,			"NSURLLocalizedNameKey");
KEY(kCFURLIsAliasFileKey,			"NSURLIsAliasFileKey");
KEY(kCFURLVolumeIsLocalKey,			"NSURLVolumeIsLocalKey");
KEY(kCFURLIsPackageKey,				"NSURLIsPackageKey");
KEY(kCFURLIsApplicationKey,			"NSURLIsApplicationKey");
KEY(kCFURLQuarantinePropertiesKey,		"NSURLQuarantinePropertiesKey");
KEY(kCFURLHasHiddenExtensionKey,		"NSURLHasHiddenExtensionKey");
KEY(kCFURLTypeIdentifierKey,		"NSURLTypeIdentifierKey");
KEY(kCFURLLocalizedTypeDescriptionKey,	"NSURLLocalizedTypeDescriptionKey");
KEY(kCFURLVolumeURLKey,				"NSURLVolumeURLKey");
KEY(kCFURLVolumeTotalCapacityKey,		"NSURLVolumeTotalCapacityKey");
KEY(kCFURLVolumeAvailableCapacityKey,		"NSURLVolumeAvailableCapacityKey");
KEY(kCFURLVolumeSupportsCaseSensitiveNamesKey,	"NSURLVolumeSupportsCaseSensitiveNamesKey");
/* The same strings as Foundation's NSURL keys (NSURLResources.m), as the
   keys above (VSCodium imports these, 19 Dec 2026). */
KEY(kCFURLVolumeNameKey,			"NSURLVolumeNameKey");
KEY(kCFURLVolumeIsBrowsableKey,			"NSURLVolumeIsBrowsableKey");
KEY(kCFURLVolumeIsEjectableKey,			"NSURLVolumeIsEjectableKey");
KEY(kCFURLVolumeIsRemovableKey,			"NSURLVolumeIsRemovableKey");
KEY(kCFURLVolumeIsInternalKey,			"NSURLVolumeIsInternalKey");
KEY(kCFURLVolumeAvailableCapacityForImportantUsageKey, "NSURLVolumeAvailableCapacityForImportantUsageKey");
/*
 * NSURL's key for the resource's type as a UTType (API 21; iTerm2 reads
 * it). Defined here, where the reference platform's NSURL keys live; not
 * declared in a CF header, as it is an NSURL key. Its string is its own
 * name, with no source: MINKAR-INTERFACE-UNSOURCED-WAITING (Docs/Licensing.md).
 * Foundation's NSURL does not know it yet; CFURLCopyResourcePropertyForKey
 * answers it (copyContentType).
 * Searched for in group cr/unsourced-9 (20 Dec 2026) without a source; not
 * searched again (Docs/Licensing.md).
 */
KEY(NSURLContentTypeKey,			"NSURLContentTypeKey");

KEY(kCFURLFileResourceTypeNamedPipe,		"NSFileTypeNamedPipe");
KEY(kCFURLFileResourceTypeCharacterSpecial,	"NSFileTypeCharacterSpecial");
KEY(kCFURLFileResourceTypeDirectory,		"NSFileTypeDirectory");
KEY(kCFURLFileResourceTypeBlockSpecial,		"NSFileTypeBlockSpecial");
KEY(kCFURLFileResourceTypeRegular,		"NSFileTypeRegular");
KEY(kCFURLFileResourceTypeSymbolicLink,		"NSFileTypeSymbolicLink");
KEY(kCFURLFileResourceTypeSocket,		"NSFileTypeSocket");
KEY(kCFURLFileResourceTypeUnknown,		"NSFileTypeUnknown");

/* The URL's path, if it is a file URL. */
static Boolean
copyPath(CFURLRef url, char *path, size_t size, CFErrorRef *error)
{
    CFStringRef scheme = CFURLCopyScheme(url);
    Boolean isFile = scheme != NULL &&
        CFStringCompare(scheme, CFSTR("file"), kCFCompareCaseInsensitive) == kCFCompareEqualTo;

    if (scheme != NULL)
        CFRelease(scheme);
    if (isFile && CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, (CFIndex)size))
        return true;
    if (error != NULL)
        *error = CFErrorCreate(kCFAllocatorDefault, kCFErrorDomainCocoa,
            isFile ? 4 /* NSFileNoSuchFileError */ : 262 /* NSFileReadUnsupportedSchemeError */, NULL);
    return false;
}

static void
setErrno(CFErrorRef *error, int err)
{
    if (error != NULL)
        *error = CFErrorCreate(kCFAllocatorDefault, kCFErrorDomainPOSIX, err, NULL);
}

static CFDateRef
createDate(struct timespec ts)
{
    return CFDateCreate(kCFAllocatorDefault,
        (CFAbsoluteTime)ts.tv_sec - kCFAbsoluteTimeIntervalSince1970 + ts.tv_nsec / 1.0e9);
}

static CFNumberRef
createNumber(long long value)
{
    return CFNumberCreate(kCFAllocatorDefault, kCFNumberLongLongType, &value);
}

static CFStringRef
resourceType(mode_t mode)
{
    switch (mode & S_IFMT) {
    case S_IFIFO:	return kCFURLFileResourceTypeNamedPipe;
    case S_IFCHR:	return kCFURLFileResourceTypeCharacterSpecial;
    case S_IFDIR:	return kCFURLFileResourceTypeDirectory;
    case S_IFBLK:	return kCFURLFileResourceTypeBlockSpecial;
    case S_IFREG:	return kCFURLFileResourceTypeRegular;
    case S_IFLNK:	return kCFURLFileResourceTypeSymbolicLink;
    case S_IFSOCK:	return kCFURLFileResourceTypeSocket;
    default:		return kCFURLFileResourceTypeUnknown;
    }
}

/* The volume's name: the file system's own (getattrlist), else the last
   component of its mount point; the root file system without a name is
   "Minkar". As Foundation's NSURL answers it (NSURLResources.m). */
static CFStringRef
copyVolumeName(const char *mountPoint)
{
    struct attrlist list;
    struct {
        uint32_t length;
        attrreference_t name;
        char space[MAXPATHLEN + 1];
    } __attribute__((aligned(4), packed)) buffer;
    const char *slash;

    memset(&list, 0, sizeof(list));
    list.bitmapcount = ATTR_BIT_MAP_COUNT;
    list.volattr = ATTR_VOL_INFO | ATTR_VOL_NAME;
    if (getattrlist(mountPoint, &list, &buffer, sizeof(buffer), 0) == 0 && buffer.name.attr_length > 1)
        return CFStringCreateWithCString(kCFAllocatorDefault,
            (const char *)&buffer.name + buffer.name.attr_dataoffset, kCFStringEncodingUTF8);
    if (strcmp(mountPoint, "/") == 0)
        return CFStringCreateWithCString(kCFAllocatorDefault, "Minkar", kCFStringEncodingUTF8);
    slash = strrchr(mountPoint, '/');
    return CFStringCreateWithFileSystemRepresentation(kCFAllocatorDefault, slash != NULL ? slash + 1 : mountPoint);
}

/* The value of key for the file at path (lstat'ed as st), retained; NULL if none. */
static CFTypeRef
copyValue(CFURLRef url, const char *path, const struct stat *st, CFStringRef key)
{
    if (CFEqual(key, kCFURLNameKey))
        return CFURLCopyLastPathComponent(url);
    /* The name shown: without the extension of a package or application. */
    if (CFEqual(key, kCFURLLocalizedNameKey)) {
        CFStringRef name = CFURLCopyLastPathComponent(url);
        CFURLRef bare;

        if (name == NULL || !S_ISDIR(st->st_mode) ||
            !(CFStringHasSuffix(name, CFSTR(".app")) || CFStringHasSuffix(name, CFSTR(".bundle"))))
            return name;
        CFRelease(name);
        bare = CFURLCreateCopyDeletingPathExtension(kCFAllocatorDefault, url);
        name = (bare != NULL) ? CFURLCopyLastPathComponent(bare) : NULL;
        if (bare != NULL)
            CFRelease(bare);
        return name;
    }
    /* Minkar's aliases are symbolic links. */
    if (CFEqual(key, kCFURLIsAliasFileKey))
        return CFRetain(S_ISLNK(st->st_mode) ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLVolumeIsLocalKey)) {
        struct statfs fs;

        if (statfs(path, &fs) != 0)
            return NULL;
        return CFRetain((fs.f_flags & MNT_LOCAL) ? kCFBooleanTrue : kCFBooleanFalse);
    }
    /* The volume the file is on, from statfs and pathconf. */
    if (CFEqual(key, kCFURLVolumeURLKey) || CFEqual(key, kCFURLVolumeTotalCapacityKey) ||
        CFEqual(key, kCFURLVolumeAvailableCapacityKey) || CFEqual(key, kCFURLVolumeSupportsCaseSensitiveNamesKey) ||
        CFEqual(key, kCFURLVolumeNameKey) || CFEqual(key, kCFURLVolumeIsBrowsableKey) ||
        CFEqual(key, kCFURLVolumeIsEjectableKey) || CFEqual(key, kCFURLVolumeIsRemovableKey) ||
        CFEqual(key, kCFURLVolumeIsInternalKey) || CFEqual(key, kCFURLVolumeAvailableCapacityForImportantUsageKey)) {
        struct statfs fs;

        if (statfs(path, &fs) != 0)
            return NULL;
        if (CFEqual(key, kCFURLVolumeURLKey))
            return CFURLCreateFromFileSystemRepresentation(kCFAllocatorDefault, (const UInt8 *)fs.f_mntonname,
                (CFIndex)strlen(fs.f_mntonname), true);
        if (CFEqual(key, kCFURLVolumeTotalCapacityKey))
            return createNumber((long long)fs.f_blocks * (long long)fs.f_bsize);
        if (CFEqual(key, kCFURLVolumeAvailableCapacityKey) ||
            CFEqual(key, kCFURLVolumeAvailableCapacityForImportantUsageKey))
            return createNumber((long long)fs.f_bavail * (long long)fs.f_bsize);
        if (CFEqual(key, kCFURLVolumeNameKey))
            return copyVolumeName(fs.f_mntonname);
        /* The mount's flags, as Foundation's NSURL reads them. */
        if (CFEqual(key, kCFURLVolumeIsRemovableKey) || CFEqual(key, kCFURLVolumeIsEjectableKey))
            return CFRetain((fs.f_flags & MNT_REMOVABLE) ? kCFBooleanTrue : kCFBooleanFalse);
        if (CFEqual(key, kCFURLVolumeIsInternalKey))
            return CFRetain((fs.f_flags & MNT_LOCAL) && !(fs.f_flags & MNT_REMOVABLE) ? kCFBooleanTrue : kCFBooleanFalse);
        if (CFEqual(key, kCFURLVolumeIsBrowsableKey))
            return CFRetain((fs.f_flags & MNT_DONTBROWSE) ? kCFBooleanFalse : kCFBooleanTrue);
        return CFRetain(pathconf(fs.f_mntonname, _PC_CASE_SENSITIVE) == 1 ? kCFBooleanTrue : kCFBooleanFalse);
    }
    if (CFEqual(key, kCFURLPathKey))
        return CFStringCreateWithFileSystemRepresentation(kCFAllocatorDefault, path);
    if (CFEqual(key, kCFURLIsRegularFileKey))
        return CFRetain(S_ISREG(st->st_mode) ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsDirectoryKey))
        return CFRetain(S_ISDIR(st->st_mode) ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsSymbolicLinkKey))
        return CFRetain(S_ISLNK(st->st_mode) ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsVolumeKey)) {
        struct stat parent;
        char up[PATH_MAX];

        snprintf(up, sizeof(up), "%s/..", path);
        return CFRetain(S_ISDIR(st->st_mode) && stat(up, &parent) == 0 &&
            (parent.st_dev != st->st_dev || parent.st_ino == st->st_ino) ?
            kCFBooleanTrue : kCFBooleanFalse);
    }
    if (CFEqual(key, kCFURLIsHiddenKey)) {
        CFStringRef name = CFURLCopyLastPathComponent(url);
        Boolean hidden = (st->st_flags & UF_HIDDEN) != 0 ||
            (name != NULL && CFStringHasPrefix(name, CFSTR(".")));

        if (name != NULL)
            CFRelease(name);
        return CFRetain(hidden ? kCFBooleanTrue : kCFBooleanFalse);
    }
    if (CFEqual(key, kCFURLIsReadableKey))
        return CFRetain(access(path, R_OK) == 0 ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsWritableKey))
        return CFRetain(access(path, W_OK) == 0 ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsExecutableKey))
        return CFRetain(access(path, X_OK) == 0 ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsSystemImmutableKey))
        return CFRetain((st->st_flags & SF_IMMUTABLE) ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLIsUserImmutableKey))
        return CFRetain((st->st_flags & UF_IMMUTABLE) ? kCFBooleanTrue : kCFBooleanFalse);
    if (CFEqual(key, kCFURLCreationDateKey))
        return createDate(st->st_birthtimespec);
    if (CFEqual(key, kCFURLContentAccessDateKey))
        return createDate(st->st_atimespec);
    if (CFEqual(key, kCFURLContentModificationDateKey))
        return createDate(st->st_mtimespec);
    if (CFEqual(key, kCFURLAttributeModificationDateKey))
        return createDate(st->st_ctimespec);
    if (CFEqual(key, kCFURLLinkCountKey))
        return createNumber(st->st_nlink);
    if (CFEqual(key, kCFURLParentDirectoryURLKey))
        return CFURLCreateCopyDeletingLastPathComponent(kCFAllocatorDefault, url);
    if (CFEqual(key, kCFURLFileResourceTypeKey))
        return CFRetain(resourceType(st->st_mode));
    /* Sizes are only for regular files, as on macOS. */
    if (CFEqual(key, kCFURLFileSizeKey) || CFEqual(key, kCFURLTotalFileSizeKey))
        return S_ISREG(st->st_mode) ? createNumber(st->st_size) : NULL;
    if (CFEqual(key, kCFURLFileAllocatedSizeKey) || CFEqual(key, kCFURLTotalFileAllocatedSizeKey))
        return S_ISREG(st->st_mode) ? createNumber((long long)st->st_blocks * 512) : NULL;
    return NULL;
}

/*
 * What CF does not read itself (packages, applications, quarantine, tags,
 * types, ...) NSURL reads: a CF URL is an NSURL. NULL when Foundation is
 * not loaded or it has no value.
 */
#include <objc/runtime.h>
#include <objc/message.h>

static CFTypeRef
copyFromFoundation(CFURLRef url, CFStringRef key)
{
    id value = NULL;
    SEL sel = sel_registerName("getResourceValue:forKey:error:");

    if (objc_getClass("NSURL") == NULL)
        return NULL;
    if (!((signed char (*)(id, SEL, id *, id, id *))objc_msgSend)((id)url, sel, &value, (id)key, NULL) ||
        value == NULL)
        return NULL;
    return CFRetain((CFTypeRef)value);
}

/* NSURLContentTypeKey: the UTType of the resource's type identifier;
   NULL when UniformTypeIdentifiers is not loaded or there is no type. */
static CFTypeRef
copyContentType(CFURLRef url)
{
    Class cls = (Class)objc_getClass("UTType");
    CFTypeRef identifier;
    id type;

    if (cls == NULL || (identifier = copyFromFoundation(url, kCFURLTypeIdentifierKey)) == NULL)
        return NULL;
    type = ((id (*)(id, SEL, id))objc_msgSend)((id)cls, sel_registerName("typeWithIdentifier:"), (id)identifier);
    CFRelease(identifier);
    return type != NULL ? CFRetain((CFTypeRef)type) : NULL;
}

/* What copyValue does not answer. */
static CFTypeRef
copyOther(CFURLRef url, CFStringRef key)
{
    if (CFEqual(key, NSURLContentTypeKey))
        return copyContentType(url);
    return copyFromFoundation(url, key);
}

Boolean
CFURLSetResourcePropertyForKey(CFURLRef url, CFStringRef key, CFTypeRef propertyValue, CFErrorRef *error)
{
    id err = NULL;
    signed char ok;

    if (error != NULL)
        *error = NULL;
    if (objc_getClass("NSURL") == NULL) {
        if (error != NULL)
            *error = CFErrorCreate(kCFAllocatorDefault, kCFErrorDomainCocoa, 512 /* NSFileWriteUnknownError */, NULL);
        return false;
    }
    ok = ((signed char (*)(id, SEL, id, id, id *))objc_msgSend)((id)url,
        sel_registerName("setResourceValue:forKey:error:"), (id)propertyValue, (id)key, &err);
    if (!ok && error != NULL && err != NULL)
        *error = (CFErrorRef)CFRetain((CFTypeRef)err);
    return ok != 0;
}

Boolean
CFURLSetResourcePropertiesForKeys(CFURLRef url, CFDictionaryRef keyedPropertyValues, CFErrorRef *error)
{
    CFIndex count = keyedPropertyValues != NULL ? CFDictionaryGetCount(keyedPropertyValues) : 0;
    const void **keys, **values;
    Boolean ok = true;

    if (error != NULL)
        *error = NULL;
    if (count == 0)
        return true;
    keys = malloc(2 * count * sizeof(void *));
    if (keys == NULL)
        return false;
    values = keys + count;
    CFDictionaryGetKeysAndValues(keyedPropertyValues, keys, values);
    for (CFIndex i = 0; i < count && ok; i++)
        ok = CFURLSetResourcePropertyForKey(url, keys[i], values[i], error);
    free(keys);
    return ok;
}

/*
 * File system references are CoreServices' (FSPathMakeRef, FSRefMakePath),
 * which links CoreFoundation: they are looked up when called.
 */
#include <dlfcn.h>

static void *
coreServicesSymbol(const char *name)
{
    void *symbol = dlsym(RTLD_DEFAULT, name);

    if (symbol == NULL) {
        void *handle = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_LAZY);

        if (handle != NULL)
            symbol = dlsym(handle, name);
    }
    return symbol;
}

struct FSRef;

Boolean
CFURLGetFSRef(CFURLRef url, struct FSRef *fsRef)
{
    int (*makeRef)(const UInt8 *, struct FSRef *, Boolean *) = coreServicesSymbol("FSPathMakeRef");
    char path[PATH_MAX];

    if (url == NULL || fsRef == NULL || makeRef == NULL ||
        !CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, sizeof(path)))
        return false;
    return makeRef((const UInt8 *)path, fsRef, NULL) == 0;
}

CFURLRef
CFURLCreateFromFSRef(CFAllocatorRef allocator, const struct FSRef *fsRef)
{
    int (*makePath)(const struct FSRef *, UInt8 *, UInt32) = coreServicesSymbol("FSRefMakePath");
    char path[PATH_MAX];
    struct stat st;

    if (fsRef == NULL || makePath == NULL || makePath(fsRef, (UInt8 *)path, sizeof(path)) != 0)
        return NULL;
    return CFURLCreateFromFileSystemRepresentation(allocator, (const UInt8 *)path, strlen(path),
        stat(path, &st) == 0 && S_ISDIR(st.st_mode));
}

Boolean
CFURLResourceIsReachable(CFURLRef url, CFErrorRef *error)
{
    char path[PATH_MAX];
    struct stat st;

    if (error != NULL)
        *error = NULL;
    if (!copyPath(url, path, sizeof(path), error))
        return false;
    if (lstat(path, &st) != 0) {
        setErrno(error, errno);
        return false;
    }
    return true;
}

Boolean
CFURLCopyResourcePropertyForKey(CFURLRef url, CFStringRef key, void *propertyValueTypeRefPtr,
    CFErrorRef *error)
{
    char path[PATH_MAX];
    struct stat st;

    if (error != NULL)
        *error = NULL;
    if (propertyValueTypeRefPtr != NULL)
        *(CFTypeRef *)propertyValueTypeRefPtr = NULL;
    if (!copyPath(url, path, sizeof(path), error))
        return false;
    if (lstat(path, &st) != 0) {
        setErrno(error, errno);
        return false;
    }
    if (propertyValueTypeRefPtr != NULL) {
        CFTypeRef value = copyValue(url, path, &st, key);

        if (value == NULL)
            value = copyOther(url, key);
        *(CFTypeRef *)propertyValueTypeRefPtr = value;
    }
    return true;
}

CFDictionaryRef
CFURLCopyResourcePropertiesForKeys(CFURLRef url, CFArrayRef keys, CFErrorRef *error)
{
    char path[PATH_MAX];
    struct stat st;
    CFMutableDictionaryRef dict;

    if (error != NULL)
        *error = NULL;
    if (!copyPath(url, path, sizeof(path), error))
        return NULL;
    if (lstat(path, &st) != 0) {
        setErrno(error, errno);
        return NULL;
    }
    dict = CFDictionaryCreateMutable(kCFAllocatorDefault, 0,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    for (CFIndex i = 0, n = keys != NULL ? CFArrayGetCount(keys) : 0; i < n; i++) {
        CFStringRef key = CFArrayGetValueAtIndex(keys, i);
        CFTypeRef value = copyValue(url, path, &st, key);

        if (value == NULL)
            value = copyOther(url, key);
        if (value != NULL) {
            CFDictionarySetValue(dict, key, value);
            CFRelease(value);
        }
    }
    return dict;
}

/*
 * Bookmarks are NSURL's (a CF URL is an NSURL), made and resolved by
 * Foundation; an alias file is a symbolic link.
 */
#include <objc/runtime.h>
#include <objc/message.h>

CFDataRef
CFURLCreateBookmarkData(CFAllocatorRef allocator, CFURLRef url, CFURLBookmarkCreationOptions options,
    CFArrayRef resourcePropertiesToInclude, CFURLRef relativeToURL, CFErrorRef *error)
{
    id data = ((id (*)(id, SEL, unsigned long, id, id, id *))objc_msgSend)((id)url,
        sel_registerName("bookmarkDataWithOptions:includingResourceValuesForKeys:relativeToURL:error:"),
        (unsigned long)options, (id)resourcePropertiesToInclude, (id)relativeToURL, (id *)error);

    if (data != NULL)
        CFRetain((CFTypeRef)data);
    if (error != NULL && *error != NULL)
        CFRetain(*error);
    return (CFDataRef)data;
}

CFURLRef
CFURLCreateByResolvingBookmarkData(CFAllocatorRef allocator, CFDataRef bookmark, CFURLBookmarkResolutionOptions options,
    CFURLRef relativeToURL, CFArrayRef resourcePropertiesToInclude, Boolean *isStale, CFErrorRef *error)
{
    signed char stale = 0;
    id url = ((id (*)(id, SEL, id, unsigned long, id, signed char *, id *))objc_msgSend)((id)objc_getClass("NSURL"),
        sel_registerName("URLByResolvingBookmarkData:options:relativeToURL:bookmarkDataIsStale:error:"),
        (id)bookmark, (unsigned long)options, (id)relativeToURL, &stale, (id *)error);

    if (isStale != NULL)
        *isStale = stale != 0;
    if (url != NULL)
        CFRetain((CFTypeRef)url);
    if (error != NULL && *error != NULL)
        CFRetain(*error);
    return (CFURLRef)url;
}

/* The bookmark of the alias (symbolic link) at fileURL: its target's. */
CFDataRef
CFURLCreateBookmarkDataFromFile(CFAllocatorRef allocator, CFURLRef fileURL, CFErrorRef *errorRef)
{
    char path[PATH_MAX], target[PATH_MAX];
    ssize_t length;
    CFURLRef targetURL, base;
    CFDataRef result;

    if (errorRef != NULL)
        *errorRef = NULL;
    if (!copyPath(fileURL, path, sizeof(path), errorRef))
        return NULL;
    length = readlink(path, target, sizeof(target) - 1);
    if (length < 0) {
        setErrno(errorRef, errno);
        return NULL;
    }
    target[length] = '\0';
    base = CFURLCreateCopyDeletingLastPathComponent(kCFAllocatorDefault, fileURL);
    targetURL = CFURLCreateFromFileSystemRepresentationRelativeToBase(kCFAllocatorDefault, (const UInt8 *)target,
        length, false, base);
    if (base != NULL)
        CFRelease(base);
    if (targetURL == NULL)
        return NULL;
    result = CFURLCreateBookmarkData(allocator, targetURL, 0, NULL, NULL, errorRef);
    CFRelease(targetURL);
    return result;
}

/* Minkar: the file an alias record (from the classic Alias Manager)
   points to, as an absolute path: its extra fields hold the target's path
   on its volume (field 18) and the volume's mount point (field 19); the
   older colon-separated path (field 2) when they are not there. Returns
   NULL when the record cannot be read. The record's fixed part is 150
   bytes in version 2 and 58 in version 3. */
CF_EXPORT CFStringRef
_CFURLCopyPathFromAliasRecord(CFAllocatorRef allocator, const UInt8 *bytes, CFIndex length)
{
    CFStringRef relative = NULL, mount = NULL, colonPath = NULL, result = NULL;
    CFIndex offset;
    uint16_t version;

    if (bytes == NULL || length < 8)
        return NULL;
    version = (uint16_t)((bytes[6] << 8) | bytes[7]);
    if (version == 2)
        offset = 150;
    else if (version == 3)
        offset = 58;
    else
        return NULL;
    while (offset + 4 <= length) {
        int16_t tag = (int16_t)((bytes[offset] << 8) | bytes[offset + 1]);
        uint16_t size = (uint16_t)((bytes[offset + 2] << 8) | bytes[offset + 3]);
        const UInt8 *data = bytes + offset + 4;

        if (tag == -1 || offset + 4 + size > length)
            break;
        if (tag == 18 && relative == NULL)
            relative = CFStringCreateWithBytes(allocator, data, size, kCFStringEncodingUTF8, false);
        else if (tag == 19 && mount == NULL)
            mount = CFStringCreateWithBytes(allocator, data, size, kCFStringEncodingUTF8, false);
        else if (tag == 2 && colonPath == NULL)
            colonPath = CFStringCreateWithBytes(allocator, data, size, kCFStringEncodingUTF8, false);
        offset += 4 + size + (size & 1);
    }
    if (relative != NULL) {
        Boolean slash = (mount != NULL && CFStringHasSuffix(mount, CFSTR("/")));
        result = CFStringCreateWithFormat(allocator, NULL, CFSTR("%@%s%@"), (mount != NULL) ? mount : CFSTR("/"),
            (mount == NULL || slash) ? "" : "/", relative);
    } else if (colonPath != NULL) {
        /* "Volume:dir:file" (or "/:dir:file" for the root volume): the
           root volume's path with slashes. */
        CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(allocator, colonPath, CFSTR(":"));
        if (parts != NULL && CFArrayGetCount(parts) > 1) {
            CFMutableStringRef path = CFStringCreateMutable(allocator, 0);
            for (CFIndex i = 1; i < CFArrayGetCount(parts); i++) {
                CFStringAppend(path, CFSTR("/"));
                CFStringAppend(path, (CFStringRef)CFArrayGetValueAtIndex(parts, i));
            }
            result = path;
        }
        if (parts != NULL)
            CFRelease(parts);
    }
    if (relative != NULL)
        CFRelease(relative);
    if (mount != NULL)
        CFRelease(mount);
    if (colonPath != NULL)
        CFRelease(colonPath);
    return result;
}

/* A bookmark to what an alias record points to. */
CFDataRef
CFURLCreateBookmarkDataFromAliasRecord(CFAllocatorRef allocatorRef, CFDataRef aliasRecordDataRef)
{
    CFStringRef path;
    CFURLRef url;
    CFDataRef result;

    if (aliasRecordDataRef == NULL)
        return NULL;
    path = _CFURLCopyPathFromAliasRecord(kCFAllocatorDefault, CFDataGetBytePtr(aliasRecordDataRef),
        CFDataGetLength(aliasRecordDataRef));
    if (path == NULL)
        return NULL;
    url = CFURLCreateWithFileSystemPath(kCFAllocatorDefault, path, kCFURLPOSIXPathStyle, false);
    CFRelease(path);
    if (url == NULL)
        return NULL;
    result = CFURLCreateBookmarkData(allocatorRef, url, 0, NULL, NULL, NULL);
    CFRelease(url);
    return result;
}

/* An alias file: a symbolic link to the bookmark's target. */
Boolean
CFURLWriteBookmarkDataToFile(CFDataRef bookmarkRef, CFURLRef fileURL, CFURLBookmarkFileCreationOptions options, CFErrorRef *errorRef)
{
    char path[PATH_MAX], target[PATH_MAX];
    CFURLRef targetURL;
    Boolean ok;

    if (errorRef != NULL)
        *errorRef = NULL;
    targetURL = CFURLCreateByResolvingBookmarkData(kCFAllocatorDefault, bookmarkRef, 0, NULL, NULL, NULL, errorRef);
    if (targetURL == NULL)
        return false;
    ok = copyPath(fileURL, path, sizeof(path), errorRef) && copyPath(targetURL, target, sizeof(target), errorRef);
    CFRelease(targetURL);
    if (!ok)
        return false;
    unlink(path);
    if (symlink(target, path) != 0) {
        setErrno(errorRef, errno);
        return false;
    }
    return true;
}
