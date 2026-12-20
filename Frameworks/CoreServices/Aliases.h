// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

#ifndef __ALIASES__
#define __ALIASES__

#include <CoreServices/MacMemory.h>
#include <CoreServices/Files.h>

#ifdef __cplusplus
extern "C" {
#endif

/* An alias record (the classic Alias Manager's): where a file was, kept
   to find it again. Its contents are private; it is read here to resolve
   records other systems made. */
typedef struct AliasRecord {
    UInt8 hidden[6];
} AliasRecord;
typedef AliasRecord *AliasPtr;
typedef AliasPtr *AliasHandle;

enum {
    kResolveAliasFileNoUI = 0x00000001,
    kResolveAliasTryFileIDFirst = 0x00000002
};

/* What FSCopyAliasInfo can tell besides names and the path; Minkar
   tells none of it (*whichInfo is 0), so the structure is not given. */
typedef UInt32 FSAliasInfoBitmap;
typedef struct FSAliasInfo FSAliasInfo;

/* A record for target, read back by FSResolveAlias and FSCopyAliasInfo
   (the path on its volume and the volume's mount point). fromFile, for
   a relative alias, is not used. */
OSErr FSNewAlias(const FSRef *fromFile, const FSRef *target, AliasHandle *inAlias);
/* What a record says without looking for its file: the target's and
   its volume's names, and its path. */
OSStatus FSCopyAliasInfo(AliasHandle inAlias, HFSUniStr255 *targetName, HFSUniStr255 *volumeName,
                         CFStringRef *pathString, FSAliasInfoBitmap *whichInfo, FSAliasInfo *info);
OSErr FSResolveAlias(const FSRef *fromFile, AliasHandle alias, FSRef *target, Boolean *wasChanged);
OSErr FSResolveAliasWithMountFlags(const FSRef *fromFile, AliasHandle inAlias, FSRef *target, Boolean *wasChanged, unsigned long mountFlags);
/* An alias file: Minkar's are symbolic links (CoreFoundation's
   kCFURLIsAliasFileKey). When theRef is one it is replaced by its target,
   the end of the chain when resolveAliasChains is true, the next link
   otherwise; wasAliased says whether it was one, targetIsFolder whether
   what theRef names now is a folder. A target that is not there is
   fnfErr. mountFlags is not used: no volume is mounted to find a target.
   (Group cr/cyberduck-skim-swift, 19 Dec 2026.) */
OSErr FSResolveAliasFileWithMountFlags(FSRef *theRef, Boolean resolveAliasChains, Boolean *targetIsFolder,
                                       Boolean *wasAliased, unsigned long mountFlags);
Size GetAliasSize(AliasHandle alias);
OSType GetAliasUserType(AliasHandle alias);

#ifdef __cplusplus
}
#endif

#endif
