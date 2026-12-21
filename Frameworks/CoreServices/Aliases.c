// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

#include <CoreFoundation/CoreFoundation.h>
#include <CoreServices/Aliases.h>
#include <CoreServices/MacErrors.h>
#include <limits.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/mount.h>
#include <unistd.h>
#include <sys/param.h>
#include <sys/stat.h>

/* CoreFoundation's reader of alias records (private). */
extern CFStringRef _CFURLCopyPathFromAliasRecord(CFAllocatorRef allocator, const UInt8 *bytes, CFIndex length);

/* The record's size, from its header (bytes 4-5), within its handle. */
Size GetAliasSize(AliasHandle alias)
{
    const UInt8 *bytes;
    Size handleSize;

    if (alias == NULL || *alias == NULL)
        return 0;
    handleSize = GetHandleSize((Handle)alias);
    bytes = (const UInt8 *)*alias;
    if (handleSize < 8)
        return handleSize;
    Size size = (Size)((bytes[4] << 8) | bytes[5]);
    return (size > 0 && size <= handleSize) ? size : handleSize;
}

OSType GetAliasUserType(AliasHandle alias)
{
    const UInt8 *bytes;

    if (alias == NULL || *alias == NULL || GetHandleSize((Handle)alias) < 4)
        return 0;
    bytes = (const UInt8 *)*alias;
    return ((OSType)bytes[0] << 24) | ((OSType)bytes[1] << 16) | ((OSType)bytes[2] << 8) | bytes[3];
}

/* The file the record points to, by its path: an error when the record
   cannot be read (paramErr) or its file is not there (fnfErr). Nothing is
   mounted (mountFlags), and the record is never updated. */
OSErr FSResolveAliasWithMountFlags(const FSRef *fromFile, AliasHandle inAlias, FSRef *target, Boolean *wasChanged, unsigned long mountFlags)
{
    CFStringRef path;
    char buffer[PATH_MAX];
    OSStatus status;

    (void)fromFile;
    (void)mountFlags;
    if (wasChanged != NULL)
        *wasChanged = false;
    if (inAlias == NULL || *inAlias == NULL || target == NULL)
        return paramErr;
    path = _CFURLCopyPathFromAliasRecord(kCFAllocatorDefault, (const UInt8 *)*inAlias, GetAliasSize(inAlias));
    if (path == NULL)
        return paramErr;
    if (!CFStringGetFileSystemRepresentation(path, buffer, sizeof(buffer))) {
        CFRelease(path);
        return paramErr;
    }
    CFRelease(path);
    status = FSPathMakeRef((const UInt8 *)buffer, target, NULL);
    return (status == noErr) ? noErr : fnfErr;
}

OSErr FSResolveAlias(const FSRef *fromFile, AliasHandle alias, FSRef *target, Boolean *wasChanged)
{
    return FSResolveAliasWithMountFlags(fromFile, alias, target, wasChanged, 0);
}

/* A version 3 record, as _CFURLCopyPathFromAliasRecord reads them: the
   fixed part (58 bytes; only its user type, size and version are set),
   then the target's path on its volume (field 18), the volume's mount
   point (field 19), and the end (-1). */
static void appendField(UInt8 *record, Size *offset, int16_t tag, const char *data, size_t size)
{
    record[*offset] = (UInt8)((uint16_t)tag >> 8);
    record[*offset + 1] = (UInt8)tag;
    record[*offset + 2] = (UInt8)(size >> 8);
    record[*offset + 3] = (UInt8)size;
    if (size > 0)
        memcpy(record + *offset + 4, data, size);
    *offset += 4 + (Size)size + (Size)(size & 1);
}

OSErr FSNewAlias(const FSRef *fromFile, const FSRef *target, AliasHandle *inAlias)
{
    char path[PATH_MAX];
    struct statfs fs;

    (void)fromFile;
    if (inAlias == NULL)
        return paramErr;
    *inAlias = NULL;
    if (target == NULL)
        return paramErr;
    OSStatus status = FSRefMakePath(target, (UInt8 *)path, sizeof(path));
    if (status != noErr)
        return (OSErr)status;
    if (statfs(path, &fs) != 0)
        return fnfErr;
    const char *mount = fs.f_mntonname;
    size_t mountLength = strlen(mount);
    const char *relative = path;
    if (strcmp(mount, "/") == 0)
        relative = path + 1;
    else if (strncmp(path, mount, mountLength) == 0 && (path[mountLength] == '/' || path[mountLength] == '\0'))
        relative = path + mountLength + (path[mountLength] == '/');
    size_t relativeLength = strlen(relative);
    if (relativeLength > 0xFFFF || mountLength > 0xFFFF)
        return bdNamErr;

    Size total = 58 + 4 + (Size)relativeLength + 1 + 4 + (Size)mountLength + 1 + 4;
    if (total > 0xFFFF)
        return bdNamErr;
    Handle handle = NewHandleClear(total);
    if (handle == NULL)
        return memFullErr;
    UInt8 *record = (UInt8 *)*handle;
    Size offset = 58;
    appendField(record, &offset, 18, relative, relativeLength);
    appendField(record, &offset, 19, mount, mountLength);
    appendField(record, &offset, -1, NULL, 0);
    record[4] = (UInt8)(offset >> 8);
    record[5] = (UInt8)offset;
    record[7] = 3;
    SetHandleSize(handle, offset);
    *inAlias = (AliasHandle)handle;
    return noErr;
}

/* A name as UTF-16, cut at 255 units. */
static void setName(HFSUniStr255 *name, CFStringRef string)
{
    CFIndex length = (string != NULL) ? CFStringGetLength(string) : 0;
    if (length > 255)
        length = 255;
    if (length > 0)
        CFStringGetCharacters(string, CFRangeMake(0, length), name->unicode);
    name->length = (UInt16)length;
}

OSStatus FSCopyAliasInfo(AliasHandle inAlias, HFSUniStr255 *targetName, HFSUniStr255 *volumeName,
                         CFStringRef *pathString, FSAliasInfoBitmap *whichInfo, FSAliasInfo *info)
{
    (void)info;
    if (pathString != NULL)
        *pathString = NULL;
    if (whichInfo != NULL)
        *whichInfo = 0;
    if (inAlias == NULL || *inAlias == NULL)
        return paramErr;
    CFStringRef path = _CFURLCopyPathFromAliasRecord(kCFAllocatorDefault, (const UInt8 *)*inAlias, GetAliasSize(inAlias));
    if (path == NULL)
        return paramErr;

    if (targetName != NULL) {
        CFURLRef url = CFURLCreateWithFileSystemPath(kCFAllocatorDefault, path, kCFURLPOSIXPathStyle, false);
        CFStringRef last = (url != NULL) ? CFURLCopyLastPathComponent(url) : NULL;
        setName(targetName, last);
        if (last != NULL)
            CFRelease(last);
        if (url != NULL)
            CFRelease(url);
    }
    if (volumeName != NULL) {
        /* The volume's own name, when it is mounted. */
        char buffer[PATH_MAX];
        struct statfs fs;
        CFStringRef name = NULL;
        volumeName->length = 0;
        if (CFStringGetFileSystemRepresentation(path, buffer, sizeof(buffer)) && statfs(buffer, &fs) == 0) {
            struct attrlist request = { ATTR_BIT_MAP_COUNT, 0, 0, ATTR_VOL_INFO | ATTR_VOL_NAME, 0, 0, 0 };
            struct { u_int32_t length; attrreference_t name; char text[NAME_MAX * 3 + 1]; } __attribute__((packed)) reply;
            if (getattrlist(fs.f_mntonname, &request, &reply, sizeof(reply), 0) == 0)
                name = CFStringCreateWithCString(kCFAllocatorDefault, (const char *)&reply.name + reply.name.attr_dataoffset,
                                                 kCFStringEncodingUTF8);
        }
        setName(volumeName, name);
        if (name != NULL)
            CFRelease(name);
    }
    if (pathString != NULL)
        *pathString = path;
    else
        CFRelease(path);
    return noErr;
}

/* An alias file (Aliases.h): a symbolic link, followed one link at a time
   (resolveAliasChains: until what it names is not one, at most MAXSYMLINKS
   links, as the kernel follows). */
OSErr FSResolveAliasFileWithMountFlags(FSRef *theRef, Boolean resolveAliasChains, Boolean *targetIsFolder,
                                       Boolean *wasAliased, unsigned long mountFlags)
{
    char path[PATH_MAX];
    struct stat st;
    Boolean aliased = false;

    (void)mountFlags;
    if (theRef == NULL || targetIsFolder == NULL || wasAliased == NULL)
        return paramErr;
    *targetIsFolder = false;
    *wasAliased = false;
    if (FSRefMakePath(theRef, (UInt8 *)path, sizeof(path)) != noErr || lstat(path, &st) != 0)
        return fnfErr;
    for (int links = 0; S_ISLNK(st.st_mode); links++) {
        char target[PATH_MAX], next[PATH_MAX];
        ssize_t length;

        if (links >= MAXSYMLINKS || (!resolveAliasChains && aliased))
            break;
        length = readlink(path, target, sizeof(target) - 1);
        if (length < 0)
            return fnfErr;
        target[length] = '\0';
        if (target[0] == '/')
            strlcpy(next, target, sizeof(next));
        else {
            char *slash = strrchr(path, '/');
            if (snprintf(next, sizeof(next), "%.*s/%s", slash != NULL ? (int)(slash - path) : 1,
                         slash != NULL ? path : ".", target) >= (int)sizeof(next))
                return fnfErr;
        }
        if (lstat(next, &st) != 0)
            return fnfErr;      /* the alias's target is not there */
        strlcpy(path, next, sizeof(path));
        aliased = true;
    }
    if (aliased) {
        FSRef target;
        Boolean isDirectory = false;
        if (FSPathMakeRefWithOptions((const UInt8 *)path, kFSPathMakeRefDoNotFollowLeafSymlink, &target,
                                     &isDirectory) != noErr)
            return fnfErr;
        *theRef = target;
    }
    *wasAliased = aliased;
    *targetIsFolder = S_ISDIR(st.st_mode);
    return noErr;
}
