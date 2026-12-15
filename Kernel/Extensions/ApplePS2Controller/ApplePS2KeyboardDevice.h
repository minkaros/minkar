/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ApplePS2KeyboardDevice: the nub ApplePS2Controller publishes for the
 * keyboard port, which the ApplePS2Keyboard driver matches. It passes the
 * driver's requests and interrupt action to the controller. Written for
 * Minkar in a clean room (see ApplePS2Device.h).
 */

#ifndef _APPLEPS2KEYBOARDDEVICE_H
#define _APPLEPS2KEYBOARDDEVICE_H

#include "ApplePS2Device.h"

class ApplePS2Controller;

/*
 * MINKAR-OWN-INTERFACE: the order of the virtual methods. Read only by the
 * tree's ApplePS2Keyboard and ApplePS2Mouse, in the same kext; the header is
 * installed nowhere outside the build (not in the SDK, not in the image), and
 * kexts built for the reference platform are not a target (Docs/Decisions.md,
 * 2026-12-15). Reserved slots, _expansionData and
 * install/uninstallPowerControlAction are left out: nothing in the tree asks
 * for them.
 */
class ApplePS2KeyboardDevice : public IOService
{
	OSDeclareDefaultStructors(ApplePS2KeyboardDevice);

private:
	ApplePS2Controller	*_controller;

public:
	virtual bool attach(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void detach(IOService *provider) APPLE_KEXT_OVERRIDE;

	/* Each byte the keyboard sends of its own accord goes to action. */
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

#endif /* _APPLEPS2KEYBOARDDEVICE_H */
