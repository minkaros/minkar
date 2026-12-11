/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ApplePS2Controller: see ApplePS2Controller.h.
 *
 * The 8042 has one data port for both devices: the status register says
 * whether a byte waits and whether it is the mouse's. Its users take
 * turns through _portLock: a request runs its port operations with the
 * lock held, polling the status register, and the interrupt handler
 * (IRQ 1 for the keyboard, IRQ 12 for the mouse, on the controller's
 * work loop) takes it to empty the output buffer, then calls the
 * drivers' actions without it. A request that reads a byte of the other
 * device keeps it, and the work loop delivers it afterwards.
 */

#include <IOKit/IOLib.h>
#include <architecture/i386/pio.h>

#include "ApplePS2Controller.h"
#include "ApplePS2KeyboardDevice.h"
#include "ApplePS2MouseDevice.h"

OSDefineMetaClassAndStructors(ApplePS2Controller, IOService);

/*
 * The interrupt each port raises: the nub's interrupt n is IRQ n.
 * Measured on Minkar's reference build made with the originals (QEMU 8.2's
 * ioapic trace events): its controller unmasks the I/O APIC's pins 1 and
 * 12 (vectors 0x41 and 0x4C), and nothing else, as it starts.
 */
static const int kPortIRQ[kPS2PortCount] = { 1, 12 };

/* How long to wait for the 8042 or a device, in 10 µs polls (250 ms). */
#define kPollStep	10
#define kPollCount	25000

bool
ApplePS2Controller::waitToWrite(void)
{
	for (int i = 0; i < kPollCount; i++) {
		if ((inb(kCommandPort) & kSB_InputBufferFull) == 0)
			return true;
		IODelay(kPollStep);
	}
	return false;
}

bool
ApplePS2Controller::writeCommandPort(UInt8 byte)
{
	if (!waitToWrite())
		return false;
	outb(kCommandPort, byte);
	return true;
}

bool
ApplePS2Controller::writeDataPort(UInt8 byte)
{
	if (!waitToWrite())
		return false;
	outb(kDataPort, byte);
	return true;
}

void
ApplePS2Controller::keepStray(bool fromMouse, UInt8 byte)
{
	int port = fromMouse ? kPS2MouseID : kPS2KeyboardID;

	if (_strayCount[port] < kPS2StrayBytes)
		_stray[port][_strayCount[port]++] = byte;
}

/*
 * The next byte from the keyboard side (the keyboard or the controller
 * itself) or from the mouse; one from the other side is kept for later.
 */
bool
ApplePS2Controller::readDataPort(bool fromMouse, UInt8 *byte)
{
	for (int i = 0; i < kPollCount; i++) {
		UInt8 status = inb(kCommandPort);

		if (status & kSB_OutputBufferFull) {
			UInt8 b = inb(kDataPort);
			bool aux = (status & kSB_AuxOutputBufferFull) != 0;

			if (aux == fromMouse) {
				*byte = b;
				return true;
			}
			keepStray(aux, b);
			continue;
		}
		IODelay(kPollStep);
	}
	return false;
}

void
ApplePS2Controller::flushOutputBuffer(void)
{
	for (int i = 0; i < 64; i++) {
		if ((inb(kCommandPort) & kSB_OutputBufferFull) == 0)
			return;
		(void)inb(kDataPort);
		IODelay(kPollStep);
	}
}

/* Runs a request with _portLock held; see PS2Request. */
void
ApplePS2Controller::runRequest(PS2Request *request)
{
	bool fromMouse = false;	/* whose reply the next read expects */
	unsigned count = request->commandsCount;
	unsigned i;

	if (count > kMaxCommands)
		count = kMaxCommands;
	for (i = 0; i < count; i++) {
		PS2Command *c = &request->commands[i];
		UInt8 b;
		bool ok = false;

		switch (c->command) {
		case kPS2C_WriteCommandPort:
			ok = writeCommandPort(c->inOrOut);
			fromMouse = false;	/* the controller answers */
			break;
		case kPS2C_WriteDataPort:
			ok = writeDataPort(c->inOrOut);
			fromMouse = false;	/* the keyboard (or controller) answers */
			break;
		case kPS2C_ReadDataPort:
			ok = readDataPort(fromMouse, &b);
			if (ok)
				c->inOrOut = b;
			break;
		case kPS2C_ReadDataPortAndCompare:
			ok = readDataPort(fromMouse, &b) && b == c->inOrOut;
			break;
		case kPS2C_SendMouseCommandAndCompareAck:
			/* A resend request is answered once more. */
			for (int tries = 0; tries < 2 && !ok; tries++) {
				if (!writeCommandPort(kCP_TransmitToMouse) ||
				    !writeDataPort(c->inOrOut) ||
				    !readDataPort(true, &b))
					break;
				ok = b == kSC_Acknowledge;
				if (b != kSC_Resend)
					break;
			}
			fromMouse = true;
			break;
		}
		if (!ok)
			break;
	}
	request->commandsCount = (UInt8)i;
	request->done = true;
}

void
ApplePS2Controller::deliverStrays(void)
{
	bool any;

	IOLockLock(_portLock);
	any = _strayCount[kPS2KeyboardID] != 0 || _strayCount[kPS2MouseID] != 0;
	IOLockUnlock(_portLock);
	if (any && _interruptSource[kPS2KeyboardID] != NULL)
		_interruptSource[kPS2KeyboardID]->interruptOccurred(NULL, NULL, 0);
}

/* On the work loop: empty the output buffer and hand the bytes out. */
void
ApplePS2Controller::drain(void)
{
	UInt8 bytes[kPS2PortCount][kPS2StrayBytes * 2];
	unsigned n[kPS2PortCount] = { 0, 0 };
	PS2InterruptAction action[kPS2PortCount];
	OSObject *target[kPS2PortCount];

	IOLockLock(_portLock);
	for (int port = 0; port < kPS2PortCount; port++) {
		for (unsigned i = 0; i < _strayCount[port]; i++)
			bytes[port][n[port]++] = _stray[port][i];
		_strayCount[port] = 0;
	}
	for (int i = 0; i < kPS2StrayBytes; i++) {
		UInt8 status = inb(kCommandPort);
		int port;

		if ((status & kSB_OutputBufferFull) == 0)
			break;
		port = (status & kSB_AuxOutputBufferFull) ? kPS2MouseID :
		    kPS2KeyboardID;
		bytes[port][n[port]++] = inb(kDataPort);
		if (n[port] >= sizeof(bytes[port]))
			break;
	}
	for (int port = 0; port < kPS2PortCount; port++) {
		action[port] = _action[port];
		target[port] = _target[port];
	}
	IOLockUnlock(_portLock);

	for (int port = 0; port < kPS2PortCount; port++) {
		if (action[port] == NULL)
			continue;
		for (unsigned i = 0; i < n[port]; i++)
			action[port](target[port], bytes[port][i]);
	}
}

/*
 * At interrupt time: only wake the work loop, which reads the 8042
 * (drain() takes a lock and calls the drivers).
 */
void
ApplePS2Controller::primaryInterrupt(void *refCon, IOService *nub, int source)
{
	(void)refCon;
	(void)nub;
	(void)source;
	if (_interruptSource[kPS2KeyboardID] != NULL)
		_interruptSource[kPS2KeyboardID]->interruptOccurred(NULL, NULL, 0);
}

void
ApplePS2Controller::interruptOccurred(OSObject *owner,
    IOInterruptEventSource *source, int count)
{
	(void)source;
	(void)count;
	((ApplePS2Controller *)owner)->drain();
}

/* The thread call that runs submitRequest()'s queue. */
void
ApplePS2Controller::runQueue(thread_call_param_t param0,
    thread_call_param_t param1)
{
	ApplePS2Controller *self = (ApplePS2Controller *)param0;

	(void)param1;
	for (;;) {
		PS2Request *request;

		IOLockLock(self->_queueLock);
		request = self->_queueHead;
		if (request != NULL) {
			self->_queueHead = request->next;
			if (self->_queueHead == NULL)
				self->_queueTail = NULL;
		}
		IOLockUnlock(self->_queueLock);
		if (request == NULL)
			break;

		IOLockLock(self->_portLock);
		self->runRequest(request);
		IOLockUnlock(self->_portLock);

		if (request->completionAction != NULL)
			request->completionAction(request->completionTarget,
			    request->completionParam);
		else
			self->freeRequest(request);
	}
	self->deliverStrays();
}

PS2Request *
ApplePS2Controller::allocateRequest(void)
{
	PS2Request *request = (PS2Request *)IOMalloc(sizeof(PS2Request));

	if (request != NULL)
		bzero(request, sizeof(*request));
	return request;
}

void
ApplePS2Controller::freeRequest(PS2Request *request)
{
	if (request != NULL)
		IOFree(request, sizeof(PS2Request));
}

bool
ApplePS2Controller::submitRequest(int port, PS2Request *request)
{
	(void)port;
	if (request == NULL || _queueCall == NULL)
		return false;
	request->next = NULL;
	request->done = false;
	IOLockLock(_queueLock);
	if (_queueTail != NULL)
		_queueTail->next = request;
	else
		_queueHead = request;
	_queueTail = request;
	IOLockUnlock(_queueLock);
	thread_call_enter(_queueCall);
	return true;
}

void
ApplePS2Controller::submitRequestAndBlock(int port, PS2Request *request)
{
	if (request == NULL)
		return;
	(void)port;
	request->done = false;
	IOLockLock(_portLock);
	runRequest(request);
	IOLockUnlock(_portLock);
	deliverStrays();
}

void
ApplePS2Controller::installInterruptAction(int port, OSObject *target,
    PS2InterruptAction action)
{
	if (port < 0 || port >= kPS2PortCount)
		return;
	IOLockLock(_portLock);
	_target[port] = target;
	_action[port] = action;
	IOLockUnlock(_portLock);
}

void
ApplePS2Controller::uninstallInterruptAction(int port)
{
	if (port < 0 || port >= kPS2PortCount)
		return;
	IOLockLock(_portLock);
	_action[port] = NULL;
	_target[port] = NULL;
	IOLockUnlock(_portLock);
}

/*
 * Both ports quiet and their interrupts off while the command byte is
 * set: keyboard interrupt on, translation to set 1 (which the keyboard
 * driver reads), both clocks running. The mouse driver turns the mouse's
 * interrupt on itself. The command byte's other bits stay as the 8042
 * reports them; if it does not answer, only translation is set.
 */
void
ApplePS2Controller::setUpController(void)
{
	UInt8 commandByte = kCB_TranslateMode;

	IOLockLock(_portLock);
	writeCommandPort(kCP_DisableKeyboardClock);
	writeCommandPort(kCP_DisableMouseClock);
	flushOutputBuffer();

	if (writeCommandPort(kCP_GetCommandByte)) {
		for (int i = 0; i < kPollCount; i++) {
			if (inb(kCommandPort) & kSB_OutputBufferFull) {
				commandByte = inb(kDataPort);
				break;
			}
			IODelay(kPollStep);
		}
	}
	commandByte &= ~(kCB_EnableKeyboardIRQ | kCB_EnableMouseIRQ |
	    kCB_DisableKeyboardClock | kCB_DisableMouseClock);
	commandByte |= kCB_TranslateMode;
	if (writeCommandPort(kCP_SetCommandByte))
		writeDataPort(commandByte);

	writeCommandPort(kCP_EnableKeyboardClock);
	writeCommandPort(kCP_EnableMouseClock);
	flushOutputBuffer();

	commandByte |= kCB_EnableKeyboardIRQ;
	if (writeCommandPort(kCP_SetCommandByte))
		writeDataPort(commandByte);
	IOLockUnlock(_portLock);
}

bool
ApplePS2Controller::start(IOService *provider)
{
	if (!IOService::start(provider))
		return false;

	_portLock = IOLockAlloc();
	_queueLock = IOLockAlloc();
	_workLoop = IOWorkLoop::workLoop();
	_queueCall = thread_call_allocate(&ApplePS2Controller::runQueue, this);
	if (_portLock == NULL || _queueLock == NULL || _workLoop == NULL ||
	    _queueCall == NULL) {
		IOLog("ApplePS2Controller: out of resources\n");
		return false;
	}

	setUpController();

	/*
	 * The work loop's side: an event source with no provider, which the
	 * primary interrupt handler signals for either IRQ.
	 */
	_interruptSource[kPS2KeyboardID] =
	    IOInterruptEventSource::interruptEventSource(this,
	    &ApplePS2Controller::interruptOccurred);
	if (_interruptSource[kPS2KeyboardID] == NULL ||
	    _workLoop->addEventSource(_interruptSource[kPS2KeyboardID]) !=
	    kIOReturnSuccess) {
		IOLog("ApplePS2Controller: no work loop event source\n");
		return false;
	}
	_interruptSource[kPS2KeyboardID]->enable();

	_provider = provider;
	for (int port = 0; port < kPS2PortCount; port++) {
		IOReturn r = provider->registerInterrupt(kPortIRQ[port], this,
		    OSMemberFunctionCast(IOInterruptAction, this,
		    &ApplePS2Controller::primaryInterrupt), NULL);

		if (r == kIOReturnSuccess)
			r = provider->enableInterrupt(kPortIRQ[port]);
		if (r != kIOReturnSuccess) {
			IOLog("ApplePS2Controller: IRQ %d: 0x%x\n",
			    kPortIRQ[port], r);
			return false;
		}
		_irqRegistered[port] = true;
	}

	_keyboard = OSTypeAlloc(ApplePS2KeyboardDevice);
	if (_keyboard != NULL && (!_keyboard->init() ||
	    !_keyboard->attach(this))) {
		_keyboard->release();
		_keyboard = NULL;
	}
	_mouse = OSTypeAlloc(ApplePS2MouseDevice);
	if (_mouse != NULL && (!_mouse->init() || !_mouse->attach(this))) {
		_mouse->release();
		_mouse = NULL;
	}

	registerService();
	if (_keyboard != NULL)
		_keyboard->registerService();
	if (_mouse != NULL)
		_mouse->registerService();
	IOLog("ApplePS2Controller: started\n");
	return true;
}

void
ApplePS2Controller::stop(IOService *provider)
{
	for (int port = 0; port < kPS2PortCount; port++) {
		if (_irqRegistered[port]) {
			provider->disableInterrupt(kPortIRQ[port]);
			provider->unregisterInterrupt(kPortIRQ[port]);
			_irqRegistered[port] = false;
		}
	}
	for (int port = 0; port < kPS2PortCount; port++) {
		if (_interruptSource[port] != NULL) {
			_interruptSource[port]->disable();
			if (_workLoop != NULL)
				_workLoop->removeEventSource(
				    _interruptSource[port]);
			_interruptSource[port]->release();
			_interruptSource[port] = NULL;
		}
	}
	if (_queueCall != NULL) {
		thread_call_cancel(_queueCall);
		thread_call_free(_queueCall);
		_queueCall = NULL;
	}
	IOService::stop(provider);
}

void
ApplePS2Controller::free(void)
{
	if (_keyboard != NULL)
		_keyboard->release();
	if (_mouse != NULL)
		_mouse->release();
	if (_workLoop != NULL)
		_workLoop->release();
	if (_portLock != NULL)
		IOLockFree(_portLock);
	if (_queueLock != NULL)
		IOLockFree(_queueLock);
	IOService::free();
}
