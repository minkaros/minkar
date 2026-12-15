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
 * IOI2CInterface: an I2C bus as a service, and the connection a task
 * opens on it (IOKit.framework's IOI2CInterfaceOpen/IOI2CSendRequest).
 * The connection's methods are kIOI2CUserClient* in
 * IOI2CInterfacePrivate.h: lock the bus, unlock it, and a request whose
 * data travels inline in an IOI2CBuffer.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOUserClient.h>
#include <IOKit/i2c/IOI2CInterfacePrivate.h>

#undef super
#define super IOService
OSDefineMetaClassAndAbstractStructors(IOI2CInterface, IOService);

bool
IOI2CInterface::registerI2C(UInt64 id)
{
	if (fBusLock == NULL && (fBusLock = IOLockAlloc()) == NULL)
		return false;
	fID = id;
#ifdef kIOI2CInterfaceIDKey	/* MINKAR-INTERFACE-UNSOURCED-WAITING: see IOI2CInterface.h */
	setProperty(kIOI2CInterfaceIDKey, id, 64);
#endif
	registerService();
	return true;
}

void
IOI2CInterface::free()
{
	if (fBusLock != NULL)
		IOLockFree(fBusLock);
	super::free();
}

IOReturn
IOI2CInterface::lockI2CBus(IOService *client)
{
	if (fBusLock == NULL)
		return kIOReturnNotReady;
	/* The bus is held across calls (and threads) until unlockI2CBus:
	 * the lock guards only the owner. */
	IOLockLock(fBusLock);
	while (fBusOwner != NULL)
		IOLockSleep(fBusLock, &fBusOwner, THREAD_UNINT);
	fBusOwner = client;
	IOLockUnlock(fBusLock);
	return kIOReturnSuccess;
}

IOReturn
IOI2CInterface::unlockI2CBus(IOService *client)
{
	if (fBusLock == NULL)
		return kIOReturnNotOpen;
	IOLockLock(fBusLock);
	if (fBusOwner != client) {
		IOLockUnlock(fBusLock);
		return kIOReturnNotOpen;
	}
	fBusOwner = NULL;
	IOLockWakeup(fBusLock, &fBusOwner, true);
	IOLockUnlock(fBusLock);
	return kIOReturnSuccess;
}

/* ---- The connection ----------------------------------------------------- */

class IOI2CInterfaceUserClient : public IOUserClient
{
	OSDeclareDefaultStructors(IOI2CInterfaceUserClient);

	IOI2CInterface *	fInterface;
	bool			fLocked;

public:
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual IOReturn clientClose(void) APPLE_KEXT_OVERRIDE;
	virtual IOService *getService(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn externalMethod(uint32_t selector, IOExternalMethodArguments *args,
	    IOExternalMethodDispatch *dispatch, OSObject *target,
	    void *reference) APPLE_KEXT_OVERRIDE;
};

#undef super
#define super IOUserClient
OSDefineMetaClassAndStructors(IOI2CInterfaceUserClient, IOUserClient);

IOReturn
IOI2CInterface::newUserClient(task_t owningTask, void *securityID, UInt32 type,
    IOUserClient **handler)
{
	IOI2CInterfaceUserClient *client;

	(void)type;
	/* The bus reaches the display's own controls: administrators only. */
	if (IOUserClient::clientHasPrivilege(securityID, kIOClientPrivilegeAdministrator) !=
	    kIOReturnSuccess)
		return kIOReturnNotPrivileged;
	client = OSTypeAlloc(IOI2CInterfaceUserClient);
	if (client == NULL)
		return kIOReturnNoMemory;
	if (!client->initWithTask(owningTask, securityID, type) || !client->attach(this)) {
		client->release();
		return kIOReturnError;
	}
	if (!client->start(this)) {
		client->detach(this);
		client->release();
		return kIOReturnError;
	}
	*handler = client;
	return kIOReturnSuccess;
}

bool
IOI2CInterfaceUserClient::start(IOService *provider)
{
	fInterface = OSDynamicCast(IOI2CInterface, provider);
	return fInterface != NULL && super::start(provider);
}

IOReturn
IOI2CInterfaceUserClient::clientClose(void)
{
	if (fLocked) {
		fLocked = false;
		fInterface->unlockI2CBus(this);
	}
	if (!isInactive())
		terminate();
	return kIOReturnSuccess;
}

IOService *
IOI2CInterfaceUserClient::getService(void)
{
	return fInterface;
}

IOReturn
IOI2CInterfaceUserClient::externalMethod(uint32_t selector, IOExternalMethodArguments *args,
    IOExternalMethodDispatch *, OSObject *, void *)
{
	switch (selector) {
	case kIOI2CUserClientLock: {
		if (fLocked)
			return kIOReturnExclusiveAccess;
		IOReturn err = fInterface->lockI2CBus(this);
		fLocked = (err == kIOReturnSuccess);
		return err;
	}
	case kIOI2CUserClientUnlock:
		if (!fLocked)
			return kIOReturnNotOpen;
		fLocked = false;
		return fInterface->unlockI2CBus(this);
	case kIOI2CUserClientRequest: {
		IOI2CBuffer *in = (IOI2CBuffer *)(uintptr_t)args->structureInput;
		IOI2CBuffer *out = (IOI2CBuffer *)args->structureOutput;
		IOI2CBuffer *buf;

		if (!fLocked)
			return kIOReturnNotOpen;
		if (in == NULL || out == NULL || args->structureInputSize < sizeof(IOI2CBuffer) ||
		    args->structureOutputSize < sizeof(IOI2CBuffer))
			return kIOReturnBadArgument;
		buf = IOMallocType(IOI2CBuffer);
		bcopy(in, buf, sizeof(*buf));
		if (buf->request.sendBytes > sizeof(buf->inlineBuffer) ||
		    buf->request.replyBytes > sizeof(buf->inlineBuffer)) {
			IOFreeType(buf, IOI2CBuffer);
			return kIOReturnOverrun;
		}
		/* The data is inline: the driver sees kernel addresses. */
		buf->request.sendBuffer = (vm_address_t)&buf->inlineBuffer[0];
		buf->request.replyBuffer = (vm_address_t)&buf->inlineBuffer[0];
		/* The transaction's outcome goes in the request's result; the
		 * call itself succeeds once the request reached the driver, as
		 * IOI2CSendRequest's documentation describes. */
		buf->request.result = fInterface->startIO(&buf->request);
		buf->request.sendBuffer = 0;
		buf->request.replyBuffer = 0;
		bcopy(buf, out, sizeof(*buf));
		args->structureOutputSize = sizeof(*buf);
		IOFreeType(buf, IOI2CBuffer);
		return kIOReturnSuccess;
	}
	default:
		return kIOReturnUnsupported;
	}
}
