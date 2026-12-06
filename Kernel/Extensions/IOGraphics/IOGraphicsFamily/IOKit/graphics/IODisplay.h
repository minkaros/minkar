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
 * IODisplay.h: a display attached to a framebuffer's connection.
 *
 * IOFramebuffer creates an IODisplayConnect for each of its connections;
 * an IODisplay driver (AppleDisplay, or AppleBacklightDisplay for a
 * built-in panel with a backlight) attaches to it, reads the display's
 * EDID, publishes what it can set (IODisplayParameters) and sleeps and
 * wakes the display with the display wrangler.
 */

#ifndef _IOKIT_IODISPLAY_H
#define _IOKIT_IODISPLAY_H

#include <IOKit/IOService.h>
#include <IOKit/graphics/IOFramebuffer.h>

class IODisplay;

/* ---- A framebuffer's connection --------------------------------------- */

class IODisplayConnect : public IOService
{
	OSDeclareDefaultStructors(IODisplayConnect);

protected:
	IOIndex		fConnection;

public:
	virtual bool initWithConnection(IOIndex connection);
	virtual IOFramebuffer *getFramebuffer(void);
	virtual IOIndex getConnection(void);
	virtual IOReturn getAttributeForConnection(IOSelect selector, uintptr_t *value);
	virtual IOReturn setAttributeForConnection(IOSelect selector, uintptr_t value);
	virtual void joinPMtree(IOService *driver) APPLE_KEXT_OVERRIDE;
};

/* ---- Something that handles some of a display's parameters ------------ */

class IODisplayParameterHandler : public IOService
{
	OSDeclareAbstractStructors(IODisplayParameterHandler);

public:
	/* Adds the parameters it handles to params (IODisplayParameters). */
	virtual bool setDisplay(IODisplay *display) = 0;
	virtual void displayModeChange(void) = 0;
	virtual bool doIntegerSet(OSDictionary *params, const OSSymbol *paramName,
	    UInt32 value) = 0;
	virtual bool doDataSet(const OSSymbol *paramName, OSData *value) = 0;
	virtual bool doUpdate(void) = 0;
};

/* ---- A display ---------------------------------------------------------- */

/* The display's power states: 0 off, then dark, dim and on. */
enum {
	kIODisplayNumPowerStates	= 4,
	kIODisplayMaxPowerState		= kIODisplayNumPowerStates - 1
};

class IODisplay : public IODisplayParameterHandler
{
	OSDeclareDefaultStructors(IODisplay);

protected:
	IODisplayConnect *		fConnection;
	IOFramebuffer *			fFramebuffer;
	OSDictionary *			fDisplayParams;	/* IODisplayParameters */
	OSArray *			fParameterHandlers;
	IONotifier *			fNotifier;
	unsigned long			fCurrentPowerState;
	IOLock *			fLock;

	static IOReturn framebufferEvent(OSObject *self, void *ref,
	    IOFramebuffer *framebuffer, IOIndex event, void *info);

public:
	/* ---- IOService ---------------------------------------------- */
	virtual IOService *probe(IOService *provider, SInt32 *score) APPLE_KEXT_OVERRIDE;
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void free() APPLE_KEXT_OVERRIDE;
	virtual IOReturn setProperties(OSObject *properties) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setPowerState(unsigned long powerState,
	    IOService *whatDevice) APPLE_KEXT_OVERRIDE;
	virtual unsigned long maxCapabilityForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual unsigned long initialPowerStateForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual unsigned long powerStateForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual IOReturn powerStateDidChangeTo(IOPMPowerFlags capabilities,
	    unsigned long stateNumber, IOService *whatDevice) APPLE_KEXT_OVERRIDE;

	/* ---- The display --------------------------------------------- */
	virtual IODisplayConnect *getConnection(void);
	virtual IOReturn getConnectFlagsForDisplayMode(IODisplayModeID mode, UInt32 *flags);
	virtual IOReturn getGammaTableByIndex(UInt32 *channelCount, UInt32 *dataCount,
	    UInt32 *dataWidth, void **data);
	virtual void initPowerManagement(IOService *provider);
	virtual void dropOneLevel(void);
	virtual void makeDisplayUsable(void);
	virtual IOReturn framebufferEvent(IOFramebuffer *framebuffer, IOIndex event, void *info);

	/* ---- IODisplayParameterHandler: the generic parameters -------- */
	virtual bool setDisplay(IODisplay *display) APPLE_KEXT_OVERRIDE;
	virtual void displayModeChange(void) APPLE_KEXT_OVERRIDE;
	virtual bool doIntegerSet(OSDictionary *params, const OSSymbol *paramName,
	    UInt32 value) APPLE_KEXT_OVERRIDE;
	virtual bool doDataSet(const OSSymbol *paramName, OSData *value) APPLE_KEXT_OVERRIDE;
	virtual bool doUpdate(void) APPLE_KEXT_OVERRIDE;

	/* Adds a handler that owns some parameters (a backlight's). */
	virtual bool addParameterHandler(IODisplayParameterHandler *parameterHandler);
	virtual bool removeParameterHandler(IODisplayParameterHandler *parameterHandler);
	virtual void updateParameters(void);

	/* ---- Helpers for parameter handlers -------------------------- */
	static void addParameter(OSDictionary *params, const OSSymbol *paramName,
	    SInt32 min, SInt32 max);
	static bool setParameter(OSDictionary *params, const OSSymbol *paramName,
	    SInt32 value);
	static OSObject *copyParameter(OSDictionary *params, const OSSymbol *paramName);
	static bool getParameterValue(OSDictionary *params, const OSSymbol *paramName,
	    SInt32 *value, SInt32 *min, SInt32 *max);

	OSMetaClassDeclareReservedUnused(IODisplay, 0);
	OSMetaClassDeclareReservedUnused(IODisplay, 1);
	OSMetaClassDeclareReservedUnused(IODisplay, 2);
	OSMetaClassDeclareReservedUnused(IODisplay, 3);
};

/* ---- A display with a backlight (a built-in panel) --------------------- */

class IOBacklightDisplay : public IODisplay
{
	OSDeclareDefaultStructors(IOBacklightDisplay);

protected:
	SInt32		fMinBrightness;
	SInt32		fMaxBrightness;
	SInt32		fBrightness;	/* the user's level */
	bool		fBrightnessDimmed;

public:
	virtual IOService *probe(IOService *provider, SInt32 *score) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setPowerState(unsigned long powerState,
	    IOService *whatDevice) APPLE_KEXT_OVERRIDE;
	virtual unsigned long maxCapabilityForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual unsigned long initialPowerStateForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual unsigned long powerStateForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual IOReturn powerStateDidChangeTo(IOPMPowerFlags capabilities,
	    unsigned long stateNumber, IOService *whatDevice) APPLE_KEXT_OVERRIDE;
	virtual bool setDisplay(IODisplay *display) APPLE_KEXT_OVERRIDE;
	virtual bool doIntegerSet(OSDictionary *params, const OSSymbol *paramName,
	    UInt32 value) APPLE_KEXT_OVERRIDE;
	virtual bool doUpdate(void) APPLE_KEXT_OVERRIDE;

	/* Sets the backlight through the framebuffer's connection. */
	virtual bool setBrightness(SInt32 value);
};

/* ---- Keys a parameter handler uses ------------------------------------- */

extern const OSSymbol *gIODisplayParametersKey;
extern const OSSymbol *gIODisplayBrightnessKey;
extern const OSSymbol *gIODisplayContrastKey;
extern const OSSymbol *gIODisplayCommitKey;
extern const OSSymbol *gIODisplayValueKey;
extern const OSSymbol *gIODisplayMinValueKey;
extern const OSSymbol *gIODisplayMaxValueKey;

#endif /* ! _IOKIT_IODISPLAY_H */
