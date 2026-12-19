/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AccessoryAccess.framework: the three classes UTM imports (group
 * cr/iina-utm-libs, 19 Dec 2026). No allowed source gives their methods,
 * so only the classes are here, with Minkar's own interface: any message
 * they do not implement is a noisy stub that answers nil (zero). Minkar
 * gives no access to USB accessories through them.
 */

#import <Foundation/Foundation.h>

/* MINKAR-INTERFACE-UNSOURCED: the classes' methods. */
@interface AAUSBAccessory : NSObject
@end

@interface AAUSBAccessoryManager : NSObject
@end

@interface AAUSBAccessoryMatchingCriteria : NSObject
@end
