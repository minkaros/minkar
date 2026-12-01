/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ApplePS2KeyboardDevice: see ApplePS2KeyboardDevice.h.
 */

#include "ApplePS2KeyboardDevice.h"
#include "ApplePS2Controller.h"

OSDefineMetaClassAndStructors(ApplePS2KeyboardDevice, IOService);

bool
ApplePS2KeyboardDevice::attach(IOService *provider)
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
ApplePS2KeyboardDevice::detach(IOService *provider)
{
	if (_controller != NULL) {
		_controller->release();
		_controller = NULL;
	}
	IOService::detach(provider);
}

void
ApplePS2KeyboardDevice::installInterruptAction(OSObject *target,
    PS2InterruptAction action)
{
	_controller->installInterruptAction(kPS2KeyboardID, target, action);
}

void
ApplePS2KeyboardDevice::uninstallInterruptAction(void)
{
	_controller->uninstallInterruptAction(kPS2KeyboardID);
}

PS2Request *
ApplePS2KeyboardDevice::allocateRequest(void)
{
	return _controller->allocateRequest();
}

void
ApplePS2KeyboardDevice::freeRequest(PS2Request *request)
{
	_controller->freeRequest(request);
}

bool
ApplePS2KeyboardDevice::submitRequest(PS2Request *request)
{
	return _controller->submitRequest(kPS2KeyboardID, request);
}

void
ApplePS2KeyboardDevice::submitRequestAndBlock(PS2Request *request)
{
	_controller->submitRequestAndBlock(kPS2KeyboardID, request);
}
