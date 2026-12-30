/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "AMExpander.h"
#include <compression.h>
#include <stdint.h>
#include <stdio.h>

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

/* An .xz file through libcompression, a megabyte at a time. A file may
 * hold several streams, one after another, with zeros between them (the
 * .xz format, 2.2: stream padding, in fours). */
static BOOL unxz(NSString *from, NSString *to)
{
    const size_t size = 1 << 20;
    FILE *in = fopen([from fileSystemRepresentation], "rb");
    FILE *out = in != NULL ? fopen([to fileSystemRepresentation], "wb") : NULL;
    uint8_t *inbuf = malloc(size), *outbuf = malloc(size);
    compression_stream stream;
    BOOL ok = in != NULL && out != NULL && inbuf != NULL && outbuf != NULL;
    BOOL open = NO, first = YES;
    const uint8_t *next = inbuf;
    size_t left = 0;

    while (ok) {
        if (left == 0) {
            next = inbuf;
            left = fread(inbuf, 1, size, in);
            if (ferror(in))
                ok = NO;
        }
        if (!open) {
            size_t zeros = 0;
            while (!first && left > 0 && *next == 0) {
                next++, left--, zeros++;
                if (left == 0) {
                    next = inbuf;
                    left = fread(inbuf, 1, size, in);
                }
            }
            ok = ok && !ferror(in) && zeros % 4 == 0 && (left > 0 || !first);
            if (!ok || left == 0)
                break;
            if (compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_LZMA) != COMPRESSION_STATUS_OK) {
                ok = NO;
                break;
            }
            open = YES;
            first = NO;
        }
        stream.src_ptr = next;
        stream.src_size = left;
        stream.dst_ptr = outbuf;
        stream.dst_size = size;
        compression_status status = compression_stream_process(&stream, left == 0 ? COMPRESSION_STREAM_FINALIZE : 0);
        size_t made = size - stream.dst_size;
        /* Nothing more to read, nothing written and not its end: cut short. */
        if (status == COMPRESSION_STATUS_ERROR || fwrite(outbuf, 1, made, out) != made ||
            (status == COMPRESSION_STATUS_OK && left == 0 && made == 0))
            ok = NO;
        next = stream.src_ptr;
        left = stream.src_size;
        if (status == COMPRESSION_STATUS_END) {
            compression_stream_destroy(&stream);
            open = NO;
        }
    }
    if (open)
        compression_stream_destroy(&stream);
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
