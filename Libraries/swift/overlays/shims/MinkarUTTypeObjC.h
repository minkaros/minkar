/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Objective-C class UTType under a second name (Swift imports a
 * compatibility alias as a typealias): the overlay's struct UTType bridges
 * to it.
 */

#import <UniformTypeIdentifiers/UTType.h>
#import <UniformTypeIdentifiers/UTCoreTypes.h>
#import <CoreServices/CoreServices.h>	/* kUTTagClass* */

@compatibility_alias _MinkarObjCUTType UTType;
