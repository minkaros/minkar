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

// NSPointerFunctions: the options a collection was made with. Minkar: the
// class did not exist (its header was empty). The function properties are
// kept for callers that read or set them; NSHashTable works from the
// options.

#import "NSPointerFunctions-Private.h"
#import <Foundation/NSString.h>
#import <Foundation/NSZone.h>
#include <stdlib.h>
#include <string.h>

@implementation NSPointerFunctions {
    NSPointerFunctionsOptions _options;
}

@synthesize hashFunction = _hashFunction;
@synthesize isEqualFunction = _isEqualFunction;
@synthesize sizeFunction = _sizeFunction;
@synthesize descriptionFunction = _descriptionFunction;
@synthesize relinquishFunction = _relinquishFunction;
@synthesize acquireFunction = _acquireFunction;
@synthesize usesStrongWriteBarrier = _usesStrongWriteBarrier;
@synthesize usesWeakReadAndWriteBarriers = _usesWeakReadAndWriteBarriers;

- (instancetype)initWithOptions:(NSPointerFunctionsOptions)options {
    if ((self = [super init]) != nil) {
        NSUInteger memory = options & 0xff;

        _options = options;
        _usesWeakReadAndWriteBarriers = (memory == NSPointerFunctionsWeakMemory ||
                                         memory == NSPointerFunctionsZeroingWeakMemory);
    }
    return self;
}

- (instancetype)init {
    return [self initWithOptions:NSPointerFunctionsStrongMemory];
}

+ (NSPointerFunctions *)pointerFunctionsWithOptions:(NSPointerFunctionsOptions)options {
    return [[[self alloc] initWithOptions:options] autorelease];
}

- (id)copyWithZone:(NSZone *)zone {
    NSPointerFunctions *copy = [[NSPointerFunctions allocWithZone:zone] initWithOptions:_options];

    copy->_hashFunction = _hashFunction;
    copy->_isEqualFunction = _isEqualFunction;
    copy->_sizeFunction = _sizeFunction;
    copy->_descriptionFunction = _descriptionFunction;
    copy->_relinquishFunction = _relinquishFunction;
    copy->_acquireFunction = _acquireFunction;
    copy->_usesStrongWriteBarrier = _usesStrongWriteBarrier;
    copy->_usesWeakReadAndWriteBarriers = _usesWeakReadAndWriteBarriers;
    return copy;
}

/* Minkar: the options it was made with, for the collections built on
   it (NSMapTable, NSHashTable). */
- (NSPointerFunctionsOptions)_options {
    return _options;
}

- (BOOL)_handleItems {
    NSUInteger personality = _options & 0xff00;

    return _hashFunction != NULL || _isEqualFunction != NULL || _descriptionFunction != NULL ||
        _relinquishFunction != NULL || _acquireFunction != NULL || (_options & 0xff) == NSPointerFunctionsMallocMemory ||
        personality == NSPointerFunctionsStructPersonality || personality == NSPointerFunctionsCStringPersonality;
}

@end

/* ---- For the collections ------------------------------------------------- */

static BOOL holdsObjects(NSPointerFunctionsOptions o) {
    NSUInteger memory = o & 0xff, personality = o & 0xff00;

    return memory == NSPointerFunctionsStrongMemory && (personality == NSPointerFunctionsObjectPersonality ||
        personality == NSPointerFunctionsObjectPointerPersonality);
}

/* An item's bytes; 0 when nothing says how many it has. */
static NSUInteger itemSize(NSPointerFunctions *f, const void *item) {
    if (item == NULL)
        return 0;
    if (f.sizeFunction != NULL)
        return f.sizeFunction(item);
    return ([f _options] & 0xff00) == NSPointerFunctionsCStringPersonality ? strlen(item) + 1 : 0;
}

void *_NSPointerFunctionsAcquire(NSPointerFunctions *f, const void *item) {
    NSPointerFunctionsOptions o = [f _options];
    BOOL copies = (o & NSPointerFunctionsCopyIn) != 0;
    NSUInteger size;

    if (item == NULL)
        return NULL;
    if (f.acquireFunction != NULL)
        return f.acquireFunction(item, f.sizeFunction, copies);
    if (holdsObjects(o))
        return copies ? [(id)item copy] : [(id)item retain];
    if (copies && (o & 0xff) == NSPointerFunctionsMallocMemory && (size = itemSize(f, item)) > 0) {
        void *copy = malloc(size);

        if (copy != NULL)
            memcpy(copy, item, size);
        return copy;
    }
    return (void *)item;
}

void _NSPointerFunctionsRelinquish(NSPointerFunctions *f, void *item) {
    NSPointerFunctionsOptions o = [f _options];

    if (item == NULL)
        return;
    if (f.relinquishFunction != NULL)
        f.relinquishFunction(item, f.sizeFunction);
    else if (holdsObjects(o))
        [(id)item release];
    /* Malloc memory is the collection's: given to it, or its copy. An item
       to copy whose size nothing says was not copied, and is not its own. */
    else if ((o & 0xff) == NSPointerFunctionsMallocMemory &&
             (!(o & NSPointerFunctionsCopyIn) || f.acquireFunction != NULL || itemSize(f, item) > 0))
        free(item);
}

NSUInteger _NSPointerFunctionsHash(NSPointerFunctions *f, const void *item) {
    NSUInteger size, hash = 5381;

    if (f.hashFunction != NULL)
        return f.hashFunction(item, f.sizeFunction);
    if (([f _options] & 0xff00) == NSPointerFunctionsObjectPersonality)
        return [(id)item hash];
    if ((size = itemSize(f, item)) == 0)
        return (NSUInteger)item >> 5;
    for (NSUInteger i = 0; i < size; i++)
        hash = hash * 33 + ((const unsigned char *)item)[i];
    return hash;
}

BOOL _NSPointerFunctionsEqual(NSPointerFunctions *f, const void *a, const void *b) {
    NSUInteger size;

    if (f.isEqualFunction != NULL)
        return f.isEqualFunction(a, b, f.sizeFunction);
    if (a == b)
        return YES;
    if (([f _options] & 0xff00) == NSPointerFunctionsObjectPersonality)
        return [(id)a isEqual:(id)b];
    return (size = itemSize(f, a)) > 0 && size == itemSize(f, b) && memcmp(a, b, size) == 0;
}

NSString *_NSPointerFunctionsDescribe(NSPointerFunctions *f, const void *item) {
    NSUInteger personality = [f _options] & 0xff00;

    if (f.descriptionFunction != NULL)
        return f.descriptionFunction(item);
    if (personality == NSPointerFunctionsObjectPersonality || personality == NSPointerFunctionsObjectPointerPersonality)
        return [(id)item description];
    if (personality == NSPointerFunctionsCStringPersonality && item != NULL)
        return [NSString stringWithUTF8String:item];
    return nil;
}
