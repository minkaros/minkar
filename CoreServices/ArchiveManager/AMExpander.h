/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Expands one archive beside itself, as the reference's: what it holds
 * goes into a scratch folder in the same place, then one item keeps its
 * name and several go into a folder named after the archive, either
 * numbered ("Photos 2") when the name is taken.
 *
 *   .zip                          ditto -x -k
 *   .tar .tgz .tar.gz .tbz .tar.bz2 .txz .tar.xz   bsdtar
 *   .gz .bz2                      gunzip, bunzip2
 *   .xz                           libcompression
 */

#import <Foundation/Foundation.h>

@interface AMExpander : NSObject

/* Whether it is an archive this expands, by its name. */
+ (BOOL)canExpand:(NSURL *)archive;
/* Expands it; the item made (a file or folder), or nil and an error. */
+ (NSURL *)expand:(NSURL *)archive error:(NSError **)error;
/* A zip of items as ditto makes it (one item: its folder kept inside). */
+ (NSURL *)compress:(NSArray<NSURL *> *)items error:(NSError **)error;
/* "name", "name 2", "name 3"... the first not taken in folder. */
+ (NSURL *)freeURLIn:(NSURL *)folder named:(NSString *)name;

@end
