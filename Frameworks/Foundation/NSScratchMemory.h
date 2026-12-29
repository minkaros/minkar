/* Copyright (c) 2026 The Minkar contributors
   SPDX-License-Identifier: BSD-2-Clause

   Scratch memory for a number of elements that can come from outside the
   app: a collection read from a file, a text, an archive (private, not
   installed; Foundation and CoreText include it).

   A variable-length array or alloca() of such a size can be larger than a
   thread's stack (512 KiB on a secondary thread) and runs into whatever
   lies past it. Here the usual small case keeps a fixed buffer on the
   caller's stack, as fast as before, and a larger one comes from the heap.

   The fixed buffer is small on purpose (NSScratchSmallCount elements of a
   collection, NSScratchSmallCharacters characters of a text):
   copying a nested property list or archive takes one frame per level, so
   a large fixed buffer would make deep nests of small collections use more
   stack than the exact-size arrays did.

   NSScratchAllocate gives NULL when count*size does not fit in a size_t or
   the heap has no room: the caller then does what it already does when it
   cannot. A count of 0 gives the stack buffer, which is never NULL. The
   memory is not cleared.

   Every allocation is given back with NSScratchFree on every way out of
   the caller, an exception raised by a method called in between included:
   the callers wrap the heap case, and only that one, in @try/@finally. */

#ifndef NSSCRATCHMEMORY_H
#define NSSCRATCHMEMORY_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

/* Elements of a collection, and characters of a text, kept on the stack. */
enum { NSScratchSmallCount = 16, NSScratchSmallCharacters = 128 };

static inline void *NSScratchAllocate(void *stack, size_t stackBytes, size_t count, size_t size) {
   size_t bytes;

   if(__builtin_mul_overflow(count, size, &bytes))
    return NULL;
   if(bytes <= stackBytes)
    return stack;
   return malloc(bytes);
}

static inline void NSScratchFree(void *scratch, void *stack) {
   if(scratch != stack)
    free(scratch);
}

/* a+b, or NO when it does not fit in a size_t. */
static inline int NSScratchAdd(size_t a, size_t b, size_t *sum) {
   return !__builtin_add_overflow(a, b, sum);
}

#ifdef __OBJC__
#import <Foundation/NSException.h>

/* A collection is never made from part of its elements: with no memory for
   them it raises NSMallocException, as NSArray already does when it has
   no memory to sort. */
static inline void NSScratchRaiseNoMemory(size_t count) __attribute__((noreturn));
static inline void NSScratchRaiseNoMemory(size_t count) {
   [NSException raise:NSMallocException format:@"no memory for %lu elements or characters", (unsigned long)count];
   __builtin_unreachable();
}
#endif

#endif
