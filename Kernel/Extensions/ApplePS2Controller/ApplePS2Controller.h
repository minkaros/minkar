/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ApplePS2Controller: the 8042 keyboard controller of a PC. It matches
 * the ps2controller nub the ACPI platform expert publishes (whose
 * interrupt n is IRQ n), sets the controller up, publishes a nub for the
 * keyboard port and one for the mouse port, runs the drivers' requests
 * and hands them the bytes their devices send. Written for Minkar in a
 * clean room, from the PS/2 drivers that use it, IOKit's interfaces and
 * the published description of the 8042.
 */

#ifndef _APPLEPS2CONTROLLER_H
#define _APPLEPS2CONTROLLER_H

#include <IOKit/IOService.h>
#include <IOKit/IOWorkLoop.h>
#include <IOKit/IOInterruptEventSource.h>
#include <IOKit/IOLocks.h>
#include <kern/thread_call.h>

#include "ApplePS2Device.h"

class ApplePS2KeyboardDevice;
class ApplePS2MouseDevice;

/*
 * The two ports, as the nubs name themselves to the controller. Minkar's
 * own (Docs/Licensing.md): only this kext's controller and its two nubs
 * pass them to each other, so no binary outside the tree sees them.
 */
enum {
	kPS2KeyboardID = 0,
	kPS2MouseID = 1,
	kPS2PortCount = 2
};

#define kPS2StrayBytes	32

/*
 * MINKAR-OWN-INTERFACE: the order of the virtual methods (and the layout) of
 * ApplePS2Controller. Read only by the tree's ApplePS2Keyboard and
 * ApplePS2Mouse, in the same kext; the header is installed nowhere outside the
 * build (not in the SDK, not in the image), and kexts built for the reference
 * platform are not a target (Docs/Decisions.md, 2026-12-15). Its power
 * management (setPowerState, power states, getWorkLoop) is left out: nothing in
 * the tree asks for it, and the platform does not sleep.
 */
class ApplePS2Controller : public IOService
{
	OSDeclareDefaultStructors(ApplePS2Controller);

private:
	IOWorkLoop		*_workLoop;
	IOInterruptEventSource	*_interruptSource[kPS2PortCount];	/* [0] only */
	IOService		*_provider;
	bool			 _irqRegistered[kPS2PortCount];
	IOLock			*_portLock;	/* one request or one drain at a time */

	OSObject		*_target[kPS2PortCount];
	PS2InterruptAction	 _action[kPS2PortCount];

	/* Bytes a request read that belonged to the other port. */
	UInt8			 _stray[kPS2PortCount][kPS2StrayBytes];
	unsigned		 _strayCount[kPS2PortCount];

	/* submitRequest()'s queue, run by a thread call. */
	IOLock			*_queueLock;
	PS2Request		*_queueHead;
	PS2Request		*_queueTail;
	thread_call_t		 _queueCall;

	ApplePS2KeyboardDevice	*_keyboard;
	ApplePS2MouseDevice	*_mouse;

	bool	waitToWrite(void);
	bool	writeCommandPort(UInt8 byte);
	bool	writeDataPort(UInt8 byte);
	bool	readDataPort(bool fromMouse, UInt8 *byte);
	void	flushOutputBuffer(void);
	void	keepStray(bool fromMouse, UInt8 byte);
	void	runRequest(PS2Request *request);
	void	deliverStrays(void);
	void	setUpController(void);

	void	primaryInterrupt(void *refCon, IOService *nub, int source);
	static void interruptOccurred(OSObject *owner,
		    IOInterruptEventSource *source, int count);
	static void runQueue(thread_call_param_t param0,
		    thread_call_param_t param1);
	void	drain(void);

public:
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void free(void) APPLE_KEXT_OVERRIDE;

	/* For the nubs. */
	void		 installInterruptAction(int port, OSObject *target,
			    PS2InterruptAction action);
	void		 uninstallInterruptAction(int port);
	PS2Request	*allocateRequest(void);
	void		 freeRequest(PS2Request *request);
	bool		 submitRequest(int port, PS2Request *request);
	void		 submitRequestAndBlock(int port, PS2Request *request);
};

#endif /* _APPLEPS2CONTROLLER_H */
