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
 * IOI2CInterface.h: an I2C bus of a framebuffer (a display's DDC line,
 * for one), published as an IOI2CInterface service. A client opens it,
 * locks the bus, sends requests and unlocks it (IOKit.framework's
 * IOI2CInterfaceOpen, IOI2CSendRequest, IOI2CInterfaceClose).
 */

#ifndef _IOKIT_IOI2CINTERFACE_H
#define _IOKIT_IOI2CINTERFACE_H

#include <IOKit/IOTypes.h>
#ifndef KERNEL
#include <IOKit/IOKitLib.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define kIOI2CInterfaceClassName	"IOI2CInterface"
/* MINKAR-INTERFACE-UNSOURCED-WAITING: kIOI2CInterfaceIDKey (an interface's ID
 * in the registry) has no allowed input for its value and is not defined: the
 * ID is kept but not published, and IOI2CCopyInterfaceForID cannot match on it.
 * The maintainer decides. */

/* Framebuffer buses: a number in the low bits. */
enum {
	kIOI2CBusNumberMask	= 0x000000ff
};

/*
 * A request: one I2C transaction, a send (write) to a device and a reply
 * (read) from it, either of them optional, carried out at once on the
 * bus. Its layout is interface: an app fills it in and passes it to
 * IOI2CSendRequest. The fields are those of the public documentation's
 * declaration of IOI2CRequest, in its LP64 form, packed to 4 bytes: 124
 * bytes in all, as two open source users declare it too (the commit that
 * wrote this cites the three).
 *
 * When IOI2CSendRequest returns kIOReturnSuccess the transaction's own
 * result is in result (the documentation of IOI2CSendRequest). The
 * buffers are addresses in the caller's task; the I2C user client gives
 * the driver kernel addresses of its inline buffer instead.
 */
#if !defined(__LP64__)
#error IOI2CRequest: Minkar declares only its LP64 layout
#endif

/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the documentation names the completion
 * routine's type but no allowed input gives its prototype; only its size,
 * a pointer, is known. A request with a completion (an asynchronous one)
 * is not supported.
 */
typedef void *			IOI2CRequestCompletion;

#pragma pack(push, 4)
typedef struct IOI2CRequest {
	IOOptionBits		sendTransactionType;
	IOOptionBits		replyTransactionType;
	uint32_t		sendAddress;
	uint32_t		replyAddress;
	uint8_t			sendSubAddress;
	uint8_t			replySubAddress;
	uint8_t			__reservedA[2];
	uint64_t		minReplyDelay;
	IOReturn		result;
	IOOptionBits		commFlags;
	uint32_t		__padA;
	uint32_t		sendBytes;
	uint32_t		__reservedB[2];
	uint32_t		__padB;
	uint32_t		replyBytes;
	IOI2CRequestCompletion	completion;
	vm_address_t		sendBuffer;
	vm_address_t		replyBuffer;
	uint32_t		__reservedC[10];
} IOI2CRequest;
#pragma pack(pop)

#ifdef __cplusplus
static_assert(sizeof(IOI2CRequest) == 124, "IOI2CRequest is 124 bytes");
#else
_Static_assert(sizeof(IOI2CRequest) == 124, "IOI2CRequest is 124 bytes");
#endif

#ifndef KERNEL

typedef struct IOI2CConnect * IOI2CConnectRef;

IOReturn IOFBGetI2CInterfaceCount(io_service_t framebuffer, IOItemCount *count);
IOReturn IOFBCopyI2CInterfaceForBus(io_service_t framebuffer, IOOptionBits bus,
    io_service_t *interface);
IOReturn IOI2CCopyInterfaceForID(CFTypeRef identifier, io_service_t *interface);
IOReturn IOI2CInterfaceOpen(io_service_t interface, IOOptionBits options,
    IOI2CConnectRef *connect);
IOReturn IOI2CInterfaceClose(IOI2CConnectRef connect, IOOptionBits options);
IOReturn IOI2CSendRequest(IOI2CConnectRef connect, IOOptionBits options,
    IOI2CRequest *request);

#endif /* !KERNEL */

#ifdef __cplusplus
}
#endif

#if defined(KERNEL) && defined(__cplusplus)

#include <IOKit/IOService.h>

class IOI2CInterface : public IOService
{
	OSDeclareDefaultStructors(IOI2CInterface);

protected:
	UInt64		fID;		/* registerI2C's id */
	IOLock *	fBusLock;
	IOService *	fBusOwner;	/* the client that locked the bus */

public:
	virtual void free() APPLE_KEXT_OVERRIDE;
	virtual IOReturn newUserClient(task_t owningTask, void *securityID, UInt32 type,
	    IOUserClient **handler) APPLE_KEXT_OVERRIDE;

	/* Publishes the interface with its ID (unique among a system's buses). */
	virtual bool registerI2C(UInt64 id);

	/* The bus, for one client at a time. */
	virtual IOReturn lockI2CBus(IOService *client);
	virtual IOReturn unlockI2CBus(IOService *client);

	/* Does a request whose buffers are kernel addresses; a subclass
	 * talks to its hardware. */
	virtual IOReturn startIO(IOI2CRequest *request) = 0;
};

#endif /* KERNEL && __cplusplus */

#endif /* ! _IOKIT_IOI2CINTERFACE_H */
