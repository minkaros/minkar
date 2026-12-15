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
 * IOI2CInterfacePrivate.h: what IOKit.framework and the I2C user client
 * share: the user client's methods and the buffer a request travels in.
 */

#ifndef _IOKIT_IOI2CINTERFACEPRIVATE_H
#define _IOKIT_IOI2CINTERFACEPRIVATE_H

#include <IOKit/i2c/IOI2CInterface.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The user client's methods (IOGraphicsLib.c calls them by number). */
enum {
	kIOI2CUserClientLock		= 0,	/* no arguments */
	kIOI2CUserClientUnlock		= 1,	/* no arguments */
	kIOI2CUserClientRequest		= 2	/* IOI2CBuffer in and out */
};

/*
 * A request and its data, copied whole in both directions.
 *
 * MINKAR-INTERFACE-UNSOURCED-WAITING: no allowed input gives IOI2CBuffer's
 * layout. This one is Minkar's own, shared by IOKit.framework and the tree's
 * I2C user client; an app that calls the user client itself, rather than
 * IOI2CSendRequest, may not find it laid out as it expects. The maintainer
 * decides.
 */
typedef struct IOI2CBuffer {
	IOI2CRequest	request;
	UInt8		inlineBuffer[1024];
} IOI2CBuffer;

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOI2CINTERFACEPRIVATE_H */
