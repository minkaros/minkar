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
 * IOFramebuffer: the base of a display controller's driver (see
 * IOFramebuffer.h for what a driver provides and what it gets).
 *
 * The state lives in struct IOFramebufferState, allocated at init. All
 * changes of mode, connection and power are serialized by the
 * framebuffer's command gate on its work loop.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOWorkLoop.h>
#include <IOKit/IOCommandGate.h>
#include <IOKit/IOPlatformExpert.h>
#include <IOKit/IOBufferMemoryDescriptor.h>
#include <IOKit/IOMessage.h>
#include <IOKit/pwr_mgt/RootDomain.h>
#include <libkern/c++/OSContainers.h>
#include <IOKit/graphics/IOFramebuffer.h>
#include <IOKit/graphics/IODisplay.h>
#include <IOKit/graphics/IOGraphicsTypesPrivate.h>
#include "IOFramebufferUserClient.h"

#define LOG(fmt, ...)	IOLog("IOFB: " fmt "\n", ##__VA_ARGS__)

/* ---- A client's hook on the framebuffer's events ----------------------- */

class IOFramebufferNotifier : public IONotifier
{
	OSDeclareDefaultStructors(IOFramebufferNotifier);

public:
	IOFramebuffer *				fFramebuffer;
	IOFramebufferNotificationHandler	fHandler;
	OSObject *				fTarget;
	void *					fRef;
	bool					fEnabled;

	virtual void remove() APPLE_KEXT_OVERRIDE;
	virtual bool disable() APPLE_KEXT_OVERRIDE;
	virtual void enable(bool was) APPLE_KEXT_OVERRIDE;
	bool initNotifier(void) { return init(); }
};

OSDefineMetaClassAndStructors(IOFramebufferNotifier, IONotifier);

/* ---- The state ----------------------------------------------------------- */

struct IOFramebufferState {
	IOWorkLoop *			workLoop;
	IOCommandGate *			gate;
	IOLock *			notifyLock;
	OSArray *			notifiers;	/* IOFramebufferNotifier */
	OSArray *			connects;	/* IODisplayConnect, one per connection */

	IOFramebufferUserClient *	server;		/* the window server's connection */
	bool				opened;		/* open() done */
	bool				configured;	/* setupForCurrentConfig() done */

	IODisplayModeID			mode;
	IOIndex				depth;
	IOPixelInformation		pixels;

	IOGBounds			bounds;		/* on the desktop */
	IOGPoint			cursorLoc;
	bool				cursorVisible;

	IOFramebufferSharedUserClient *	shared;		/* one instance for every task */
	SInt32				index;		/* in start order */
	IODisplayParameterHandler *	params;		/* IODisplayParameters */

	/* What the kernel console was last given (setupForCurrentConfig
	 * takes it as the driver or the booter left it). */
	IOPhysicalAddress		consoleBase;
	UInt32				consoleWidth;
	UInt32				consoleHeight;
	UInt32				consoleRowBytes;
	bool				consoleKnown;

	unsigned long			powerState;	/* kIOFBPowerState* */
	unsigned long			displayPower;	/* from the IODisplay */
	AbsoluteTime			vblTime;
	AbsoluteTime			vblDelta;
};

/* Lets IOFramebuffer.cpp's helpers reach a framebuffer's state. */
class IOFramebufferInternal
{
public:
	static IOFramebufferState *state(IOFramebuffer *fb) { return fb->fState; }
};
#define STATE(fb)	IOFramebufferInternal::state(fb)

#define super IOGraphicsDevice
OSDefineMetaClassAndAbstractStructors(IOFramebuffer, IOGraphicsDevice);

/* Framebuffers started so far: each one's index (display-A, -B, ...). */
static SInt32 sFramebufferCount;

/*
 * IOFramebufferOpenGLIndex (kIOFBOpenGLIndexKey). Measured on Minkar's
 * reference build (9 Dec 2026, QEMU, ioreg; two or three framebuffers:
 * virtio-vga or the standard VGA plus one or two virtio-gpu-pci, each
 * framebuffer the only one of its PCI device; eighteen boots, eleven
 * measured, seven ended by MinkarVirtioGPU's known panic): every
 * framebuffer has the property, and the values are 0, 1, ... n - 1, each
 * used once. Which framebuffer gets which value changes from boot to boot:
 * not the PCI order, not the size, not which display is the main one; in
 * ten of the eleven boots it was the order in which the framebuffers were
 * created (their registry IDs), and in one two of them were swapped, as
 * when one starts before another created earlier. So each framebuffer
 * takes the next value of a counter when it starts; a single framebuffer
 * gets 0.
 *
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the value for a framebuffer that is not
 * the first one on its device has no allowed input (no licensed source names
 * it, and the tree's drivers cannot make such a set-up to measure), so such a
 * framebuffer gets no IOFramebufferOpenGLIndex and takes no value of the
 * counter. The maintainer decides.
 */
static SInt32 sOpenGLIndexCount;

static bool
firstOnItsDevice(IOFramebuffer *fb, IOService *provider)
{
	OSIterator *children;
	OSObject *child;
	bool first = true;

	if (provider == NULL)
		return true;
	children = provider->getChildIterator(gIOServicePlane);
	if (children == NULL)
		return true;
	while ((child = children->getNextObject()) != NULL) {
		if (child != fb && OSDynamicCast(IOFramebuffer, child) != NULL) {
			first = false;
			break;
		}
	}
	children->release();
	return first;
}
OSMetaClassDefineReservedUnused(IOFramebuffer, 0);
OSMetaClassDefineReservedUnused(IOFramebuffer, 1);
OSMetaClassDefineReservedUnused(IOFramebuffer, 2);
OSMetaClassDefineReservedUnused(IOFramebuffer, 3);
OSMetaClassDefineReservedUnused(IOFramebuffer, 4);
OSMetaClassDefineReservedUnused(IOFramebuffer, 5);
OSMetaClassDefineReservedUnused(IOFramebuffer, 6);
OSMetaClassDefineReservedUnused(IOFramebuffer, 7);

/* The kext's start routine (MAIN_FUNCTION in the makefile). */
extern "C" kern_return_t
IOGraphicsFamilyModuleStart(kmod_info_t *, void *)
{
	return KERN_SUCCESS;
}

/* The framebuffer's parameters (IODisplayParameters on the framebuffer):
 * none of its own yet; the object stands where display parameters of the
 * framebuffer would go. */
class IOFramebufferParameterHandler : public IODisplayParameterHandler
{
	OSDeclareDefaultStructors(IOFramebufferParameterHandler);

public:
	virtual bool setDisplay(IODisplay *) APPLE_KEXT_OVERRIDE { return true; }
	virtual void displayModeChange(void) APPLE_KEXT_OVERRIDE {}
	virtual bool doIntegerSet(OSDictionary *, const OSSymbol *, UInt32) APPLE_KEXT_OVERRIDE
	{
		return false;
	}
	virtual bool doDataSet(const OSSymbol *, OSData *) APPLE_KEXT_OVERRIDE { return false; }
	virtual bool doUpdate(void) APPLE_KEXT_OVERRIDE { return true; }
};

OSDefineMetaClassAndStructors(IOFramebufferParameterHandler, IODisplayParameterHandler);

/* ---- IOService ----------------------------------------------------------- */

bool
IOFramebuffer::init(OSDictionary *properties)
{
	if (!super::init(properties))
		return false;
	fState = IONewZero(IOFramebufferState, 1);
	if (fState == NULL)
		return false;
	fState->notifyLock = IOLockAlloc();
	fState->notifiers = OSArray::withCapacity(4);
	fState->connects = OSArray::withCapacity(1);
	fState->powerState = kIOFBPowerStateOn;
	fState->displayPower = kIOFBPowerStateOn;
	fState->mode = kIODisplayModeIDInvalid;
	return fState->notifyLock != NULL && fState->notifiers != NULL &&
	       fState->connects != NULL;
}

IOService *
IOFramebuffer::probe(IOService *provider, SInt32 *score)
{
	return super::probe(provider, score);
}

bool
IOFramebuffer::start(IOService *provider)
{
	if (!super::start(provider))
		return false;

	fState->workLoop = IOWorkLoop::workLoop();
	if (fState->workLoop == NULL)
		return false;
	fState->index = OSIncrementAtomic(&sFramebufferCount);
	fState->gate = IOCommandGate::commandGate(this);
	if (fState->gate == NULL || fState->workLoop->addEventSource(fState->gate) != kIOReturnSuccess)
		return false;

	/* In the power tree, strictly ordered, but without power states of its
	 * own: displays follow the display wrangler (IODisplay.cpp). */
	PMinit();
	setProperty("IOPMStrictTreeOrder", kOSBooleanTrue);
	provider->joinPMtree(this);
	/* Full power until children (the displays) join, as measured: the
	 * reference shows ChildProxyPowerState -1 on the framebuffer. */
	temporaryPowerClampOn();

	UInt32 scale = 0;
	setProperty(kIOFBIntegratedKey, kOSBooleanTrue);
	setProperty(kIOFBTransformKey, 0ULL, 64);
	setProperty(kIOFBUIScaleKey, &scale, sizeof(scale));
	if (firstOnItsDevice(this, provider))
		setProperty(kIOFBOpenGLIndexKey,
		    (UInt64)(UInt32)OSIncrementAtomic(&sOpenGLIndexCount), 32);
	fState->params = OSTypeAlloc(IOFramebufferParameterHandler);
	if (fState->params != NULL && fState->params->init())
		setProperty(kIODisplayParametersKey, fState->params);
	return true;
}

void
IOFramebuffer::stop(IOService *provider)
{
	deliverFramebufferNotification(kIOFBNotifyTerminated);
	if (fState != NULL && fState->connects != NULL) {
		for (unsigned i = 0; i < fState->connects->getCount(); i++) {
			IOService *c = OSDynamicCast(IOService, fState->connects->getObject(i));
			if (c != NULL)
				c->terminate(kIOServiceRequired);
		}
		fState->connects->flushCollection();
	}
	PMstop();
	super::stop(provider);
}

void
IOFramebuffer::free()
{
	if (fState != NULL) {
		if (fState->gate != NULL) {
			if (fState->workLoop != NULL)
				fState->workLoop->removeEventSource(fState->gate);
			fState->gate->release();
		}
		OSSafeReleaseNULL(fState->workLoop);
		OSSafeReleaseNULL(fState->notifiers);
		OSSafeReleaseNULL(fState->connects);
		OSSafeReleaseNULL(fState->shared);
		OSSafeReleaseNULL(fState->params);
		if (fState->notifyLock != NULL)
			IOLockFree(fState->notifyLock);
		IODelete(fState, IOFramebufferState, 1);
		fState = NULL;
	}
	super::free();
}

IOWorkLoop *
IOFramebuffer::getWorkLoop() const
{
	return fState != NULL && fState->workLoop != NULL ? fState->workLoop :
	    IOService::getWorkLoop();
}

/* Framebuffers in start order: "display-A" is the first. */

static void
logOpenFailure(IOFramebuffer *fb, IOFramebufferState *st, IOReturn err)
{
	IOLog("display-%c: newUserClient failed: %d 0x%x 0x%llx %s\n",
	    (char)('A' + (st->index % 26)), (int)st->index, err, fb->getRegistryEntryID(),
	    fb->getName());
}

IOReturn
IOFramebuffer::newUserClient(task_t owningTask, void *securityID, UInt32 type,
    IOUserClient **handler)
{
	IOUserClient *client = NULL;
	IOReturn err = kIOReturnSuccess;

	(void)securityID;
	if (!fState->configured)
		return kIOReturnNotReady;
	switch (type) {
	case kIOFBServerConnectType:
		/* One window server at a time: the next one is told Unsupported,
		 * which WSDisplay.m retries on. */
		if (fState->server != NULL) {
			err = kIOReturnExclusiveAccess;
			break;
		}
		client = IOFramebufferUserClient::withTask(owningTask);
		if (client == NULL)
			return kIOReturnNoMemory;
		if (!client->attach(this)) {
			client->release();
			return kIOReturnError;
		}
		if (!client->start(this)) {
			client->detach(this);
			client->release();
			err = kIOReturnExclusiveAccess;
			break;
		}
		*handler = client;
		return kIOReturnSuccess;
	case kIOFBSharedConnectType:
		/* One instance shared by every task
		 * (kIOUserClientSharedInstanceKey). It is first made while a
		 * window server has the framebuffer; once made, it stays and
		 * opens without one, as the reference build does. */
		if (fState->shared == NULL && fState->server == NULL) {
			err = kIOReturnNotOpen;
			break;
		}
		if (fState->shared == NULL) {
			fState->shared = IOFramebufferSharedUserClient::withTask(owningTask);
			if (fState->shared == NULL)
				return kIOReturnNoMemory;
			if (!fState->shared->attach(this) || !fState->shared->start(this)) {
				fState->shared->detach(this);
				OSSafeReleaseNULL(fState->shared);
				return kIOReturnError;
			}
		}
		fState->shared->retain();
		*handler = fState->shared;
		return kIOReturnSuccess;
	default:
		/* No such connection: logged as a bad argument, as the
		 * reference build does, and Unsupported to the caller. */
		err = kIOReturnBadArgument;
		break;
	}
	logOpenFailure(this, fState, err);
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::setProperties(OSObject *properties)
{
	return super::setProperties(properties);
}

IOReturn
IOFramebuffer::setPowerState(unsigned long powerStateOrdinal, IOService *)
{
	if (powerStateOrdinal >= kIOFBPowerStateCount)
		return kIOReturnBadArgument;
	if (fState->powerState == powerStateOrdinal)
		return IOPMAckImplied;
	if (powerStateOrdinal < fState->powerState)
		deliverFramebufferNotification(powerStateOrdinal == kIOFBPowerStateOff ?
		    kIOFBNotifyWillSleep : kIOFBNotifyWillPowerOff);
	else
		deliverFramebufferNotification(kIOFBNotifyWillPowerOn);
	fState->powerState = powerStateOrdinal;
	setAttribute(kIOPowerAttribute, powerStateOrdinal < fState->displayPower ?
	    powerStateOrdinal : fState->displayPower);
	if (powerStateOrdinal == kIOFBPowerStateOff)
		deliverFramebufferNotification(kIOFBNotifyDidPowerOff);
	else
		deliverFramebufferNotification(kIOFBNotifyDidWake);
	return IOPMAckImplied;
}

IOReturn
IOFramebuffer::powerStateDidChangeTo(IOPMPowerFlags, unsigned long, IOService *)
{
	return IOPMAckImplied;
}

IOReturn
IOFramebuffer::message(UInt32 type, IOService *provider, void *argument)
{
	return super::message(type, provider, argument);
}

/* ---- The cursor, for IOHIDSystem ------------------------------------------ */

/* Minkar's window server draws the pointer itself; the framebuffer keeps
 * where it is and whether it shows, and passes it to a driver with a
 * hardware cursor. */

void
IOFramebuffer::hideCursor(void)
{
	fState->cursorVisible = false;
	setCursorState(fState->cursorLoc.x, fState->cursorLoc.y, false);
}

void
IOFramebuffer::showCursor(IOGPoint *cursorLoc, int)
{
	fState->cursorLoc = *cursorLoc;
	fState->cursorVisible = true;
	setCursorState(cursorLoc->x, cursorLoc->y, true);
}

void
IOFramebuffer::moveCursor(IOGPoint *cursorLoc, int)
{
	fState->cursorLoc = *cursorLoc;
	setCursorState(cursorLoc->x, cursorLoc->y, fState->cursorVisible);
}

void
IOFramebuffer::getVBLTime(AbsoluteTime *time, AbsoluteTime *delta)
{
	*time = fState->vblTime;
	*delta = fState->vblDelta;
}

void
IOFramebuffer::getBoundingRect(IOGBounds **bounds)
{
	*bounds = &fState->bounds;
}

/* ---- The console ------------------------------------------------------- */

/* A mode change: the kernel console stops, then draws again; it is given
 * the new geometry only when that changed (setConsoleInfo with the mapping
 * bit makes it map the pixels again). */
static void
consoleModeChange(IOFramebuffer *fb, IOFramebufferState *st)
{
	IOPlatformExpert *pe = fb->getPlatform();
	IODeviceMemory *mem;
	PE_Video v, *info = NULL;

	if (pe == NULL || !st->consoleKnown)
		return;
	mem = fb->getApertureRange(kIOFBSystemAperture);
	if (mem != NULL && st->pixels.bitsPerPixel >= 8) {
		IOPhysicalAddress base = mem->getPhysicalAddress();
		if (base != st->consoleBase || st->pixels.activeWidth != st->consoleWidth ||
		    st->pixels.activeHeight != st->consoleHeight ||
		    st->pixels.bytesPerRow != st->consoleRowBytes) {
			bzero(&v, sizeof(v));
			v.v_baseAddr = (unsigned long)base | 1;		/* map it */
			v.v_rowBytes = st->pixels.bytesPerRow;
			v.v_width = st->pixels.activeWidth;
			v.v_height = st->pixels.activeHeight;
			v.v_depth = st->pixels.bitsPerPixel;
			v.v_display = GRAPHICS_MODE;
			v.v_scale = kPEScaleFactor1x;
			info = &v;
			st->consoleBase = base;
			st->consoleWidth = st->pixels.activeWidth;
			st->consoleHeight = st->pixels.activeHeight;
			st->consoleRowBytes = st->pixels.bytesPerRow;
		}
	}
	OSSafeReleaseNULL(mem);
	pe->setConsoleInfo(info, kPEDisableScreen);
	pe->setConsoleInfo(info, kPEEnableScreen);
}

/* The first window server of the boot takes the screen: the kernel console
 * stops drawing (kPEDisableScreen, with no enable after it), once for the
 * whole system. Later servers do nothing to it (a mode change still stops
 * and restarts it, consoleModeChange); the reference build does the same. */
static bool sConsoleHandedOver;

static void
consoleHandOver(IOFramebuffer *fb, IOFramebufferState *st)
{
	IOPlatformExpert *pe = fb->getPlatform();

	if (pe == NULL || !st->consoleKnown || sConsoleHandedOver)
		return;
	sConsoleHandedOver = true;
	pe->setConsoleInfo(NULL, kPEDisableScreen);
}

/* The console as the driver or the booter left it. */
static void
consoleTakeCurrent(IOFramebuffer *fb, IOFramebufferState *st)
{
	IOPlatformExpert *pe = fb->getPlatform();
	PE_Video v;

	if (pe == NULL || pe->getConsoleInfo(&v) != kIOReturnSuccess)
		return;
	st->consoleBase = (IOPhysicalAddress)(v.v_baseAddr & ~3UL);
	st->consoleWidth = (UInt32)v.v_width;
	st->consoleHeight = (UInt32)v.v_height;
	st->consoleRowBytes = (UInt32)v.v_rowBytes;
	st->consoleKnown = true;
}

/* ---- Configuration ----------------------------------------------------- */

static void
publishNumber(IOService *s, const char *key, unsigned long long value, unsigned bits)
{
	s->setProperty(key, value, bits);
}

static IOReturn
readCurrentConfig(IOFramebuffer *fb, IOFramebufferState *st)
{
	IODisplayModeID mode = 0;
	IOIndex depth = 0;
	IOReturn err;

	err = fb->getCurrentDisplayMode(&mode, &depth);
	if (err != kIOReturnSuccess)
		return err;
	bzero(&st->pixels, sizeof(st->pixels));
	err = fb->getPixelInformation(mode, depth, kIOFBSystemAperture, &st->pixels);
	if (err != kIOReturnSuccess)
		return err;
	st->mode = mode;
	st->depth = depth;
	st->bounds.minx = 0;
	st->bounds.miny = 0;
	st->bounds.maxx = (SInt16)st->pixels.activeWidth;
	st->bounds.maxy = (SInt16)st->pixels.activeHeight;
	return kIOReturnSuccess;
}

static void
publishConfig(IOFramebuffer *fb, IOFramebufferState *st)
{
	IODeviceMemory *mem = fb->getVRAMRange();

	if (mem == NULL)
		mem = fb->getApertureRange(kIOFBSystemAperture);
	if (mem != NULL) {
		publishNumber(fb, kIOFBMemorySizeKey, mem->getLength(), 32);
		mem->release();
	}
}

/* One IODisplayConnect per connection, made once. */
static void
makeConnects(IOFramebuffer *fb, IOFramebufferState *st)
{
	IOItemCount n = fb->getConnectionCount();

	if (st->connects->getCount() != 0)
		return;
	for (IOIndex i = 0; i < (IOIndex)n; i++) {
		IODisplayConnect *c = OSTypeAlloc(IODisplayConnect);
		if (c == NULL)
			break;
		if (!c->initWithConnection(i) || !c->attach(fb)) {
			c->release();
			break;
		}
		st->connects->setObject(c);
		c->registerService();
		c->release();
	}
}

IOReturn
IOFramebuffer::setupForCurrentConfig(void)
{
	IOReturn err;

	if (!fState->configured) {
		err = enableController();
		if (err != kIOReturnSuccess) {
			LOG("%s: enableController failed (0x%x)", getName(), err);
			return err;
		}
	}
	err = readCurrentConfig(this, fState);
	if (err != kIOReturnSuccess) {
		LOG("%s: no current mode (0x%x)", getName(), err);
		return err;
	}
	publishConfig(this, fState);
	if (!fState->configured) {
		consoleTakeCurrent(this, fState);
		fState->configured = true;
		makeConnects(this, fState);
	}
	return kIOReturnSuccess;
}

/* ---- The window server's connection ---------------------------------- */

IOReturn
IOFramebuffer::open(void)
{
	fState->opened = true;
	return kIOReturnSuccess;
}

void
IOFramebuffer::close(void)
{
	fState->opened = false;
}

bool
IOFramebuffer::isConsoleDevice(void)
{
	return false;
}

IOReturn
IOFBServerAttach(IOFramebuffer *fb, IOFramebufferUserClient *client)
{
	IOFramebufferState *st = STATE(fb);
	IOReturn err;

	if (st->server != NULL)
		return kIOReturnExclusiveAccess;
	err = fb->open();
	if (err != kIOReturnSuccess)
		return err;
	st->server = client;
	consoleHandOver(fb, st);
	return kIOReturnSuccess;
}

void
IOFBServerDetach(IOFramebuffer *fb, IOFramebufferUserClient *client)
{
	IOFramebufferState *st = STATE(fb);

	if (st->server != client)
		return;
	st->server = NULL;
	fb->close();
}

IOReturn
IOFBServerSetDisplayMode(IOFramebuffer *fb, IODisplayModeID mode, IOIndex depth)
{
	IOFramebufferState *st = STATE(fb);
	IOReturn err;

	fb->deliverFramebufferNotification(kIOFBNotifyDisplayModeWillChange);
	err = fb->setDisplayMode(mode, depth);
	if (err == kIOReturnSuccess && readCurrentConfig(fb, st) == kIOReturnSuccess) {
		publishConfig(fb, st);
	}
	if (err == kIOReturnSuccess)
		consoleModeChange(fb, st);
	fb->deliverFramebufferNotification(kIOFBNotifyDisplayModeDidChange);
	return err;
}

IOMemoryDescriptor *
IOFBCopyApertureMemory(IOFramebuffer *fb, IOPixelAperture aperture)
{
	return fb->getApertureRange(aperture);
}

void
IOFBSetDisplayPower(IOFramebuffer *fb, unsigned long state)
{
	IOFramebufferState *st = STATE(fb);

	if (state > kIOFBPowerStateOn)
		state = kIOFBPowerStateOn;
	if (st->displayPower == state)
		return;
	st->displayPower = state;
	fb->setAttribute(kIOPowerAttribute, state < st->powerState ? state : st->powerState);
}

/* ---- Notifications ----------------------------------------------------- */

void
IOFramebufferNotifier::remove()
{
	IOFramebuffer *fb = fFramebuffer;

	IOFramebufferState *st = fb != NULL ? STATE(fb) : NULL;

	if (st != NULL) {
		IOLockLock(st->notifyLock);
		unsigned idx = st->notifiers->getNextIndexOfObject(this, 0);
		fEnabled = false;
		if (idx != (unsigned)-1)
			st->notifiers->removeObject(idx);	/* releases */
		IOLockUnlock(st->notifyLock);
	}
}

bool
IOFramebufferNotifier::disable()
{
	bool was = fEnabled;
	fEnabled = false;
	return was;
}

void
IOFramebufferNotifier::enable(bool was)
{
	fEnabled = was;
}

IONotifier *
IOFramebuffer::addFramebufferNotification(IOFramebufferNotificationHandler handler,
    OSObject *self, void *ref)
{
	IOFramebufferNotifier *n = OSTypeAlloc(IOFramebufferNotifier);

	if (n == NULL)
		return NULL;
	if (!n->initNotifier()) {
		n->release();
		return NULL;
	}
	n->fFramebuffer = this;
	n->fHandler = handler;
	n->fTarget = self;
	n->fRef = ref;
	n->fEnabled = true;
	IOLockLock(fState->notifyLock);
	fState->notifiers->setObject(n);	/* the list holds it until remove() */
	IOLockUnlock(fState->notifyLock);
	n->release();
	return n;
}

IOReturn
IOFramebuffer::deliverFramebufferNotification(IOIndex event, void *info)
{
	OSArray *copy;
	IOReturn result = kIOReturnSuccess;

	if (fState == NULL)
		return kIOReturnNotReady;
	IOLockLock(fState->notifyLock);
	copy = OSArray::withArray(fState->notifiers);
	IOLockUnlock(fState->notifyLock);
	if (copy == NULL)
		return kIOReturnNoMemory;
	for (unsigned i = 0; i < copy->getCount(); i++) {
		IOFramebufferNotifier *n = (IOFramebufferNotifier *)copy->getObject(i);
		if (!n->fEnabled || n->fHandler == NULL)
			continue;
		IOReturn r = n->fHandler(n->fTarget, n->fRef, this, event, info);
		if (r != kIOReturnSuccess)
			result = r;
	}
	copy->release();
	return result;
}

IOReturn
IOFramebuffer::connectChangeInterrupt(void)
{
	deliverFramebufferNotification(kIOFBNotifyProbed);
	return kIOReturnSuccess;
}

/* ---- Defaults for what a driver may not implement ---------------------- */

IOReturn IOFramebuffer::enableController(void) { return kIOReturnSuccess; }
IODeviceMemory *IOFramebuffer::getVRAMRange(void) { return NULL; }

IOReturn
IOFramebuffer::setApertureEnable(IOPixelAperture, IOOptionBits)
{
	return kIOReturnSuccess;
}

IOReturn
IOFramebuffer::setDisplayMode(IODisplayModeID, IOIndex)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::setStartupDisplayMode(IODisplayModeID, IOIndex)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::getStartupDisplayMode(IODisplayModeID *displayMode, IOIndex *depth)
{
	return getCurrentDisplayMode(displayMode, depth);
}

IOReturn
IOFramebuffer::validateDetailedTiming(void *, IOByteCount)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::setDetailedTimings(OSArray *)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::setGammaTable(UInt32, UInt32, UInt32, void *)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::setAttribute(IOSelect attribute, uintptr_t)
{
	/* Power needs nothing from a framebuffer that does not manage it. */
	return attribute == kIOPowerAttribute ? kIOReturnSuccess : kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::getAttribute(IOSelect, uintptr_t *)
{
	return kIOReturnUnsupported;
}

IOItemCount IOFramebuffer::getConnectionCount(void) { return 1; }

IOReturn
IOFramebuffer::setAttributeForConnection(IOIndex, IOSelect, uintptr_t)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::getAttributeForConnection(IOIndex connectIndex, IOSelect attribute,
    uintptr_t *value)
{
	/* With no driver to ask, the one connection is enabled. */
	if (connectIndex == 0 && value != NULL && attribute == kConnectionCheckEnable) {
		*value = 1;
		return kIOReturnSuccess;
	}
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::getAppleSense(IOIndex, UInt32 *, UInt32 *, UInt32 *, UInt32 *)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::connectFlags(IOIndex, IODisplayModeID, IOOptionBits *flags)
{
	*flags = kDisplayModeValidFlag | kDisplayModeSafeFlag;
	return kIOReturnSuccess;
}

void IOFramebuffer::setDDCClock(IOIndex, UInt32) {}
void IOFramebuffer::setDDCData(IOIndex, UInt32) {}
bool IOFramebuffer::readDDCClock(IOIndex) { return false; }
bool IOFramebuffer::readDDCData(IOIndex) { return false; }
IOReturn IOFramebuffer::enableDDCRaster(bool) { return kIOReturnSuccess; }
bool IOFramebuffer::hasDDCConnect(IOIndex) { return false; }

IOReturn
IOFramebuffer::getDDCBlock(IOIndex, UInt32, IOSelect, IOOptionBits, UInt8 *, IOByteCount *)
{
	return kIOReturnUnsupported;
}

IOReturn
IOFramebuffer::registerForInterruptType(IOSelect, IOFBInterruptProc, OSObject *, void *,
    void **)
{
	return kIOReturnUnsupported;
}

IOReturn IOFramebuffer::unregisterInterrupt(void *) { return kIOReturnUnsupported; }
IOReturn IOFramebuffer::setInterruptState(void *, UInt32) { return kIOReturnUnsupported; }

IOReturn
IOFramebuffer::getNotificationSemaphore(IOSelect, semaphore_t *)
{
	return kIOReturnUnsupported;
}

IOReturn IOFramebuffer::setCursorImage(void *) { return kIOReturnUnsupported; }
IOReturn IOFramebuffer::setCursorState(SInt32, SInt32, bool) { return kIOReturnUnsupported; }
void IOFramebuffer::flushCursor(void) {}
