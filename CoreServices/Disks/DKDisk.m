/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "DKDisk.h"

@implementation DKDisk

+ (BOOL)run:(NSString *)tool arguments:(NSArray *)arguments output:(NSString **)output
{
    NSTask *task = [NSTask new];
    NSPipe *pipe = [NSPipe pipe];

    [task setLaunchPath:tool];
    [task setArguments:arguments];
    [task setStandardOutput:pipe];
    [task setStandardError:pipe];
    @try {
        [task launch];
    } @catch (NSException *e) {
        if (output != NULL)
            *output = [e reason];
        return NO;
    }
    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    if (output != NULL)
        *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    return [task terminationStatus] == 0;
}

- (instancetype)initWithIdentifier:(NSString *)identifier info:(NSDictionary *)info
{
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _info = [info copy];
        _whole = [info[@"WholeDisk"] boolValue];
        _children = [NSMutableArray new];
    }
    return self;
}

+ (NSArray<DKDisk *> *)allDisks
{
    NSArray *nodes = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:@"/dev" error:NULL];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^disk[0-9]+(s[0-9]+)?$"
        options:0 error:NULL];
    NSMutableDictionary<NSString *, DKDisk *> *byID = [NSMutableDictionary new];

    for (NSString *node in nodes) {
        if ([re numberOfMatchesInString:node options:0 range:NSMakeRange(0, [node length])] == 0)
            continue;
        NSString *out = nil;
        if (![self run:@"/usr/sbin/diskutil" arguments:@[ @"info", @"-plist", node ] output:&out])
            continue;
        NSDictionary *info = [NSPropertyListSerialization propertyListWithData:[out dataUsingEncoding:NSUTF8StringEncoding]
            options:0 format:NULL error:NULL];
        if (![info isKindOfClass:[NSDictionary class]])
            continue;
        byID[node] = [[DKDisk alloc] initWithIdentifier:node info:info];
    }
    NSMutableArray *wholes = [NSMutableArray new];
    for (DKDisk *disk in [byID allValues]) {
        if ([disk whole]) {
            [wholes addObject:disk];
            continue;
        }
        DKDisk *parent = byID[disk.info[@"ParentWholeDisk"] ?: @""];
        if (parent != nil) {
            [disk setParent:parent];
            [[parent children] addObject:disk];
        }
    }
    NSComparator byNumber = ^NSComparisonResult(DKDisk *a, DKDisk *b) {
        return [[a identifier] compare:[b identifier] options:NSNumericSearch];
    };
    for (DKDisk *disk in wholes)
        [[disk children] sortUsingComparator:byNumber];
    return [wholes sortedArrayUsingComparator:byNumber];
}

- (NSString *)displayName
{
    NSString *volume = _info[@"VolumeName"];
    NSString *media = _info[@"MediaName"];

    if ([volume length] && !_whole)
        return volume;
    if ([media length])
        return media;
    return [volume length] ? volume : _identifier;
}

- (NSString *)mountPoint
{
    NSString *m = _info[@"MountPoint"];
    return [m length] ? m : nil;
}

- (unsigned long long)size
{
    return [(_info[@"TotalSize"] ?: _info[@"Size"]) unsignedLongLongValue];
}

- (unsigned long long)freeSpace
{
    if ([self mountPoint] == nil)
        return 0;
    NSDictionary *fs = [[NSFileManager defaultManager] attributesOfFileSystemForPath:[self mountPoint] error:NULL];
    return [fs[NSFileSystemFreeSize] unsignedLongLongValue];
}

- (NSString *)fileSystem
{
    NSString *name = _info[@"FilesystemUserVisibleName"];
    return [name length] ? name : nil;
}

- (DKGroup)group
{
    DKDisk *top = _parent ?: self;
    NSString *bus = top.info[@"BusProtocol"];

    if ([bus caseInsensitiveCompare:@"Disk Image"] == NSOrderedSame ||
        [top.info[@"MediaName"] rangeOfString:@"Disk Image" options:NSCaseInsensitiveSearch].location != NSNotFound)
        return DKGroupImages;
    return [top.info[@"Internal"] boolValue] ? DKGroupInternal : DKGroupExternal;
}

- (BOOL)ejectable
{
    DKDisk *top = _parent ?: self;
    return [top.info[@"Ejectable"] boolValue] || [top.info[@"Removable"] boolValue] || [top group] == DKGroupImages;
}

@end
