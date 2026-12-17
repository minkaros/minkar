/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Event Manager's side for the system (private, not installed): how
 * a key that reaches the process is given to the hot keys registered in
 * it. The window server does not route an application's hot keys yet
 * (its symbolic hot keys are only the system's own); when it does, the
 * code that receives them in the process (AppKit) calls this.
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
