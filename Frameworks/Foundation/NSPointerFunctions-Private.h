/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the collections made with pointer functions (NSMapTable,
 * NSPointerArray) ask of them, for items that are not objects.
 */

#import <Foundation/NSPointerFunctions.h>

#define NS_POINTERS_PRIVATE __attribute__((visibility("hidden")))

@interface NSPointerFunctions (NSCollectionsPrivate)
-(NSPointerFunctionsOptions)_options;
/* Whether these have anything to say beyond what the options of an object
   or of a plain pointer do. */
-(BOOL)_handleItems;
@end

/* The pointer the collection keeps for an item given to it: with copy-in,
   a copy of its own (the acquire function's, or in malloc memory by the
   size function or the C string's length); else the item. */
NS_POINTERS_PRIVATE void *_NSPointerFunctionsAcquire(NSPointerFunctions *functions, const void *item);
/* Lets go of a pointer _NSPointerFunctionsAcquire gave. */
NS_POINTERS_PRIVATE void _NSPointerFunctionsRelinquish(NSPointerFunctions *functions, void *item);
/* By the functions, or by the personality: the bytes of a structure or of
   a C string, an object's own, or the pointer. */
NS_POINTERS_PRIVATE NSUInteger _NSPointerFunctionsHash(NSPointerFunctions *functions, const void *item);
NS_POINTERS_PRIVATE BOOL _NSPointerFunctionsEqual(NSPointerFunctions *functions, const void *a, const void *b);
/* nil when they do not say. */
NS_POINTERS_PRIVATE NSString *_NSPointerFunctionsDescribe(NSPointerFunctions *functions, const void *item);
