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
 * IODisplayWrangler: the one service that stands for all the displays in
 * power management. The root domain and IOHIDSystem find it by class
 * name; user activity tickles it; when idle it lowers its power through
 * dim to sleep, and the displays and framebuffers follow it.
 *
 * Its power states (the root domain's kWranglerPowerState*): 0 and 1 not
 * visible to the user, 2 display sleep, 3 dim, 4 on.
 */

#ifndef _IODISPLAYWRANGLER_H
#define _IODISPLAYWRANGLER_H

#include <IOKit/IOService.h>


enum {
	kIODisplayWranglerPowerStateCount	= 5,
	kIODisplayWranglerSleepState		= 2,
	kIODisplayWranglerDimState		= 3,
	kIODisplayWranglerOnState		= 4
};

class IODisplayWrangler : public IOService
{
	OSDeclareDefaultStructors(IODisplayWrangler);

	UInt32			fMinutesToSleep;	/* kPMMinutesToDim; 0 never */
	bool			fForceIdle;		/* IORequestIdle: sleep now */
	unsigned long		fPowerState;

	void updateIdlePeriod(void);
	SInt32 dimSeconds(void) const;

public:
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;

	virtual IOReturn setProperties(OSObject *properties) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setAggressiveness(unsigned long type,
	    unsigned long newLevel) APPLE_KEXT_OVERRIDE;
	virtual bool activityTickle(unsigned long type,
	    unsigned long stateNumber = 0) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setPowerState(unsigned long powerStateOrdinal,
	    IOService *whatDevice) APPLE_KEXT_OVERRIDE;
	virtual unsigned long initialPowerStateForDomainState(IOPMPowerFlags domainState) APPLE_KEXT_OVERRIDE;
	virtual SInt32 nextIdleTimeout(AbsoluteTime currentTime, AbsoluteTime lastActivity,
	    unsigned int powerState) APPLE_KEXT_OVERRIDE;

	/* The one wrangler, once started. */
	static IODisplayWrangler *wrangler(void);

	/* The power state the displays should be in now (0 to 4). */
	static unsigned long getDisplaysPowerState(void);
};

#endif /* ! _IODISPLAYWRANGLER_H */
