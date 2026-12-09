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
 * The connections a task opens on an IOFramebuffer (see
 * IOFramebufferUserClient.h).
 */

#include <IOKit/IOLib.h>
#include <IOKit/graphics/IOGraphicsTypesPrivate.h>
#include <libkern/OSAtomic.h>
#include <sys/proc.h>
#include "IOFramebufferUserClient.h"

/* IOKitKeys.h names these; the kernel headers the kexts build against may
 * predate them. */
#ifndef kIOUserClientSharedInstanceKey
#define kIOUserClientSharedInstanceKey	"IOUserClientSharedInstance"
#endif
#ifndef kIOUserClientDefaultLockingKey
#define kIOUserClientDefaultLockingKey	"IOUserClientDefaultLocking"
#endif

/* ---- Noisy stubs ------------------------------------------------------- */

/* Whether value is new to slots (number + 1 each, 0 for a free slot), and
 * keeps it if so. Once the slots are full nothing more is logged. */
static bool
stubFirstCall(volatile UInt32 *slots, UInt32 value)
{
	UInt32 mark = value + 1;

	if (mark == 0)
		return false;
	for (unsigned i = 0; i < kIOFBStubsLogged; i++) {
		if (slots[i] == mark)
			return false;
		if (slots[i] == 0 && OSCompareAndSwap(0, mark, &slots[i]))
			return true;
		if (slots[i] == mark)
			return false;
	}
	return false;
}

/* A line in the kernel log for a call the connection does not implement,
 * with the calling process (these calls run in its context). */
static void
stubLog(const char *connection, const char *what, UInt32 number, bool shaped)
{
	char name[32] = "";

	proc_selfname(name, sizeof(name));
	IOLog("IOFramebuffer: %s connection, %s[%d]: %s %u is not implemented "
	    "(noisy stub)%s\n", connection, name, proc_selfpid(), what, (unsigned)number,
	    shaped ? "" : "; the call's arguments have another shape");
}

/* The shared connection is one instance for every task: its stubs are
 * logged once per boot. */
static volatile UInt32 sSharedMethodsLogged[kIOFBStubsLogged];
static volatile UInt32 sSharedTypesLogged[kIOFBStubsLogged];

/* ---- The window server's connection ------------------------------------ */

#undef super
#define super IOUserClient
OSDefineMetaClassAndStructors(IOFramebufferUserClient, IOUserClient);

IOFramebufferUserClient *
IOFramebufferUserClient::withTask(task_t owningTask)
{
	IOFramebufferUserClient *client = OSTypeAlloc(IOFramebufferUserClient);

	if (client != NULL && !client->init()) {
		client->release();
		return NULL;
	}
	if (client != NULL) {
		client->fTask = owningTask;
		client->setProperty(kIOUserClientDefaultLockingKey, kOSBooleanTrue);
	}
	return client;
}

bool
IOFramebufferUserClient::start(IOService *provider)
{
	fFramebuffer = OSDynamicCast(IOFramebuffer, provider);
	if (fFramebuffer == NULL || !super::start(provider))
		return false;
	if (IOFBServerAttach(fFramebuffer, this) != kIOReturnSuccess)
		return false;
	fOpen = true;
	return true;
}

IOReturn
IOFramebufferUserClient::clientClose(void)
{
	if (fOpen) {
		fOpen = false;
		IOFBServerDetach(fFramebuffer, this);
	}
	if (!isInactive())
		terminate();
	return kIOReturnSuccess;
}

IOReturn
IOFramebufferUserClient::clientDied(void)
{
	return clientClose();
}

IOService *
IOFramebufferUserClient::getService(void)
{
	return fFramebuffer;
}

/* Memory types kIOFBSystemAperture and kIOFBVRAMMemory: the current
 * mode's pixels. Any other type, the cursor's shared memory among them
 * (Minkar's window server draws the cursor), is a noisy stub. */
IOReturn
IOFramebufferUserClient::clientMemoryForType(UInt32 type, IOOptionBits *options,
    IOMemoryDescriptor **memory)
{
	IOMemoryDescriptor *mem;

	if (type != kIOFBSystemAperture && type != kIOFBVRAMMemory) {
		if (stubFirstCall(fTypesLogged, type))
			stubLog("server", "memory type", type, true);
		return kIOReturnUnsupported;
	}
	mem = IOFBCopyApertureMemory(fFramebuffer, kIOFBSystemAperture);
	if (mem == NULL)
		return kIOReturnNoResources;
	*options = 0;
	*memory = mem;		/* the caller releases it */
	return kIOReturnSuccess;
}

static IOReturn
methodGetPixelInformation(IOFramebuffer *fb, IOExternalMethodArguments *args)
{
	IOPixelInformation info;

	if (args->structureOutputSize != sizeof(info))
		return kIOReturnBadArgument;
	bzero(&info, sizeof(info));
	IOReturn err = fb->getPixelInformation((IODisplayModeID)args->scalarInput[0],
	    (IOIndex)args->scalarInput[1], (IOPixelAperture)args->scalarInput[2], &info);
	if (err == kIOReturnSuccess)
		bcopy(&info, args->structureOutput, sizeof(info));
	return err;
}

static IOReturn
methodGetCurrentDisplayMode(IOFramebuffer *fb, IOExternalMethodArguments *args)
{
	IODisplayModeID mode = 0;
	IOIndex depth = 0;

	IOReturn err = fb->getCurrentDisplayMode(&mode, &depth);
	if (err == kIOReturnSuccess) {
		args->scalarOutput[0] = (uint32_t)mode;
		args->scalarOutput[1] = (uint32_t)depth;
		args->scalarOutputCount = 2;
	}
	return err;
}

static IOReturn
methodGetInformationForDisplayMode(IOFramebuffer *fb, IOExternalMethodArguments *args)
{
	IODisplayModeInformation info;

	if (args->structureOutputSize < sizeof(info))
		return kIOReturnBadArgument;
	bzero(&info, sizeof(info));
	IOReturn err = fb->getInformationForDisplayMode((IODisplayModeID)args->scalarInput[0],
	    &info);
	if (err == kIOReturnSuccess) {
		/* Every mode the driver lists can be set: valid and safe, as the
		 * reference build reports them (3.3). The caller's size stays. */
		info.flags |= kDisplayModeValidFlag | kDisplayModeSafeFlag;
		bcopy(&info, args->structureOutput, sizeof(info));
	}
	return err;
}

static IOReturn
methodGetDisplayModes(IOFramebuffer *fb, IOExternalMethodArguments *args)
{
	IOItemCount count = fb->getDisplayModeCount();
	size_t bytes = (size_t)count * sizeof(IODisplayModeID);
	IODisplayModeID *ids;

	/* Room for the whole list (at least one id), as the reference build
	 * asks: 4 bytes with one mode, 36 with nine. */
	if (args->structureOutputSize < sizeof(IODisplayModeID) ||
	    args->structureOutputSize < bytes)
		return kIOReturnBadArgument;
	if (count == 0) {
		args->structureOutputSize = 0;
		return kIOReturnSuccess;
	}
	ids = (IODisplayModeID *)IOMallocZeroData(bytes);
	if (ids == NULL)
		return kIOReturnNoMemory;
	IOReturn err = fb->getDisplayModes(ids);
	if (err == kIOReturnSuccess) {
		bcopy(ids, args->structureOutput, bytes);
		args->structureOutputSize = (uint32_t)bytes;
	}
	IOFreeData(ids, bytes);
	return err;
}

/* The shape of a method's arguments: scalars in and out, and whether it
 * takes a struct in or out. A call of another shape is a bad argument.
 * A stub has a shape but no function here: a noisy stub. */
struct MethodShape {
	int8_t		scalarsIn;	/* -1: any number, -2: never */
	uint8_t		scalarsOut;
	uint8_t		structIn;	/* smallest size, 0: none */
	bool		structOut;
	bool		stub;
};

static const MethodShape sShapes[kIOFBMethodCount] = {
	{ 3, 0, 0, false, true },	/* 0 */
	{ 3, 0, 0, true },	/* kIOFBMethodGetPixelInformation */
	{ 0, 2, 0, false },	/* kIOFBMethodGetCurrentDisplayMode */
	{ 2, 0, 0, false },	/* kIOFBMethodSetStartupDisplayMode */
	{ 2, 0, 0, false },	/* kIOFBMethodSetDisplayMode */
	{ 1, 0, 0, true },	/* kIOFBMethodGetInformationForDisplayMode */
	{ 0, 1, 0, false },	/* kIOFBMethodGetDisplayModeCount */
	{ 0, 0, 0, true },	/* kIOFBMethodGetDisplayModes */
	{ 1, 1, 0, false },	/* kIOFBMethodGetVRAMMapOffset */
	{ 0, 0, sizeof(IOGBounds), false },	/* kIOFBMethodSetBounds */
	{ -2, 0, 0, false },	/* 10: never */
	{ -2, 0, 0, false },	/* 11: never */
	{ 1, 0, 0, false, true },	/* 12 */
	{ 2, 0, 0, false, true },	/* 13 */
	{ -1, 0, 0, false },	/* kIOFBMethodAcknowledgeNotification */
	{ 1, 0, 0, false, true },	/* 15 */
	{ 2, 0, 0, false, true },	/* 16 */
	{ 0, 0, 0, false, true },	/* 17 */
	{ 1, 1, 0, false },	/* kIOFBMethodGetAttribute */
	{ 2, 0, 0, false },	/* kIOFBMethodSetAttribute */
};

static bool
shapeMatches(const MethodShape &m, const IOExternalMethodArguments *args)
{
	if (m.scalarsIn == -2)
		return false;
	if (m.scalarsIn >= 0 && args->scalarInputCount != (uint32_t)m.scalarsIn)
		return false;
	if (m.scalarsIn == -1 && args->scalarInputCount > 16)
		return false;
	if (args->scalarOutputCount != m.scalarsOut)
		return false;
	if (m.structIn != 0 ? args->structureInputSize < m.structIn :
	    args->structureInputSize != 0)
		return false;
	bool hasOut = args->structureOutputSize != 0 || args->structureOutputDescriptor != NULL;
	return m.structOut ? args->structureOutputDescriptor == NULL && args->structureOutput != NULL :
	    !hasOut;
}

IOReturn
IOFramebufferUserClient::externalMethod(uint32_t selector, IOExternalMethodArguments *args,
    IOExternalMethodDispatch *, OSObject *, void *)
{
	IOFramebuffer *fb = fFramebuffer;

	if (selector >= kIOFBMethodCount)
		return kIOReturnBadArgument;
	const MethodShape &m = sShapes[selector];
	bool shaped = shapeMatches(m, args);
	/* A stub is logged even when its arguments have another shape: the
	 * log is how its callers are found. */
	if (m.stub && stubFirstCall(fMethodsLogged, selector))
		stubLog("server", "method", selector, shaped);
	if (!shaped)
		return kIOReturnBadArgument;
	if (fb == NULL || !fOpen)
		return kIOReturnNotOpen;
	if (m.stub)
		return kIOReturnUnsupported;
	switch (selector) {
	case kIOFBMethodGetPixelInformation:
		return methodGetPixelInformation(fb, args);
	case kIOFBMethodGetCurrentDisplayMode:
		return methodGetCurrentDisplayMode(fb, args);
	case kIOFBMethodSetStartupDisplayMode:
		return fb->setStartupDisplayMode((IODisplayModeID)args->scalarInput[0],
		    (IOIndex)args->scalarInput[1]);
	case kIOFBMethodSetDisplayMode:
		return IOFBServerSetDisplayMode(fb, (IODisplayModeID)args->scalarInput[0],
		    (IOIndex)args->scalarInput[1]);
	case kIOFBMethodGetInformationForDisplayMode:
		return methodGetInformationForDisplayMode(fb, args);
	case kIOFBMethodGetDisplayModeCount:
		args->scalarOutput[0] = fb->getDisplayModeCount();
		return kIOReturnSuccess;
	case kIOFBMethodGetDisplayModes:
		return methodGetDisplayModes(fb, args);
	case kIOFBMethodGetVRAMMapOffset:
		args->scalarOutput[0] = 0;	/* the aperture starts the mapping */
		return kIOReturnSuccess;
	case kIOFBMethodSetBounds:
	case kIOFBMethodAcknowledgeNotification:
		return kIOReturnSuccess;
	case kIOFBMethodGetAttribute: {
		uintptr_t value = 0;
		IOReturn err = fb->getAttribute((IOSelect)args->scalarInput[0], &value);
		args->scalarOutput[0] = value;
		return err;
	}
	case kIOFBMethodSetAttribute:
		return fb->setAttribute((IOSelect)args->scalarInput[0],
		    (uintptr_t)args->scalarInput[1]);
	default:
		/* Every selector below kIOFBMethodCount is a function or a stub. */
		return kIOReturnUnsupported;
	}
}

/* ---- The shared connection --------------------------------------------- */

/* One instance for every task that opens it while a window server has the
 * framebuffer; it serves no memory and no methods. */
OSDefineMetaClassAndStructors(IOFramebufferSharedUserClient, IOUserClient);

IOFramebufferSharedUserClient *
IOFramebufferSharedUserClient::withTask(task_t owningTask)
{
	IOFramebufferSharedUserClient *client = OSTypeAlloc(IOFramebufferSharedUserClient);

	if (client != NULL && !client->init()) {
		client->release();
		return NULL;
	}
	if (client != NULL) {
		client->fTask = owningTask;
		client->setProperty(kIOUserClientSharedInstanceKey, kOSBooleanTrue);
		client->setProperty(kIOUserClientDefaultLockingKey, kOSBooleanTrue);
	}
	return client;
}

bool
IOFramebufferSharedUserClient::start(IOService *provider)
{
	fFramebuffer = OSDynamicCast(IOFramebuffer, provider);
	return fFramebuffer != NULL && super::start(provider);
}

/* Shared: a task's close leaves the instance for the others. */
IOReturn
IOFramebufferSharedUserClient::clientClose(void)
{
	return kIOReturnSuccess;
}

IOService *
IOFramebufferSharedUserClient::getService(void)
{
	return fFramebuffer;
}

IOReturn
IOFramebufferSharedUserClient::clientMemoryForType(UInt32 type, IOOptionBits *,
    IOMemoryDescriptor **)
{
	if (stubFirstCall(sSharedTypesLogged, type))
		stubLog("shared", "memory type", type, true);
	return kIOReturnUnsupported;
}

IOReturn
IOFramebufferSharedUserClient::externalMethod(uint32_t selector, IOExternalMethodArguments *,
    IOExternalMethodDispatch *, OSObject *, void *)
{
	if (stubFirstCall(sSharedMethodsLogged, selector))
		stubLog("shared", "method", selector, true);
	return kIOReturnUnsupported;
}
