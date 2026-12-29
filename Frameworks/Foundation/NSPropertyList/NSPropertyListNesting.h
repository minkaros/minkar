/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

/* How deep the property list readers let a document nest. Private to
   Foundation: not installed.

   The text readers do not recurse, but turning an XML document into a
   property list does, the binary reader does, and releasing the result
   (or what was read when the reader gives up) does too, one call or more
   for each level. A document nested a million levels deep, a few
   megabytes, ran out of stack and closed the application; on a thread
   with a 512 KiB stack about 4700 levels of XML were enough. A fixed
   number of levels would refuse what a thread with a large stack read
   before, or still let a small stack run out, so the readers look at the
   stack the thread has left.

   What is read may be released on another thread, though, whose stack may
   be smaller: a list read on the main thread, nested 20000 levels deep,
   closed the application when a secondary thread released it. So no
   thread's stack counts for more than a secondary thread's default. */

#ifndef NSPROPERTYLISTNESTING_H
#define NSPROPERTYLISTNESTING_H

#import <Foundation/NSObjCRuntime.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>

/* Minkar's own limit: what is kept for whoever called the reader and for
   the work done at the deepest level (making a string, a number, logging
   a parse error). */
#define NSPropertyListStackReserve (64*1024)

/* Minkar's own limit, only when the thread's stack cannot be known: the
   512 levels the binary reader allows. */
#define NSPropertyListNestingWithoutStack 512

/* The stack of a secondary thread whose creator does not ask for another
   (Threading Programming Guide, "Thread Costs"). */
#define NSPropertyListReleasingStack (512*1024)

/* YES when a level opened at depth (counting from 1) still leaves, for
   each level, bytesPerLevel bytes of the stack this thread has left, plus
   NSPropertyListStackReserve. */
static inline BOOL NSPropertyListNestingFits(NSUInteger depth, size_t bytesPerLevel) {
   pthread_t self=pthread_self();
   uintptr_t top=(uintptr_t)pthread_get_stackaddr_np(self);
   size_t    size=pthread_get_stacksize_np(self);
   uintptr_t here=(uintptr_t)__builtin_frame_address(0);
   size_t    left;

   if(top==0 || size==0 || here>top || top-here>size)
    return depth<=NSPropertyListNestingWithoutStack;
   left=size-(top-here);
   if(left>NSPropertyListReleasingStack)
    left=NSPropertyListReleasingStack;
   if(left<NSPropertyListStackReserve)
    return NO;
   return depth<=(left-NSPropertyListStackReserve)/bytesPerLevel;
}

#endif
