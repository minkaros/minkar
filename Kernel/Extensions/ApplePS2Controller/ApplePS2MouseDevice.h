/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ApplePS2MouseDevice: the nub ApplePS2Controller publishes for the
 * mouse port, which the ApplePS2Mouse driver matches. It passes the
 * driver's requests and interrupt action to the controller. Written for
 * Minkar in a clean room (see ApplePS2Device.h).
 */

#ifndef _APPLEPS2MOUSEDEVICE_H
#define _APPLEPS2MOUSEDEVICE_H

#include "ApplePS2Device.h"

class ApplePS2Controller;

class ApplePS2MouseDevice : public IOService
{
	OSDeclareDefaultStructors(ApplePS2MouseDevice);

private:
	ApplePS2Controller	*_controller;

public:
	virtual bool attach(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void detach(IOService *provider) APPLE_KEXT_OVERRIDE;

	/* Each byte the mouse sends of its own accord goes to action. */
	virtual void installInterruptAction(OSObject *target,
	    PS2InterruptAction action);
	virtual void uninstallInterruptAction(void);

	virtual PS2Request *allocateRequest(void);
	virtual void freeRequest(PS2Request *request);
	/* Runs the request later; returns false if it cannot be queued. */
	virtual bool submitRequest(PS2Request *request);
	/* Runs the request now and returns when it is done. */
	virtual void submitRequestAndBlock(PS2Request *request);
};

#endif /* _APPLEPS2MOUSEDEVICE_H */
