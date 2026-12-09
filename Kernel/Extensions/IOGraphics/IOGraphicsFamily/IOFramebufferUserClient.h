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
 * IOFramebufferUserClient.h: the connections a task opens on an
 * IOFramebuffer (IOServiceOpen), and what IOFramebuffer.cpp gives them.
 *
 *   kIOFBServerConnectType: the window server. One at a time. Modes,
 *       pixels, attributes, and the framebuffer's memory (memory type
 *       kIOFBSystemAperture). Its methods are kIOFBMethod* in
 *       IOGraphicsTypesPrivate.h.
 *   kIOFBSharedConnectType: anyone, while a window server has the
 *       framebuffer. One instance for all; no memory and no methods.
 *
 * What a connection does not do (a method it has no function for, a
 * memory type it does not serve, such as the cursor's shared memory) is a
 * noisy stub: kIOReturnUnsupported, and a line in the kernel log naming
 * the caller, once per connection on the server's and once per boot on
 * the shared one.
 */

/* How many distinct method numbers and memory types a connection logs. */
#define kIOFBStubsLogged	8

#ifndef _IOFRAMEBUFFERUSERCLIENT_H
#define _IOFRAMEBUFFERUSERCLIENT_H

#include <IOKit/IOUserClient.h>
#include <IOKit/graphics/IOFramebuffer.h>

class IOFramebufferUserClient : public IOUserClient
{
	OSDeclareDefaultStructors(IOFramebufferUserClient);

	IOFramebuffer *	fFramebuffer;
	task_t		fTask;
	bool		fOpen;
	/* Noisy stubs already logged on this connection (number + 1; 0 free). */
	volatile UInt32	fMethodsLogged[kIOFBStubsLogged];
	volatile UInt32	fTypesLogged[kIOFBStubsLogged];

public:
	static IOFramebufferUserClient *withTask(task_t owningTask);

	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual IOReturn clientClose(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn clientDied(void) APPLE_KEXT_OVERRIDE;
	virtual IOService *getService(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn clientMemoryForType(UInt32 type, IOOptionBits *options,
	    IOMemoryDescriptor **memory) APPLE_KEXT_OVERRIDE;
	virtual IOReturn externalMethod(uint32_t selector, IOExternalMethodArguments *args,
	    IOExternalMethodDispatch *dispatch, OSObject *target,
	    void *reference) APPLE_KEXT_OVERRIDE;
};

class IOFramebufferSharedUserClient : public IOUserClient
{
	OSDeclareDefaultStructors(IOFramebufferSharedUserClient);

	IOFramebuffer *	fFramebuffer;
	task_t		fTask;

public:
	static IOFramebufferSharedUserClient *withTask(task_t owningTask);

	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual IOReturn clientClose(void) APPLE_KEXT_OVERRIDE;
	virtual IOService *getService(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn clientMemoryForType(UInt32 type, IOOptionBits *options,
	    IOMemoryDescriptor **memory) APPLE_KEXT_OVERRIDE;
	virtual IOReturn externalMethod(uint32_t selector, IOExternalMethodArguments *args,
	    IOExternalMethodDispatch *dispatch, OSObject *target,
	    void *reference) APPLE_KEXT_OVERRIDE;
};

/* ---- IOFramebuffer.cpp's side of the connections ----------------------- */

/* The server's connection: taken by one client at a time. */
IOReturn IOFBServerAttach(IOFramebuffer *fb, IOFramebufferUserClient *client);
void IOFBServerDetach(IOFramebuffer *fb, IOFramebufferUserClient *client);

/* A mode the server sets: the framebuffer's clients are told, the
 * properties and the console's geometry follow. */
IOReturn IOFBServerSetDisplayMode(IOFramebuffer *fb, IODisplayModeID mode, IOIndex depth);


/* The framebuffer's memory for a client mapping: the aperture. */
IOMemoryDescriptor *IOFBCopyApertureMemory(IOFramebuffer *fb, IOPixelAperture aperture);

/* The display's power, from its IODisplay (kIOFBPowerState*). */
void IOFBSetDisplayPower(IOFramebuffer *fb, unsigned long state);

#endif /* ! _IOFRAMEBUFFERUSERCLIENT_H */
