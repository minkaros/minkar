/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "AMExpander.h"
#include <stdint.h>
#include <stdio.h>

/* liblzma's public API (xz's lzma/base.h and container.h): the system has
 * the library but its SDK no header, so the four calls used here are
 * declared as xz documents them. */
typedef struct {
    const uint8_t *next_in;
    size_t avail_in;
    uint64_t total_in;
    uint8_t *next_out;
    size_t avail_out;
    uint64_t total_out;
    const void *allocator;
    void *internal;
    void *reserved_ptr1, *reserved_ptr2, *reserved_ptr3, *reserved_ptr4;
    uint64_t seek_pos, reserved_int2;
    size_t reserved_int3, reserved_int4;
    int reserved_enum1, reserved_enum2;
} am_lzma_stream;
extern int lzma_stream_decoder(am_lzma_stream *strm, uint64_t memlimit, uint32_t flags);
extern int lzma_code(am_lzma_stream *strm, int action);
extern void lzma_end(am_lzma_stream *strm);
enum { AM_LZMA_OK = 0, AM_LZMA_STREAM_END = 1, AM_LZMA_RUN = 0, AM_LZMA_FINISH = 3, AM_LZMA_CONCATENATED = 0x08 };

static NSError *failure(NSString *message)
{
    return [NSError errorWithDomain:@"org.minkar.ArchiveManager" code:1
        userInfo:@{ NSLocalizedDescriptionKey: message }];
}

/* The archive's kind and its name without its archive extensions. */
static NSString *kindOf(NSString *name, NSString **base)
{
    NSString *lower = [name lowercaseString];
    NSArray *kinds = @[ @[ @".tar.gz", @"tar" ], @[ @".tar.bz2", @"tar" ], @[ @".tar.xz", @"tar" ],
        @[ @".tgz", @"tar" ], @[ @".tbz", @"tar" ], @[ @".tbz2", @"tar" ], @[ @".txz", @"tar" ],
        @[ @".tar", @"tar" ], @[ @".zip", @"zip" ], @[ @".gz", @"gz" ], @[ @".bz2", @"bz2" ], @[ @".xz", @"xz" ] ];

    for (NSArray *k in kinds)
        if ([lower hasSuffix:k[0]] && [lower length] > [k[0] length]) {
            if (base != NULL)
                *base = [name substringToIndex:[name length] - [k[0] length]];
            return k[1];
        }
    return nil;
}

static BOOL run(NSString *tool, NSArray *arguments, NSString *output, NSString *directory)
{
    NSTask *task = [NSTask new];

    [task setLaunchPath:tool];
    [task setArguments:arguments];
    if (directory != nil)
        [task setCurrentDirectoryPath:directory];
    if (output != nil) {
        [[NSFileManager defaultManager] createFileAtPath:output contents:nil attributes:nil];
        NSFileHandle *out = [NSFileHandle fileHandleForWritingAtPath:output];
        if (out == nil)
            return NO;
        [task setStandardOutput:out];
    }
    [task setStandardError:[NSFileHandle fileHandleWithNullDevice]];
    @try {
        [task launch];
    } @catch (NSException *e) {
        return NO;
    }
    [task waitUntilExit];
    return [task terminationStatus] == 0;
}

/* An .xz file through liblzma, a megabyte at a time. */
static BOOL unxz(NSString *from, NSString *to)
{
    FILE *in = fopen([from fileSystemRepresentation], "rb");
    FILE *out = in != NULL ? fopen([to fileSystemRepresentation], "wb") : NULL;
    am_lzma_stream strm;
    uint8_t *inbuf = malloc(1 << 20), *outbuf = malloc(1 << 20);
    BOOL ok = NO;
    int ret = -1;

    memset(&strm, 0, sizeof(strm));
    if (in == NULL || out == NULL || inbuf == NULL || outbuf == NULL ||
        lzma_stream_decoder(&strm, UINT64_MAX, AM_LZMA_CONCATENATED) != AM_LZMA_OK)
        goto done;
    strm.next_out = outbuf;
    strm.avail_out = 1 << 20;
    for (;;) {
        int action = AM_LZMA_RUN;
        if (strm.avail_in == 0) {
            strm.next_in = inbuf;
            strm.avail_in = fread(inbuf, 1, 1 << 20, in);
            if (feof(in))
                action = AM_LZMA_FINISH;
        }
        ret = lzma_code(&strm, action);
        if (strm.avail_out == 0 || ret == AM_LZMA_STREAM_END) {
            size_t n = (1 << 20) - strm.avail_out;
            if (fwrite(outbuf, 1, n, out) != n)
                break;
            strm.next_out = outbuf;
            strm.avail_out = 1 << 20;
        }
        if (ret == AM_LZMA_STREAM_END) {
            ok = YES;
            break;
        }
        if (ret != AM_LZMA_OK)
            break;
    }
    lzma_end(&strm);
done:
    if (in != NULL)
        fclose(in);
    if (out != NULL && fclose(out) != 0)
        ok = NO;
    free(inbuf);
    free(outbuf);
    return ok;
}

@implementation AMExpander

+ (BOOL)canExpand:(NSURL *)archive
{
    return kindOf([archive lastPathComponent], NULL) != nil;
}

+ (NSURL *)freeURLIn:(NSURL *)folder named:(NSString *)name
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *url = [folder URLByAppendingPathComponent:name];
    NSString *stem = [name stringByDeletingPathExtension], *ext = [name pathExtension];

    if ([name hasPrefix:@"."] || [stem length] == 0) {
        stem = name;
        ext = @"";
    }
    for (int n = 2; [fm fileExistsAtPath:[url path]] && n < 10000; n++) {
        NSString *numbered = [NSString stringWithFormat:@"%@ %d", stem, n];
        url = [folder URLByAppendingPathComponent:[ext length] ? [numbered stringByAppendingPathExtension:ext] : numbered];
    }
    return url;
}

+ (NSURL *)expand:(NSURL *)archive error:(NSError **)error
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *name = [archive lastPathComponent], *base = nil;
    NSString *kind = kindOf(name, &base);
    NSURL *folder = [archive URLByDeletingLastPathComponent];
    NSString *path = [archive path];

    if (kind == nil) {
        if (error != NULL)
            *error = failure([NSString stringWithFormat:NSLocalizedString(@"“%@” is not an archive Archive Manager can expand.", nil), name]);
        return nil;
    }
    /* Its scratch folder beside it: the same volume, moves are renames. */
    NSURL *scratch = [folder URLByAppendingPathComponent:
        [NSString stringWithFormat:@".%@-%d-expanding", base, getpid()]];
    if (![fm createDirectoryAtURL:scratch withIntermediateDirectories:NO attributes:nil error:error])
        return nil;

    BOOL ok;
    NSString *single = [[scratch path] stringByAppendingPathComponent:base];
    if ([kind isEqual:@"zip"])
        ok = run(@"/usr/bin/ditto", @[ @"-x", @"-k", path, [scratch path] ], nil, nil);
    else if ([kind isEqual:@"tar"])
        ok = run(@"/usr/bin/bsdtar", @[ @"-x", @"-f", path, @"-C", [scratch path] ], nil, nil);
    else if ([kind isEqual:@"gz"])
        ok = run(@"/usr/bin/gunzip", @[ @"-c", path ], single, nil);
    else if ([kind isEqual:@"bz2"])
        ok = run(@"/usr/bin/bunzip2", @[ @"-c", path ], single, nil);
    else
        ok = unxz(path, single);

    /* What it held, but ditto's resource fork folder. */
    NSMutableArray *items = [NSMutableArray new];
    for (NSString *item in [fm contentsOfDirectoryAtPath:[scratch path] error:NULL])
        if (![item isEqual:@"__MACOSX"])
            [items addObject:item];
    if (!ok || [items count] == 0) {
        [fm removeItemAtURL:scratch error:NULL];
        if (error != NULL)
            *error = failure([NSString stringWithFormat:NSLocalizedString(@"Unable to expand “%@”.", nil), name]);
        return nil;
    }
    NSURL *result;
    if ([items count] == 1) {
        result = [self freeURLIn:folder named:items[0]];
        ok = [fm moveItemAtURL:[scratch URLByAppendingPathComponent:items[0]] toURL:result error:error];
        [fm removeItemAtURL:scratch error:NULL];
    } else {
        result = [self freeURLIn:folder named:base];
        [fm removeItemAtPath:[[scratch path] stringByAppendingPathComponent:@"__MACOSX"] error:NULL];
        ok = [fm moveItemAtURL:scratch toURL:result error:error];
    }
    if (!ok) {
        [fm removeItemAtURL:scratch error:NULL];
        return nil;
    }
    return result;
}

+ (NSURL *)compress:(NSArray<NSURL *> *)items error:(NSError **)error
{
    if ([items count] == 0)
        return nil;
    NSURL *folder = [items[0] URLByDeletingLastPathComponent];
    NSString *name = [items count] == 1 ? [[items[0] lastPathComponent] stringByAppendingPathExtension:@"zip"]
                                        : NSLocalizedString(@"Archive.zip", nil);
    NSURL *zip = [self freeURLIn:folder named:name];
    BOOL ok;

    if ([items count] == 1) {
        ok = run(@"/usr/bin/ditto", @[ @"-c", @"-k", @"--sequesterRsrc", @"--keepParent", [items[0] path], [zip path] ],
            nil, nil);
    } else {
        /* Several items: their names, from their folder, as the reference. */
        NSMutableArray *args = [NSMutableArray arrayWithObjects:@"-q", @"-r", @"-y", [zip path], nil];
        for (NSURL *item in items)
            [args addObject:[item lastPathComponent]];
        ok = run(@"/usr/bin/zip", args, nil, [folder path]);
    }
    if (!ok) {
        [[NSFileManager defaultManager] removeItemAtURL:zip error:NULL];
        if (error != NULL)
            *error = failure(NSLocalizedString(@"Unable to create the archive.", nil));
        return nil;
    }
    return zip;
}

@end
