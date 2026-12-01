/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ApplePS2MouseDevice: see ApplePS2MouseDevice.h.
 */

#include "ApplePS2MouseDevice.h"
#include "ApplePS2Controller.h"

OSDefineMetaClassAndStructors(ApplePS2MouseDevice, IOService);

bool
ApplePS2MouseDevice::attach(IOService *provider)
{
	if (!IOService::attach(provider))
		return false;
	_controller = OSDynamicCast(ApplePS2Controller, provider);
	if (_controller == NULL) {
		IOService::detach(provider);
		return false;
	}
	_controller->retain();
	return true;
}

void
ApplePS2MouseDevice::detach(IOService *provider)
{
	if (_controller != NULL) {
		_controller->release();
		_controller = NULL;
	}
	IOService::detach(provider);
}

void
ApplePS2MouseDevice::installInterruptAction(OSObject *target,
    PS2InterruptAction action)
{
	_controller->installInterruptAction(kPS2MouseID, target, action);
}

void
ApplePS2MouseDevice::uninstallInterruptAction(void)
{
	_controller->uninstallInterruptAction(kPS2MouseID);
}

PS2Request *
ApplePS2MouseDevice::allocateRequest(void)
{
	return _controller->allocateRequest();
}

void
ApplePS2MouseDevice::freeRequest(PS2Request *request)
{
	_controller->freeRequest(request);
}

bool
ApplePS2MouseDevice::submitRequest(PS2Request *request)
{
	return _controller->submitRequest(kPS2MouseID, request);
}

void
ApplePS2MouseDevice::submitRequestAndBlock(PS2Request *request)
{
	_controller->submitRequestAndBlock(kPS2MouseID, request);
}
