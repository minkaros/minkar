/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Event Manager's side for the system (private, not installed): how
 * a key that reaches the process is given to the hot keys registered in
 * it. RegisterEventHotKey registers the key with the window server, which
 * sends it to this process as kSLSEventAppHotKey; AppKit, which receives
 * the process's events, looks this function up and calls it.
 */

#ifndef __CARBONEVENTSPRIVATE__
#define __CARBONEVENTSPRIVATE__

#include <MacTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

/* A key went down (inPressed true) or up, with the Carbon modifiers held
   (cmdKey, shiftKey, optionKey, controlKey; the others are ignored). Any
   thread. If a hot key of the process has that key and those modifiers,
   its target is sent kEventHotKeyPressed or kEventHotKeyReleased on the
   main run loop, and the result is true (the key is the hot key's); a
   key up is the hot key's when its key down was. */
Boolean _CarbonHandleHotKey(UInt32 inKeyCode, UInt32 inModifiers, Boolean inPressed);

#ifdef __cplusplus
}
#endif

#endif /* __CARBONEVENTSPRIVATE__ */
