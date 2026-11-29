/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The disks and their volumes, as diskutil describes them (info -plist
 * of each /dev/diskN and diskNsM), and what is done to them through
 * diskutil and hdiutil.
 */

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, DKGroup) {
    DKGroupInternal = 0,
    DKGroupExternal,
    DKGroupImages,
};

@interface DKDisk : NSObject

@property (nonatomic, copy, readonly) NSString *identifier;     /* disk3s2 */
@property (nonatomic, copy, readonly) NSDictionary *info;       /* diskutil info -plist */
@property (nonatomic, readonly) BOOL whole;
@property (nonatomic, weak) DKDisk *parent;
@property (nonatomic, strong, readonly) NSMutableArray<DKDisk *> *children;

/* The name the sidebar shows: the volume's, else the medium's. */
@property (nonatomic, readonly) NSString *displayName;
@property (nonatomic, readonly) NSString *mountPoint;           /* nil when not mounted */
@property (nonatomic, readonly) unsigned long long size;
@property (nonatomic, readonly) unsigned long long freeSpace;   /* 0 when not mounted */
@property (nonatomic, readonly) NSString *fileSystem;           /* "Journaled HFS+", nil for none */
@property (nonatomic, readonly) DKGroup group;
@property (nonatomic, readonly) BOOL ejectable;

/* The whole disks, each with its volumes, by identifier. */
+ (NSArray<DKDisk *> *)allDisks;
/* A command's success and its output (diskutil's or hdiutil's). */
+ (BOOL)run:(NSString *)tool arguments:(NSArray *)arguments output:(NSString **)output;

@end
