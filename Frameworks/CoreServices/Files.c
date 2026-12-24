/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * An FSRef holds a tag, the volume (device) and the file number (inode),
 * and the path it was made from as a hint. Back to a path: the hint while
 * it still names that file, else the volume's file lookup by number.
 */

#include "Files.h"
#include "MacErrors.h"
#include <minkar/stub.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <copyfile.h>
#include <removefile.h>
#include <sys/fsgetpath.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct RefData {
    UInt32 tag;
    UInt32 hintID;
    UInt64 device;
    UInt64 inode;
} RefData;

enum { kRefTag = 0x4d6b5246 }; /* 'MkRF' */

/* Path hints live in a process-wide table: an FSRef only holds the index. */
static char **sHints;
static UInt32 sHintCount;

static UInt32 rememberPath(const char *path) {
    for (UInt32 i = 0; i < sHintCount; i++)
        if (strcmp(sHints[i], path) == 0)
            return i + 1;
    char **grown = realloc(sHints, (sHintCount + 1) * sizeof(char *));
    if (grown == NULL)
        return 0;
    sHints = grown;
    sHints[sHintCount] = strdup(path);
    if (sHints[sHintCount] == NULL)
        return 0;
    return ++sHintCount;
}

static OSStatus errnoStatus(int e) {
    switch (e) {
    case ENOENT: return fnfErr;
    case ENOTDIR: return dirNFErr;
    case EACCES: case EPERM: return permErr;
    case ENAMETOOLONG: return bdNamErr;
    default: return ioErr;
    }
}

OSStatus FSPathMakeRefWithOptions(const UInt8 *path, OptionBits options, FSRef *ref, Boolean *isDirectory) {
    struct stat st;
    char absolute[PATH_MAX];
    RefData data;

    if (path == NULL || ref == NULL)
        return paramErr;
    if (((options & kFSPathMakeRefDoNotFollowLeafSymlink) ? lstat((const char *)path, &st) : stat((const char *)path, &st)) != 0)
        return errnoStatus(errno);
    if (realpath((const char *)path, absolute) == NULL || (options & kFSPathMakeRefDoNotFollowLeafSymlink))
        strlcpy(absolute, (const char *)path, sizeof(absolute));
    memset(ref, 0, sizeof(*ref));
    data.tag = kRefTag;
    data.hintID = rememberPath(absolute);
    data.device = (UInt64)st.st_dev;
    data.inode = (UInt64)st.st_ino;
    memcpy(ref->hidden, &data, sizeof(data));
    if (isDirectory != NULL)
        *isDirectory = S_ISDIR(st.st_mode);
    return noErr;
}

OSStatus FSPathMakeRef(const UInt8 *path, FSRef *ref, Boolean *isDirectory) {
    return FSPathMakeRefWithOptions(path, kFSPathMakeRefDefaultOptions, ref, isDirectory);
}

static Boolean readRef(const FSRef *ref, RefData *data) {
    if (ref == NULL)
        return false;
    memcpy(data, ref->hidden, sizeof(*data));
    return data->tag == kRefTag;
}

Boolean FSIsFSRefValid(const FSRef *ref) {
    RefData data;
    return readRef(ref, &data);
}

/* The path of the file by its number on its volume (fsgetpath). */
static Boolean pathByNumber(const RefData *data, char *out, size_t size) {
    struct statfs *mounts = NULL;
    int count = getmntinfo(&mounts, MNT_NOWAIT);
    for (int i = 0; i < count; i++) {
        struct stat st;
        if (stat(mounts[i].f_mntonname, &st) == 0 && (UInt64)st.st_dev == data->device) {
            fsid_t fsid = mounts[i].f_fsid;
            ssize_t n = fsgetpath(out, size, &fsid, data->inode);
            return n > 0;
        }
    }
    return false;
}

OSStatus FSRefMakePath(const FSRef *ref, UInt8 *path, UInt32 pathBufferSize) {
    RefData data;
    char found[PATH_MAX];
    struct stat st;

    if (path == NULL || pathBufferSize == 0)
        return paramErr;
    if (!readRef(ref, &data))
        return paramErr;
    if (data.hintID > 0 && data.hintID <= sHintCount && lstat(sHints[data.hintID - 1], &st) == 0 &&
        (UInt64)st.st_dev == data.device && (UInt64)st.st_ino == data.inode)
        strlcpy(found, sHints[data.hintID - 1], sizeof(found));
    else if (!pathByNumber(&data, found, sizeof(found)))
        return fnfErr;
    if (strlen(found) + 1 > pathBufferSize)
        return bdNamErr;
    strlcpy((char *)path, found, pathBufferSize);
    return noErr;
}

OSErr FSCompareFSRefs(const FSRef *ref1, const FSRef *ref2) {
    RefData a, b;
    if (!readRef(ref1, &a) || !readRef(ref2, &b))
        return paramErr;
    if (a.device != b.device)
        return diffVolErr;
    return (a.inode == b.inode) ? noErr : errFSRefsDifferent;
}

/*
 * Volume reference numbers: Minkar's own. A caller only passes one back
 * (to FSGetVolumeParms), so it is a number of this process's for each
 * volume (device) it has named, negative as volume reference numbers are:
 * the first volume named is -100, the next -101, and so on.
 */
static UInt64 *sVolumeDevices;
static UInt32 sVolumeCount;

static FSVolumeRefNum volumeRefNumFor(UInt64 device) {
    for (UInt32 i = 0; i < sVolumeCount; i++)
        if (sVolumeDevices[i] == device)
            return (FSVolumeRefNum)(-100 - (SInt32)i);
    if (sVolumeCount >= 0x7f00)
        return 0;
    UInt64 *grown = realloc(sVolumeDevices, (sVolumeCount + 1) * sizeof(UInt64));
    if (grown == NULL)
        return 0;
    sVolumeDevices = grown;
    sVolumeDevices[sVolumeCount] = device;
    return (FSVolumeRefNum)(-100 - (SInt32)sVolumeCount++);
}

/*
 * What FSGetCatalogInfo gives: the volume (kFSCatInfoVolume), the item's
 * name and its parent's reference. Its other information (dates, sizes,
 * permissions, Finder information) and an FSSpec are not given yet: a
 * call that asks for them is a noisy stub and fails as before.
 *
 * MINKAR-INTERFACE-UNSOURCED: the value of kFSCatInfoVolume. The File
 * Manager's documentation lists the catalog information bits (text
 * encoding, node flags, volume, parent directory ID, node ID, ...), one
 * bit each, in that order, so the volume's is the third; that order was
 * not checked against the page in the clean room (no network), and no
 * file of the tree gives the number.
 */
enum { kMinkarFSCatInfoVolume = 0x00000004 };

/*
 * MINKAR-INTERFACE-UNSOURCED: where FSCatalogInfo keeps the volume. Its
 * documentation gives its first members, in order, as nodeFlags (UInt16)
 * and volume (FSVolumeRefNum, SInt16), so the volume is 2 bytes in
 * whether the structure is packed or not; only that member is written.
 */
typedef struct MinkarFSCatalogInfoHead {
    UInt16 nodeFlags;
    FSVolumeRefNum volume;
} MinkarFSCatalogInfoHead;

/* The item's name as HFSUniStr255 holds it: the last part of its path,
 * or the volume's name for a volume's root. */
static Boolean nameOf(const char *path, HFSUniStr255 *out) {
    const char *slash = strrchr(path, '/');
    const char *name = (slash != NULL) ? slash + 1 : path;
    struct statfs fs;
    CFStringRef string;

    if (*name == '\0' && statfs(path, &fs) == 0) {
        const char *mount = strrchr(fs.f_mntonname, '/');
        name = (mount != NULL && mount[1] != '\0') ? mount + 1 : "/";
    }
    string = CFStringCreateWithFileSystemRepresentation(NULL, name);
    if (string == NULL)
        return false;
    CFIndex length = CFStringGetLength(string);
    if (length > 255)
        length = 255;
    CFStringGetCharacters(string, CFRangeMake(0, length), out->unicode);
    out->length = (UInt16)length;
    CFRelease(string);
    return true;
}

OSErr FSGetCatalogInfo(const FSRef *ref, UInt32 whichInfo, void *catalogInfo, void *outName,
    void *fsSpec, FSRef *parentRef) {
    RefData data;
    char path[PATH_MAX];
    OSStatus status;

    if ((whichInfo & ~(UInt32)kMinkarFSCatInfoVolume) != 0 || fsSpec != NULL) {
        MINKAR_STUB();
        return unimpErr;
    }
    if (!readRef(ref, &data))
        return paramErr;
    if ((status = FSRefMakePath(ref, (UInt8 *)path, sizeof(path))) != noErr)
        return (OSErr)status;
    if ((whichInfo & kMinkarFSCatInfoVolume) && catalogInfo != NULL) {
        FSVolumeRefNum volume = volumeRefNumFor(data.device);
        if (volume == 0)
            return memFullErr;
        ((MinkarFSCatalogInfoHead *)catalogInfo)->volume = volume;
    }
    if (outName != NULL && !nameOf(path, (HFSUniStr255 *)outName))
        return bdNamErr;
    if (parentRef != NULL) {
        char parent[PATH_MAX];
        char *slash;

        strlcpy(parent, path, sizeof(parent));
        slash = strrchr(parent, '/');
        if (slash == NULL || strcmp(path, "/") == 0) {
            /* The root has no parent: a reference that names nothing
               (FSIsFSRefValid says no), and the rest is still given. */
            memset(parentRef, 0, sizeof(*parentRef));
            return noErr;
        }
        if (slash == parent)
            slash[1] = '\0';
        else
            *slash = '\0';
        if ((status = FSPathMakeRef((const UInt8 *)parent, parentRef, NULL)) != noErr)
            return (OSErr)status;
    }
    return noErr;
}

/*
 * Minkar: still a noisy stub. What it fills, GetVolParmsInfoBuffer, has
 * no source for its layout here: its documentation gives its members and
 * their order, not their alignment, and the device's name (vMDeviceID),
 * which callers read, lies at another offset in a packed structure. It
 * fails as a call the system does not implement does; callers go on
 * without the volume's parameters.
 */
OSStatus FSGetVolumeParms(SInt16 volume, void *buffer, ByteCount bufferSize) {
	(void)volume; (void)buffer; (void)bufferSize;
	MINKAR_STUB();
	return unimpErr;
}

/* With copyfile(3): data, metadata and extended attributes, folders
   whole, links as links. A copy that fails is removed. */
OSStatus FSCopyObjectSync(const FSRef *source, const FSRef *destDir, CFStringRef destName, FSRef *target, OptionBits options) {
    char from[PATH_MAX], folder[PATH_MAX], name[NAME_MAX * 4 + 1], to[PATH_MAX];
    struct stat st;
    OSStatus status;

    (void)options;
    if (source == NULL || destDir == NULL)
        return paramErr;
    if ((status = FSRefMakePath(source, (UInt8 *)from, sizeof(from))) != noErr ||
        (status = FSRefMakePath(destDir, (UInt8 *)folder, sizeof(folder))) != noErr)
        return status;
    if (stat(folder, &st) != 0)
        return errnoStatus(errno);
    if (!S_ISDIR(st.st_mode))
        return dirNFErr;
    if (destName != NULL) {
        if (!CFStringGetFileSystemRepresentation(destName, name, sizeof(name)) || name[0] == '\0' || strchr(name, '/') != NULL)
            return bdNamErr;
    } else {
        const char *slash = strrchr(from, '/');
        strlcpy(name, slash != NULL && slash[1] != '\0' ? slash + 1 : from, sizeof(name));
    }
    if ((size_t)snprintf(to, sizeof(to), "%s/%s", strcmp(folder, "/") == 0 ? "" : folder, name) >= sizeof(to))
        return bdNamErr;
    if (lstat(to, &st) == 0)
        return dupFNErr;
    if (copyfile(from, to, NULL, COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW) != 0) {
        int e = errno;
        (void)removefile(to, NULL, REMOVEFILE_RECURSIVE);
        return e == ENOSPC ? ioErr : errnoStatus(e);
    }
    if (target != NULL)
        return FSPathMakeRefWithOptions((const UInt8 *)to, kFSPathMakeRefDoNotFollowLeafSymlink, target, NULL);
    return noErr;
}
