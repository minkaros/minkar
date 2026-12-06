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
 * IODisplayConnect, IODisplay and AppleDisplay (see IODisplay.h).
 *
 * An IODisplay reads its display's EDID through the framebuffer, publishes
 * what identifies the display (IOKit.framework's IODisplayCreateInfoDictionary
 * reads it), keeps IODisplayParameters, and follows the display wrangler's
 * power, passing it to the framebuffer.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOPlatformExpert.h>
#include <libkern/c++/OSContainers.h>
#include <IOKit/graphics/IODisplay.h>
#include <IOKit/graphics/IOGraphicsTypesPrivate.h>
#include "IODisplayWrangler.h"
#include "IOFramebufferUserClient.h"

/* Room for the display's registry path plus the vendor and product. */
#define kPrefsPathLength	512

const OSSymbol *gIODisplayParametersKey;
const OSSymbol *gIODisplayBrightnessKey;
const OSSymbol *gIODisplayContrastKey;
const OSSymbol *gIODisplayCommitKey;
const OSSymbol *gIODisplayValueKey;
const OSSymbol *gIODisplayMinValueKey;
const OSSymbol *gIODisplayMaxValueKey;

static void
makeSymbols(void)
{
	if (gIODisplayParametersKey != NULL)
		return;
	gIODisplayParametersKey = OSSymbol::withCStringNoCopy(kIODisplayParametersKey);
	gIODisplayBrightnessKey = OSSymbol::withCStringNoCopy(kIODisplayBrightnessKey);
	gIODisplayContrastKey = OSSymbol::withCStringNoCopy(kIODisplayContrastKey);
	gIODisplayCommitKey = OSSymbol::withCStringNoCopy(kIODisplayParametersCommitKey);
	gIODisplayValueKey = OSSymbol::withCStringNoCopy(kIODisplayValueKey);
	gIODisplayMinValueKey = OSSymbol::withCStringNoCopy(kIODisplayMinValueKey);
	gIODisplayMaxValueKey = OSSymbol::withCStringNoCopy(kIODisplayMaxValueKey);
}

/* ---- IODisplayConnect -------------------------------------------------- */

#undef super
#define super IOService
OSDefineMetaClassAndStructors(IODisplayConnect, IOService);

bool
IODisplayConnect::initWithConnection(IOIndex connection)
{
	char name[16];

	if (!super::init())
		return false;
	fConnection = connection;
	snprintf(name, sizeof(name), "display%d", (int)connection);
	setName(name);
	return true;
}

IOFramebuffer *
IODisplayConnect::getFramebuffer(void)
{
	return OSDynamicCast(IOFramebuffer, getProvider());
}

IOIndex
IODisplayConnect::getConnection(void)
{
	return fConnection;
}

IOReturn
IODisplayConnect::getAttributeForConnection(IOSelect selector, uintptr_t *value)
{
	IOFramebuffer *fb = getFramebuffer();
	return fb != NULL ? fb->getAttributeForConnection(fConnection, selector, value) :
	    kIOReturnNotAttached;
}

IOReturn
IODisplayConnect::setAttributeForConnection(IOSelect selector, uintptr_t value)
{
	IOFramebuffer *fb = getFramebuffer();
	return fb != NULL ? fb->setAttributeForConnection(fConnection, selector, value) :
	    kIOReturnNotAttached;
}

/* A display joins the power tree under its framebuffer. */
void
IODisplayConnect::joinPMtree(IOService *driver)
{
	IOFramebuffer *fb = getFramebuffer();

	if (fb != NULL)
		fb->addPowerChild(driver);
	else
		super::joinPMtree(driver);
}

/* ---- IODisplayParameterHandler ----------------------------------------- */

OSDefineMetaClassAndAbstractStructors(IODisplayParameterHandler, IOService);

/* ---- IODisplay --------------------------------------------------------- */

#undef super
#define super IODisplayParameterHandler
OSDefineMetaClassAndStructors(IODisplay, IODisplayParameterHandler);
OSMetaClassDefineReservedUnused(IODisplay, 0);
OSMetaClassDefineReservedUnused(IODisplay, 1);
OSMetaClassDefineReservedUnused(IODisplay, 2);
OSMetaClassDefineReservedUnused(IODisplay, 3);

/* The display's power states: off, dark (display sleep), dim, on. */
static IOPMPowerState sDisplayPowerStates[kIODisplayNumPowerStates] = {
	{ kIOPMPowerStateVersion1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
	{ kIOPMPowerStateVersion1, 0, 0, kIOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 },
	{ kIOPMPowerStateVersion1, kIOPMDeviceUsable, 0, kIOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 },
	{ kIOPMPowerStateVersion1, kIOPMDeviceUsable | kIOPMMaxPerformance, 0, kIOPMPowerOn,
	  0, 0, 0, 0, 0, 0, 0, 0 },
};

IOService *
IODisplay::probe(IOService *provider, SInt32 *score)
{
	IODisplayConnect *connect = OSDynamicCast(IODisplayConnect, provider);
	uintptr_t enabled = 1;

	if (connect == NULL)
		return NULL;
	/* A connection with nothing on it has no display. */
	if (connect->getAttributeForConnection(kConnectionCheckEnable, &enabled) ==
	    kIOReturnSuccess && enabled == 0)
		return NULL;
	return super::probe(provider, score);
}

/* The EDID: the base block, then the extensions it announces. */
static OSData *
readEDID(IOFramebuffer *fb, IOIndex connection)
{
	UInt8 block[128];
	IOByteCount length;
	OSData *edid = NULL;
	unsigned blocks = 1;

	if (!fb->hasDDCConnect(connection))
		return NULL;
	for (unsigned i = 0; i < blocks && i < 8; i++) {
		length = sizeof(block);
		bzero(block, sizeof(block));
		if (fb->getDDCBlock(connection, i + 1, kIODDCBlockTypeEDID, 0, block,
		    &length) != kIOReturnSuccess || length < sizeof(block))
			break;
		if (i == 0) {
			static const UInt8 header[8] = { 0, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0 };
			if (memcmp(block, header, sizeof(header)) != 0)
				break;
			blocks = 1 + block[126];
			edid = OSData::withCapacity(blocks * 128);
			if (edid == NULL)
				break;
		}
		edid->appendBytes(block, sizeof(block));
	}
	return edid;
}

/* Vendor and product from the EDID (bytes 8-11), as numbers. */
static void
publishIdentity(IODisplay *display, OSData *edid)
{
	UInt32 vendor = kDisplayVendorIDUnknown;
	UInt32 product = kDisplayProductIDGeneric;
	UInt32 serial = 0;

	if (edid != NULL && edid->getLength() >= 128) {
		const UInt8 *p = (const UInt8 *)edid->getBytesNoCopy();
		vendor = (UInt32)(p[8] << 8 | p[9]);
		product = (UInt32)(p[10] | p[11] << 8);
		serial = (UInt32)(p[12] | p[13] << 8 | p[14] << 16 | (UInt32)p[15] << 24);
		display->setProperty(kIODisplayEDIDKey, edid);
	}
	display->setProperty(kDisplayVendorID, vendor, 32);
	display->setProperty(kDisplayProductID, product, 32);
	display->setProperty(kDisplaySerialNumber, serial, 32);
}

/* Where the display's preferences are kept: its path in the service
 * plane, then vendor and product in hex. */
static void
publishPrefsKey(IODisplay *display)
{
	char *path = (char *)IOMallocZeroData(kPrefsPathLength);
	int len = kPrefsPathLength;
	OSNumber *vendor = OSDynamicCast(OSNumber, display->getProperty(kDisplayVendorID));
	OSNumber *product = OSDynamicCast(OSNumber, display->getProperty(kDisplayProductID));

	if (path == NULL)
		return;
	if (display->getPath(path, &len, gIOServicePlane)) {
		size_t used = strnlen(path, kPrefsPathLength);
		snprintf(path + used, kPrefsPathLength - used, "-%x-%x",
		    vendor != NULL ? vendor->unsigned32BitValue() : 0,
		    product != NULL ? product->unsigned32BitValue() : 0);
		display->setProperty(kIODisplayPrefKeyKey, path);
	}
	IOFreeData(path, kPrefsPathLength);
}

bool
IODisplay::start(IOService *provider)
{
	makeSymbols();
	if (!super::start(provider))
		return false;
	fConnection = OSDynamicCast(IODisplayConnect, provider);
	fFramebuffer = fConnection != NULL ? fConnection->getFramebuffer() : NULL;
	if (fFramebuffer == NULL)
		return false;
	fLock = IOLockAlloc();
	fParameterHandlers = OSArray::withCapacity(2);
	fDisplayParams = OSDictionary::withCapacity(4);
	if (fLock == NULL || fParameterHandlers == NULL || fDisplayParams == NULL)
		return false;

	OSData *edid = readEDID(fFramebuffer, fConnection->getConnection());
	publishIdentity(this, edid);
	OSSafeReleaseNULL(edid);

	UInt32 flags = 0;
	setProperty(kIODisplayConnectFlagsKey, &flags, sizeof(flags));

	addParameterHandler(this);
	updateParameters();

	publishPrefsKey(this);	/* attached by now: the path is known */
	fNotifier = fFramebuffer->addFramebufferNotification(&IODisplay::framebufferEvent,
	    this, NULL);
	initPowerManagement(provider);
	registerService();
	return true;
}

void
IODisplay::stop(IOService *provider)
{
	if (fNotifier != NULL) {
		fNotifier->remove();
		fNotifier = NULL;
	}
	IODisplayWrangler *w = IODisplayWrangler::wrangler();
	if (w != NULL)
		w->deRegisterInterestedDriver(this);
	PMstop();
	super::stop(provider);
}

void
IODisplay::free()
{
	OSSafeReleaseNULL(fDisplayParams);
	OSSafeReleaseNULL(fParameterHandlers);
	if (fLock != NULL)
		IOLockFree(fLock);
	super::free();
}

IODisplayConnect *
IODisplay::getConnection(void)
{
	return fConnection;
}

IOReturn
IODisplay::getConnectFlagsForDisplayMode(IODisplayModeID mode, UInt32 *flags)
{
	IOOptionBits f = 0;
	IOReturn err = fFramebuffer->connectFlags(fConnection->getConnection(), mode, &f);
	*flags = f;
	return err;
}

IOReturn
IODisplay::getGammaTableByIndex(UInt32 *, UInt32 *, UInt32 *, void **)
{
	return kIOReturnUnsupported;
}

/* ---- Power: the display follows the wrangler --------------------------- */

void
IODisplay::initPowerManagement(IOService *provider)
{
	PMinit();
	provider->joinPMtree(this);
	registerPowerDriver(this, sDisplayPowerStates, kIODisplayNumPowerStates);
	fCurrentPowerState = 0;

	IODisplayWrangler *w = IODisplayWrangler::wrangler();
	if (w != NULL)
		w->registerInterestedDriver(this);
}

/* The wrangler's states (0-4) to the display's (0-3). */
static unsigned long
displayStateForWrangler(unsigned long w)
{
	if (w >= kIODisplayWranglerOnState)
		return 3;
	if (w == kIODisplayWranglerDimState)
		return 2;
	return w == kIODisplayWranglerSleepState ? 1 : 0;
}

IOReturn
IODisplay::setPowerState(unsigned long powerState, IOService *whatDevice)
{
	/* The power tree's state follows the framebuffer's, which has no
	 * states of its own; what reaches the screen follows the wrangler
	 * (powerStateDidChangeTo). */
	(void)whatDevice;
	return powerState < kIODisplayNumPowerStates ? IOPMAckImplied : kIOReturnBadArgument;
}

unsigned long
IODisplay::maxCapabilityForDomainState(IOPMPowerFlags domainState)
{
	return (domainState & kIOPMPowerOn) ? kIODisplayMaxPowerState : 0;
}

unsigned long
IODisplay::initialPowerStateForDomainState(IOPMPowerFlags domainState)
{
	return (domainState & kIOPMPowerOn) ?
	    displayStateForWrangler(IODisplayWrangler::getDisplaysPowerState()) : 0;
}

unsigned long
IODisplay::powerStateForDomainState(IOPMPowerFlags domainState)
{
	return initialPowerStateForDomainState(domainState);
}

/* The wrangler changed: the display follows. */
IOReturn
IODisplay::powerStateDidChangeTo(IOPMPowerFlags, unsigned long stateNumber,
    IOService *whatDevice)
{
	if (whatDevice == NULL || whatDevice != IODisplayWrangler::wrangler())
		return IOPMAckImplied;
	unsigned long state = displayStateForWrangler(stateNumber);
	fCurrentPowerState = state;
	/* To the framebuffer: off, dim, on (kIOFBPowerState*). */
	IOFBSetDisplayPower(fFramebuffer, state >= 3 ? kIOFBPowerStateOn :
	    state == 2 ? kIOFBPowerStateDim : kIOFBPowerStateOff);
	return IOPMAckImplied;
}

void
IODisplay::dropOneLevel(void)
{
	if (fCurrentPowerState > 0)
		changePowerStateToPriv(fCurrentPowerState - 1);
}

void
IODisplay::makeDisplayUsable(void)
{
	changePowerStateToPriv(kIODisplayMaxPowerState);
}

/* ---- Framebuffer events ------------------------------------------------- */

IOReturn
IODisplay::framebufferEvent(OSObject *self, void *, IOFramebuffer *framebuffer,
    IOIndex event, void *info)
{
	IODisplay *display = OSDynamicCast(IODisplay, self);
	return display != NULL ? display->framebufferEvent(framebuffer, event, info) :
	    kIOReturnSuccess;
}

IOReturn
IODisplay::framebufferEvent(IOFramebuffer *, IOIndex event, void *)
{
	if (event == kIOFBNotifyDisplayModeDidChange) {
		IOLockLock(fLock);
		for (unsigned i = 0; i < fParameterHandlers->getCount(); i++) {
			IODisplayParameterHandler *h =
			    (IODisplayParameterHandler *)fParameterHandlers->getObject(i);
			h->displayModeChange();
		}
		IOLockUnlock(fLock);
	}
	return kIOReturnSuccess;
}

/* ---- Parameters ---------------------------------------------------------- */

void
IODisplay::addParameter(OSDictionary *params, const OSSymbol *paramName, SInt32 min,
    SInt32 max)
{
	OSDictionary *p = OSDictionary::withCapacity(3);
	OSNumber *n;

	if (p == NULL)
		return;
	n = OSNumber::withNumber((UInt32)min, 32);
	p->setObject(gIODisplayMinValueKey, n);
	OSSafeReleaseNULL(n);
	n = OSNumber::withNumber((UInt32)max, 32);
	p->setObject(gIODisplayMaxValueKey, n);
	OSSafeReleaseNULL(n);
	n = OSNumber::withNumber((UInt32)min, 32);
	p->setObject(gIODisplayValueKey, n);
	OSSafeReleaseNULL(n);
	params->setObject(paramName, p);
	p->release();
}

bool
IODisplay::setParameter(OSDictionary *params, const OSSymbol *paramName, SInt32 value)
{
	OSDictionary *p = OSDynamicCast(OSDictionary, params->getObject(paramName));
	OSNumber *n;

	if (p == NULL)
		return false;
	OSDictionary *copy = OSDictionary::withDictionary(p);
	if (copy == NULL)
		return false;
	n = OSNumber::withNumber((UInt32)value, 32);
	copy->setObject(gIODisplayValueKey, n);
	OSSafeReleaseNULL(n);
	params->setObject(paramName, copy);
	copy->release();
	return true;
}

OSObject *
IODisplay::copyParameter(OSDictionary *params, const OSSymbol *paramName)
{
	OSObject *o = params->getObject(paramName);
	if (o != NULL)
		o->retain();
	return o;
}

bool
IODisplay::getParameterValue(OSDictionary *params, const OSSymbol *paramName, SInt32 *value,
    SInt32 *min, SInt32 *max)
{
	OSDictionary *p = OSDynamicCast(OSDictionary, params->getObject(paramName));
	OSNumber *n;

	if (p == NULL)
		return false;
	if (value != NULL && (n = OSDynamicCast(OSNumber, p->getObject(gIODisplayValueKey))))
		*value = (SInt32)n->unsigned32BitValue();
	if (min != NULL && (n = OSDynamicCast(OSNumber, p->getObject(gIODisplayMinValueKey))))
		*min = (SInt32)n->unsigned32BitValue();
	if (max != NULL && (n = OSDynamicCast(OSNumber, p->getObject(gIODisplayMaxValueKey))))
		*max = (SInt32)n->unsigned32BitValue();
	return true;
}

bool
IODisplay::addParameterHandler(IODisplayParameterHandler *parameterHandler)
{
	IOLockLock(fLock);
	bool ok = fParameterHandlers->setObject(parameterHandler);
	IOLockUnlock(fLock);
	updateParameters();
	return ok;
}

bool
IODisplay::removeParameterHandler(IODisplayParameterHandler *parameterHandler)
{
	IOLockLock(fLock);
	unsigned idx = fParameterHandlers->getNextIndexOfObject(parameterHandler, 0);
	if (idx != (unsigned)-1)
		fParameterHandlers->removeObject(idx);
	IOLockUnlock(fLock);
	updateParameters();
	return idx != (unsigned)-1;
}

/* IODisplayParameters: the handlers' parameters, gathered again. */
void
IODisplay::updateParameters(void)
{
	OSDictionary *params = OSDictionary::withCapacity(4);

	if (params == NULL)
		return;
	IOLockLock(fLock);
	for (unsigned i = 0; i < fParameterHandlers->getCount(); i++) {
		IODisplayParameterHandler *h =
		    (IODisplayParameterHandler *)fParameterHandlers->getObject(i);
		h->setDisplay(this);	/* adds its own to fDisplayParams */
	}
	params->merge(fDisplayParams);
	IOLockUnlock(fLock);
	if (params->getCount() != 0)
		setProperty(gIODisplayParametersKey, params);
	else
		removeProperty(gIODisplayParametersKey);
	params->release();
}

/* The generic display has no parameters of its own. */
bool IODisplay::setDisplay(IODisplay *) { return true; }
void IODisplay::displayModeChange(void) {}
bool IODisplay::doIntegerSet(OSDictionary *, const OSSymbol *, UInt32) { return false; }
bool IODisplay::doDataSet(const OSSymbol *, OSData *) { return false; }
bool IODisplay::doUpdate(void) { return true; }

/* IODisplayParameters from IOKit.framework's IODisplaySetParameters: each
 * value goes to the handler that owns it; "commit" lets them save. */
IOReturn
IODisplay::setProperties(OSObject *properties)
{
	OSDictionary *dict = OSDynamicCast(OSDictionary, properties);
	OSDictionary *values;
	bool handled = false;

	if (dict == NULL)
		return kIOReturnBadArgument;
	values = OSDynamicCast(OSDictionary, dict->getObject(gIODisplayParametersKey));
	if (values == NULL)
		return super::setProperties(properties);

	IOLockLock(fLock);
	OSCollectionIterator *it = OSCollectionIterator::withCollection(values);
	const OSSymbol *key;
	while (it != NULL && (key = (const OSSymbol *)it->getNextObject()) != NULL) {
		if (key->isEqualTo(gIODisplayCommitKey))
			continue;
		OSNumber *num = OSDynamicCast(OSNumber, values->getObject(key));
		OSData *data = OSDynamicCast(OSData, values->getObject(key));
		for (unsigned i = 0; i < fParameterHandlers->getCount(); i++) {
			IODisplayParameterHandler *h =
			    (IODisplayParameterHandler *)fParameterHandlers->getObject(i);
			if (num != NULL && h->doIntegerSet(fDisplayParams, key,
			    num->unsigned32BitValue()))
				handled = true;
			else if (data != NULL && h->doDataSet(key, data))
				handled = true;
		}
	}
	OSSafeReleaseNULL(it);
	for (unsigned i = 0; i < fParameterHandlers->getCount(); i++)
		((IODisplayParameterHandler *)fParameterHandlers->getObject(i))->doUpdate();
	IOLockUnlock(fLock);
	updateParameters();
	return handled ? kIOReturnSuccess : kIOReturnUnsupported;
}

/* ---- AppleDisplay: the generic external display -------------------------- */

class AppleDisplay : public IODisplay
{
	OSDeclareDefaultStructors(AppleDisplay);
};

OSDefineMetaClassAndStructors(AppleDisplay, IODisplay);
