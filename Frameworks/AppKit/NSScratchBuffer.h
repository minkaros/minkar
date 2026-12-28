/* Copyright (c) 2026 The Minkar contributors
   SPDX-License-Identifier: BSD-2-Clause

   Scratch memory for a number of elements that can come from outside the
   app: a text, a file, the user (private, not installed).

   A variable-length array or alloca() of such a size can be larger than a
   thread's stack (512 KiB on a secondary thread) and runs into whatever
   lies past it. Here the usual small case keeps a fixed buffer on the
   caller's stack, as fast as before, and a larger one comes from the heap.

   NSScratchAllocate gives NULL when count*size does not fit in a size_t or
   the heap has no room: the caller then does what it already does when it
   cannot (draws less, returns nil or 0). A count of 0 gives the stack
   buffer, which is never NULL. The memory is not cleared.

   Every allocation is given back with NSScratchFree on every way out of
   the caller, an exception raised by a method called in between included
   (the callers that call out wrap that part in @try/@finally). */

#ifndef NSSCRATCHBUFFER_H
#define NSSCRATCHBUFFER_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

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

#endif
