/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The I/O APIC interrupt controller (AppleAPIC.cpp).
 *
 * Written for Minkar in a clean room, from the drivers' users (the ACPI
 * platform expert, which publishes the I/O APIC's nub and the devices'
 * interrupt specifiers and passes it the interrupts), IOKit's
 * IOInterruptController and the public description of the 82093AA.
 */

#ifndef _APPLEAPIC_H
#define _APPLEAPIC_H

#include <IOKit/IOInterrupts.h>
#include <IOKit/IOInterruptController.h>
#include <IOKit/IOMemoryDescriptor.h>
#include <IOKit/IOLocks.h>
#include "PICShared.h"

#define AppleAPIC AppleAPICInterruptController

/* Registers, through the index (IOREGSEL) and data (IOWIN) windows. */
#define kIOAPICRegisterSelect   0x00
#define kIOAPICRegisterWindow   0x10
#define kIOAPICID               0x00
#define kIOAPICVersion          0x01
#define kIOAPICRedirection(n)   (0x10 + 2 * (n))        /* low; high is +1 */

/* A redirection table entry. */
struct VectorEntry {
	UInt32 l32;
	UInt32 h32;
};

enum {
	kVectorMask             = 0x000000ff,
	kDeliveryModeMask       = 0x00000700,   /* 0: fixed */
	kDestinationLogical     = 0x00000800,   /* else physical */
	kDeliveryPending        = 0x00001000,
	kPolarityLow            = 0x00002000,   /* else active high */
	kRemoteIRR              = 0x00004000,
	kTriggerLevel           = 0x00008000,   /* else edge */
	kInterruptMasked        = 0x00010000,
	kDestinationShift       = 24,           /* in h32 */
};

class AppleAPIC : public IOInterruptController
{
	OSDeclareDefaultStructors(AppleAPIC);

protected:
	IOMemoryMap        *_map;
	volatile UInt32    *_regs;
	IOSimpleLock       *_regLock;
	UInt32              _pinCount;
	UInt32              _gsiBase;       /* first GSI of this I/O APIC */
	UInt32              _baseVector;    /* processor vector of its pin 0 */
	UInt32              _destination;   /* local APIC ID */
	UInt32              _vectorCount;   /* _gsiBase + _pinCount */
	VectorEntry        *_entries;       /* shadow of the table, by GSI */
	const OSSymbol     *_handleSleepWakeFunction;

	UInt32 readRegister(UInt32 reg);
	void writeRegister(UInt32 reg, UInt32 value);
	bool specifierFor(IOService *nub, int source, UInt32 *gsi, UInt32 *flags);

	void writeVectorEntry(int gsi);
	void writeVectorEntry(int gsi, VectorEntry entry);
	void resetVectorTable(void);
	void prepareForSleep(void);
	void resumeFromSleep(void);
	void dumpRegisters(void);

	virtual void free(void) APPLE_KEXT_OVERRIDE;

public:
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;

	virtual IOReturn registerInterrupt(IOService *nub, int source,
	    void *target, IOInterruptHandler handler,
	    void *refCon) APPLE_KEXT_OVERRIDE;
	virtual IOReturn getInterruptType(IOService *nub, int source,
	    int *interruptType) APPLE_KEXT_OVERRIDE;
	virtual IOInterruptAction getInterruptHandlerAddress(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn handleInterrupt(void *savedState, IOService *nub,
	    int source) APPLE_KEXT_OVERRIDE;

	virtual bool vectorCanBeShared(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector *vector) APPLE_KEXT_OVERRIDE;
	virtual void initVector(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector *vector) APPLE_KEXT_OVERRIDE;
	virtual void disableVectorHard(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector *vector) APPLE_KEXT_OVERRIDE;
	virtual void enableVector(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector *vector) APPLE_KEXT_OVERRIDE;

	virtual IOReturn callPlatformFunction(const OSSymbol *function,
	    bool waitForFunction, void *param1, void *param2, void *param3,
	    void *param4) APPLE_KEXT_OVERRIDE;

	/* Sends the interrupts of a GSI to another local APIC. */
	void setVectorPhysicalDestination(UInt32 gsi, UInt32 apicID);
};

#endif /* _APPLEAPIC_H */
