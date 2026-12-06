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
 * IOBacklightDisplay and AppleBacklightDisplay: a built-in panel whose
 * backlight the framebuffer can set (connection attribute
 * kConnectionMinkarBacklight). It adds the brightness parameter
 * (kIODisplayBrightnessKey) to IODisplayParameters, dims the backlight
 * with the wrangler's dim state and turns it off with display sleep.
 */

#include <IOKit/IOLib.h>
#include <IOKit/graphics/IODisplay.h>
#include <IOKit/graphics/IOGraphicsTypesPrivate.h>
#include "IODisplayWrangler.h"

#undef super
#define super IODisplay
OSDefineMetaClassAndStructors(IOBacklightDisplay, IODisplay);

/* Dimmed: a quarter of the user's level. */
#define kDimDivisor	4

IOService *
IOBacklightDisplay::probe(IOService *provider, SInt32 *score)
{
	IODisplayConnect *connect = OSDynamicCast(IODisplayConnect, provider);
	uintptr_t flags = 0, max = 0;

	if (connect == NULL)
		return NULL;
	if (connect->getAttributeForConnection(kConnectionFlags, &flags) != kIOReturnSuccess ||
	    !(flags & kIOConnectionBuiltIn))
		return NULL;
	if (connect->getAttributeForConnection(kConnectionMinkarBacklight, &max) !=
	    kIOReturnSuccess || max == 0)
		return NULL;
	fMinBrightness = 0;
	fMaxBrightness = (SInt32)max;
	fBrightness = (SInt32)max;
	return super::probe(provider, score);
}

void
IOBacklightDisplay::stop(IOService *provider)
{
	super::stop(provider);
}

bool
IOBacklightDisplay::setBrightness(SInt32 value)
{
	IODisplayConnect *connect = getConnection();

	if (connect == NULL)
		return false;
	if (value < fMinBrightness)
		value = fMinBrightness;
	if (value > fMaxBrightness)
		value = fMaxBrightness;
	return connect->setAttributeForConnection(kConnectionMinkarBacklight,
	    (uintptr_t)value) == kIOReturnSuccess;
}

bool
IOBacklightDisplay::setDisplay(IODisplay *)
{
	addParameter(fDisplayParams, gIODisplayBrightnessKey, fMinBrightness, fMaxBrightness);
	setParameter(fDisplayParams, gIODisplayBrightnessKey, fBrightness);
	return true;
}

bool
IOBacklightDisplay::doIntegerSet(OSDictionary *params, const OSSymbol *paramName, UInt32 value)
{
	if (!paramName->isEqualTo(gIODisplayBrightnessKey))
		return super::doIntegerSet(params, paramName, value);
	fBrightness = (SInt32)value;
	if (fBrightness > fMaxBrightness)
		fBrightness = fMaxBrightness;
	setParameter(params, paramName, fBrightness);
	if (fCurrentPowerState >= kIODisplayMaxPowerState)
		setBrightness(fBrightness);
	return true;
}

bool
IOBacklightDisplay::doUpdate(void)
{
	return true;
}

IOReturn
IOBacklightDisplay::setPowerState(unsigned long powerState, IOService *whatDevice)
{
	return super::setPowerState(powerState, whatDevice);
}

/* With the wrangler: on, the user's level; dim, less; asleep, off. */
IOReturn
IOBacklightDisplay::powerStateDidChangeTo(IOPMPowerFlags capabilities, unsigned long stateNumber,
    IOService *whatDevice)
{
	IOReturn ret = super::powerStateDidChangeTo(capabilities, stateNumber, whatDevice);

	if (whatDevice == NULL || whatDevice != IODisplayWrangler::wrangler())
		return ret;
	if (fCurrentPowerState >= kIODisplayMaxPowerState)
		setBrightness(fBrightness);
	else if (fCurrentPowerState == kIODisplayMaxPowerState - 1)
		setBrightness(fBrightness / kDimDivisor);
	else
		setBrightness(0);
	return ret;
}

unsigned long
IOBacklightDisplay::maxCapabilityForDomainState(IOPMPowerFlags domainState)
{
	return super::maxCapabilityForDomainState(domainState);
}

unsigned long
IOBacklightDisplay::initialPowerStateForDomainState(IOPMPowerFlags domainState)
{
	return super::initialPowerStateForDomainState(domainState);
}

unsigned long
IOBacklightDisplay::powerStateForDomainState(IOPMPowerFlags domainState)
{
	return super::powerStateForDomainState(domainState);
}

/* The class the personality names. */
class AppleBacklightDisplay : public IOBacklightDisplay
{
	OSDeclareDefaultStructors(AppleBacklightDisplay);
};

OSDefineMetaClassAndStructors(AppleBacklightDisplay, IOBacklightDisplay);
