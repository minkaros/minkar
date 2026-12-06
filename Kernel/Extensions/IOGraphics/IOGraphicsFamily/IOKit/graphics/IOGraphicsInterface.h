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

/*
 * IOGraphicsInterface.h: the user-space blit plug-in interface of a
 * graphics accelerator, a CFPlugIn the window server could load. Minkar
 * loads none (its window server composites itself); the identifiers below
 * are Minkar's own and match no other system's plug-ins.
 */

#ifndef _IOKIT_IOGRAPHICSINTERFACE_H
#define _IOKIT_IOGRAPHICSINTERFACE_H

#ifndef KERNEL
#include <CoreFoundation/CFPlugInCOM.h>
#endif
#include <IOKit/graphics/IOGraphicsInterfaceTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef KERNEL

/* The plug-in type and its interface. */
#define kIOGraphicsAcceleratorTypeID CFUUIDGetConstantUUIDWithBytes(NULL, \
	0x6d, 0x69, 0x6e, 0x6b, 0x61, 0x72, 0x47, 0x41, \
	0x8a, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01)
#define kIOGraphicsAcceleratorInterfaceID CFUUIDGetConstantUUIDWithBytes(NULL, \
	0x6d, 0x69, 0x6e, 0x6b, 0x61, 0x72, 0x47, 0x49, \
	0x8a, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01)

#define kIOGraphicsAcceleratorInterfaceRevision	1

typedef struct IOGraphicsAcceleratorInterfaceStruct {
	IUNKNOWN_C_GUTS;
	UInt32 interfaceVersion;
	UInt32 revision;
	IOReturn (*Start)(void *self, CFDictionaryRef properties, io_service_t service);
	IOReturn (*Reset)(void *self, IOOptionBits options);
	IOReturn (*CopyCapabilities)(void *self, FourCharCode select, CFTypeRef *capabilities);
	IOReturn (*Flush)(void *self, IOOptionBits options);
	IOReturn (*Synchronize)(void *self, UInt32 options, UInt32 x, UInt32 y,
	    UInt32 w, UInt32 h);
	IOReturn (*GetBeamPosition)(void *self, IOOptionBits options, SInt32 *position);
	IOReturn (*Blit)(void *self, IOOptionBits options, IOBlitType type,
	    void *operation, IOBlitSourceType sourceType, void *source);
	IOReturn (*WaitComplete)(void *self, IOOptionBits options);
	IOReturn (*Stop)(void *self, IOOptionBits options);
} IOGraphicsAcceleratorInterface;

#endif /* !KERNEL */

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOGRAPHICSINTERFACE_H */
