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

/*
 * The numbers already logged this boot, for one connection kind and one
 * kind of call (methods or memory types). Bounded whatever a caller
 * sends: a bit per number below kStubLowNumbers, kStubHighSlots slots for
 * the rest; when those are full, one line says so and larger numbers are
 * no longer logged.
 */
#define kStubLowNumbers	256
#define kStubHighSlots	16

struct StubLogged {
	volatile UInt32	low[kStubLowNumbers / 32];
	volatile UInt32	high[kStubHighSlots];	/* number + 1; 0: free */
	volatile UInt32	full;
};

static StubLogged sServerMethods, sServerTypes, sSharedMethods, sSharedTypes;

/* Whether number has not been logged yet in logged, marking it if so.
 * *full is set by the one call that finds the slots used up. */
static bool
stubFirstCall(StubLogged *logged, UInt32 number, bool *full)
{
	*full = false;
	if (number < kStubLowNumbers) {
		UInt32 bit = 1U << (number % 32);
		return (OSBitOrAtomic(bit, &logged->low[number / 32]) & bit) == 0;
	}
	UInt32 mark = number + 1;	/* number >= kStubLowNumbers: mark != 0 */
	for (unsigned i = 0; i < kStubHighSlots; i++) {
		if (logged->high[i] == mark)
			return false;
		if (logged->high[i] == 0 && OSCompareAndSwap(0, mark, &logged->high[i]))
			return true;
		if (logged->high[i] == mark)
			return false;
	}
	*full = OSCompareAndSwap(0, 1, &logged->full);
	return false;
}

/* The noisy stub: kIOReturnUnsupported, and a line in the kernel log the
 * first time a number comes this boot, with the number and the calling
 * process (these calls run in its context). */
static IOReturn
stub(StubLogged *logged, const char *connection, const char *what, UInt32 number)
{
	char name[32] = "";
	bool full;

	if (stubFirstCall(logged, number, &full)) {
		proc_selfname(name, sizeof(name));
		IOLog("IOFramebuffer: %s connection, %s[%d]: %s %u is not implemented "
		    "(noisy stub)\n", connection, name, proc_selfpid(), what, (unsigned)number);
	} else if (full) {
		IOLog("IOFramebuffer: %s connection: too many unimplemented %s numbers; "
		    "the rest are not logged this boot\n", connection, what);
	}
	return kIOReturnUnsupported;
}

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
 * mode's pixels. Any other type is not implemented: a noisy stub. */
IOReturn
IOFramebufferUserClient::clientMemoryForType(UInt32 type, IOOptionBits *options,
    IOMemoryDescriptor **memory)
{
	IOMemoryDescriptor *mem;

	if (type != kIOFBSystemAperture && type != kIOFBVRAMMemory)
		return stub(&sServerTypes, "server", "memory type", type);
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

/* The shape of an implemented method's arguments: scalars in and out,
 * and whether it takes a struct in or out. A call of another shape is a
 * bad argument. A selector without an entry is not implemented. */
struct MethodShape {
	bool		implemented;
	int8_t		scalarsIn;	/* -1: any number up to 16 */
	uint8_t		scalarsOut;
	uint8_t		structIn;	/* smallest size, 0: none */
	bool		structOut;
};

static const MethodShape sShapes[kIOFBMethodCount] = {
	{ false },				/* 0 */
	{ true, 3, 0, 0, true },		/* kIOFBMethodGetPixelInformation */
	{ true, 0, 2, 0, false },		/* kIOFBMethodGetCurrentDisplayMode */
	{ true, 2, 0, 0, false },		/* kIOFBMethodSetStartupDisplayMode */
	{ true, 2, 0, 0, false },		/* kIOFBMethodSetDisplayMode */
	{ true, 1, 0, 0, true },		/* kIOFBMethodGetInformationForDisplayMode */
	{ true, 0, 1, 0, false },		/* kIOFBMethodGetDisplayModeCount */
	{ true, 0, 0, 0, true },		/* kIOFBMethodGetDisplayModes */
	{ true, 1, 1, 0, false },		/* kIOFBMethodGetVRAMMapOffset */
	{ true, 0, 0, sizeof(IOGBounds), false },	/* kIOFBMethodSetBounds */
	{ false }, { false }, { false }, { false },	/* 10-13 */
	{ true, -1, 0, 0, false },		/* kIOFBMethodAcknowledgeNotification */
	{ false }, { false }, { false },	/* 15-17 */
	{ true, 1, 1, 0, false },		/* kIOFBMethodGetAttribute */
	{ true, 2, 0, 0, false },		/* kIOFBMethodSetAttribute */
};

static bool
shapeMatches(const MethodShape &m, const IOExternalMethodArguments *args)
{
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

	if (selector >= kIOFBMethodCount || !sShapes[selector].implemented)
		return stub(&sServerMethods, "server", "method", selector);
	if (!shapeMatches(sShapes[selector], args))
		return kIOReturnBadArgument;
	if (fb == NULL || !fOpen)
		return kIOReturnNotOpen;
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
		/* Not reached: every implemented selector has its case. */
		return stub(&sServerMethods, "server", "method", selector);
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
	return stub(&sSharedTypes, "shared", "memory type", type);
}

IOReturn
IOFramebufferSharedUserClient::externalMethod(uint32_t selector, IOExternalMethodArguments *,
    IOExternalMethodDispatch *, OSObject *, void *)
{
	return stub(&sSharedMethods, "shared", "method", selector);
}
