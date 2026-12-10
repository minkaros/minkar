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
 * IODisplayWrangler: the displays' power, for the root domain, IOHIDSystem
 * and the display drivers (IODisplayWrangler.h says what each state is).
 *
 * The idle policy is IOService's idle timer: IOHIDSystem's tickles bring
 * the wrangler to "on"; nextIdleTimeout() says when to step down, so
 * that the displays dim a little before the display sleep time (the root
 * domain's kPMMinutesToDim, pmset's displaysleep) and sleep at it. A
 * display-sleep assertion makes the root domain call setIgnoreIdleTimer,
 * which stops the steps. IORequestIdle (pmset displaysleepnow, the root
 * domain before a demanded sleep) steps down to sleep at once. While the
 * displays sleep the timer is parked; coming back from sleep restarts it
 * (setPowerState), so the displays dim and sleep again after each wake.
 */

#include <IOKit/IOLib.h>
#include <IOKit/pwr_mgt/RootDomain.h>
#include <IOKit/pwr_mgt/IOPMPowerSource.h>
#include "IODisplayWrangler.h"

#define super IOService
OSDefineMetaClassAndStructors(IODisplayWrangler, IOService);

/* How long before the display sleep time the displays dim. */
#define kDimLeadSeconds		16
/* A step of IORequestIdle's descent. */
#define kForcedStepSeconds	1
/* IOService takes larger answers as "use the period". */
#define kNeverSeconds		100000

static IODisplayWrangler *gWrangler;

static IOPMPowerState sPowerStates[kIODisplayWranglerPowerStateCount] = {
	/* 0, 1: not visible to the user (system sleep) */
	{ kIOPMPowerStateVersion1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
	{ kIOPMPowerStateVersion1, 0, 0, kIOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 },
	/* 2: display sleep */
	{ kIOPMPowerStateVersion1, 0, 0, kIOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 },
	/* 3: dim */
	{ kIOPMPowerStateVersion1, kIOPMDeviceUsable, 0, kIOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 },
	/* 4: on; while on, the system does not idle-sleep */
	{ kIOPMPowerStateVersion1, kIOPMDeviceUsable | kIOPMPreventIdleSleep, 0, kIOPMPowerOn,
	  0, 0, 0, 0, 0, 0, 0, 0 },
};

bool
IODisplayWrangler::start(IOService *provider)
{
	if (!super::start(provider))
		return false;
	if (gWrangler != NULL)
		return false;	/* one per system */

	fPowerState = kIODisplayWranglerOnState;
	PMinit();
	provider->joinPMtree(this);
	if (registerPowerDriver(this, sPowerStates, kIODisplayWranglerPowerStateCount) !=
	    kIOReturnSuccess) {
		PMstop();
		return false;
	}
	/* On from the start, as the device's own wish (the reference logs
	 * "DevicePowerState (ps 0, 0->4)"); the idle timer lowers it. */
	changePowerStateToPriv(kIODisplayWranglerOnState);

	gWrangler = this;
	registerService();
	return true;
}

void
IODisplayWrangler::stop(IOService *provider)
{
	if (gWrangler == this)
		gWrangler = NULL;
	PMstop();
	super::stop(provider);
}

IODisplayWrangler *
IODisplayWrangler::wrangler(void)
{
	return gWrangler;
}

unsigned long
IODisplayWrangler::getDisplaysPowerState(void)
{
	return gWrangler != NULL ? gWrangler->fPowerState : kIODisplayWranglerOnState;
}

unsigned long
IODisplayWrangler::initialPowerStateForDomainState(IOPMPowerFlags domainState)
{
	return (domainState & kIOPMPowerOn) ? kIODisplayWranglerOnState : 0;
}

IOReturn
IODisplayWrangler::setPowerState(unsigned long powerStateOrdinal, IOService *)
{
	unsigned long previous = fPowerState;

	if (powerStateOrdinal >= kIODisplayWranglerPowerStateCount)
		return kIOReturnBadArgument;
	fPowerState = powerStateOrdinal;
	if (powerStateOrdinal <= kIODisplayWranglerSleepState && fForceIdle) {
		fForceIdle = false;
		updateIdlePeriod();
	}
	/*
	 * Back from display sleep: the idle timer must start again. While
	 * the displays sleep, nextIdleTimeout() parks it (kNeverSeconds), and
	 * xnu does not restart it when a tickle raises the power
	 * (IOServicePM.cpp, actionPMWorkQueueRetire restarts it only after a
	 * drop), so it would stay parked and the displays would not sleep
	 * again. A new period restarts it (kIOPMRequestTypeSetIdleTimerPeriod),
	 * and that request is served after this change, in the new state.
	 */
	if (previous <= kIODisplayWranglerSleepState &&
	    powerStateOrdinal > kIODisplayWranglerSleepState)
		updateIdlePeriod();
	return IOPMAckImplied;
}

/* Seconds of inactivity before the displays dim; also the idle timer's
 * period, so IOPowerManagement's IdleTimerPeriod shows it. */
SInt32
IODisplayWrangler::dimSeconds(void) const
{
	SInt32 sleepAt = (SInt32)fMinutesToSleep * 60;
	SInt32 lead = sleepAt / 2 < kDimLeadSeconds ? sleepAt / 2 : kDimLeadSeconds;
	return sleepAt - lead;
}

/* The idle timer runs while there is a display sleep time or a forced
 * descent. */
void
IODisplayWrangler::updateIdlePeriod(void)
{
	if (fForceIdle)
		setIdleTimerPeriod(kForcedStepSeconds);
	else if (fMinutesToSleep != 0)
		setIdleTimerPeriod(dimSeconds());
	else
		setIdleTimerPeriod(0);
}

SInt32
IODisplayWrangler::nextIdleTimeout(AbsoluteTime currentTime, AbsoluteTime lastActivity,
    unsigned int powerState)
{
	/* While a rise is still under way xnu passes the old state; the
	 * state setPowerState() has already set is the one to time from. */
	if (fPowerState > powerState)
		powerState = (unsigned int)fPowerState;
	if (fForceIdle)
		return powerState > kIODisplayWranglerSleepState ? kForcedStepSeconds : kNeverSeconds;
	if (fMinutesToSleep == 0 || powerState <= kIODisplayWranglerSleepState)
		return kNeverSeconds;

	uint64_t idleNs;
	AbsoluteTime delta = currentTime;
	SUB_ABSOLUTETIME(&delta, &lastActivity);
	absolutetime_to_nanoseconds(delta, &idleNs);
	SInt32 idle = (SInt32)(idleNs / NSEC_PER_SEC);

	SInt32 sleepAt = (SInt32)fMinutesToSleep * 60;
	SInt32 at = powerState > kIODisplayWranglerDimState ? dimSeconds() : sleepAt;
	return at > idle ? at - idle : 1;
}

/* IOHIDSystem's tickles carry its own codes: any of them is activity. */
bool
IODisplayWrangler::activityTickle(unsigned long, unsigned long)
{
	if (fForceIdle && fPowerState <= kIODisplayWranglerSleepState) {
		fForceIdle = false;
		updateIdlePeriod();
	}
	return super::activityTickle(kIOPMSuperclassPolicy1, kIODisplayWranglerOnState);
}

IOReturn
IODisplayWrangler::setAggressiveness(unsigned long type, unsigned long newLevel)
{
	if (type == kPMMinutesToDim) {
		fMinutesToSleep = (UInt32)newLevel;
		/* A new display sleep time counts as activity: the timer starts
		 * from now with the whole dim time (the reference shows the full
		 * period, not what is left since boot). */
		super::activityTickle(kIOPMSuperclassPolicy1, kIODisplayWranglerOnState);
		updateIdlePeriod();
	}
	return super::setAggressiveness(type, newLevel);
}

/* "IORequestIdle" (any value): the displays sleep now. */
IOReturn
IODisplayWrangler::setProperties(OSObject *properties)
{
	OSDictionary *dict = OSDynamicCast(OSDictionary, properties);

	if (dict == NULL)
		return kIOReturnBadArgument;
	if (dict->getObject("IORequestIdle") == NULL)
		return kIOReturnUnsupported;
	fForceIdle = true;
	updateIdlePeriod();
	return kIOReturnSuccess;
}
