/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The I/O APIC interrupt controller. The ACPI platform expert publishes a
 * nub for each I/O APIC in the MADT ("io-apic@<n>": its registers'
 * physical address, the processor vector of its first pin, which is its
 * first GSI plus kPICBaseVector, and the local APIC to send to), gives
 * every device an interrupt specifier {GSI, trigger and polarity flags},
 * and passes this controller the processor vectors it raises. A GSI is
 * also this controller's vector number, so the processor vector of a GSI
 * is always kPICBaseVector + GSI.
 *
 * Level-triggered lines are masked while their handlers run and unmasked
 * after; the platform expert sends the local APIC's end of interrupt once
 * handleInterrupt returns.
 *
 * Written for Minkar in a clean room, from the drivers' users (the ACPI
 * platform expert), IOKit's IOInterruptController and the public
 * description of the 82093AA.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOPlatformExpert.h>
#include <IOKit/IOService.h>
#include <libkern/c++/OSData.h>
#include "AppleAPIC.h"

#undef  super
#define super IOInterruptController

OSDefineMetaClassAndStructors(AppleAPIC, IOInterruptController);

static UInt32
numberProperty(IOService *nub, const char *key, UInt32 fallback)
{
	OSNumber *n = OSDynamicCast(OSNumber, nub->getProperty(key));

	return n ? n->unsigned32BitValue() : fallback;
}

UInt32
AppleAPIC::readRegister(UInt32 reg)
{
	IOInterruptState is = IOSimpleLockLockDisableInterrupt(_regLock);
	UInt32 value;

	_regs[kIOAPICRegisterSelect / 4] = reg;
	value = _regs[kIOAPICRegisterWindow / 4];
	IOSimpleLockUnlockEnableInterrupt(_regLock, is);
	return value;
}

void
AppleAPIC::writeRegister(UInt32 reg, UInt32 value)
{
	IOInterruptState is = IOSimpleLockLockDisableInterrupt(_regLock);

	_regs[kIOAPICRegisterSelect / 4] = reg;
	_regs[kIOAPICRegisterWindow / 4] = value;
	IOSimpleLockUnlockEnableInterrupt(_regLock, is);
}

bool
AppleAPIC::start(IOService *provider)
{
	IOMemoryDescriptor *md;
	UInt32 address;
	OSSymbol *name;

	if (!super::start(provider)) {
		return false;
	}

	address = numberProperty(provider, "Physical Address", 0);
	_baseVector = numberProperty(provider, "Base Vector Number", kPICBaseVector);
	_destination = numberProperty(provider, "Destination APIC ID", 0);
	if (address == 0 || _baseVector < kPICBaseVector) {
		IOLog("AppleAPIC: %s has no usable address or vector base\n",
		    provider->getName());
		return false;
	}
	_gsiBase = _baseVector - kPICBaseVector;

	_regLock = IOSimpleLockAlloc();
	md = IOMemoryDescriptor::withPhysicalAddress(address, 0x20, kIODirectionInOut);
	if (_regLock == NULL || md == NULL) {
		OSSafeReleaseNULL(md);
		return false;
	}
	_map = md->map(kIOMapInhibitCache);
	md->release();
	if (_map == NULL) {
		return false;
	}
	_regs = (volatile UInt32 *)_map->getVirtualAddress();

	_pinCount = ((readRegister(kIOAPICVersion) >> kIOAPICVersionLastEntryShift) &
	    kIOAPICVersionLastEntryMask) + 1;
	_vectorCount = _gsiBase + _pinCount;

	vectors = (IOInterruptVector *)IOMalloc(_vectorCount * sizeof(IOInterruptVector));
	_entries = (VectorEntry *)IOMalloc(_vectorCount * sizeof(VectorEntry));
	if (vectors == NULL || _entries == NULL) {
		return false;
	}
	bzero(vectors, _vectorCount * sizeof(IOInterruptVector));
	bzero(_entries, _vectorCount * sizeof(VectorEntry));
	for (UInt32 i = 0; i < _vectorCount; i++) {
		vectors[i].interruptLock = IOLockAlloc();
		if (vectors[i].interruptLock == NULL) {
			return false;
		}
	}

#ifdef kHandleSleepWakeFunctionName	/* MINKAR-OWN-INTERFACE: see PICShared.h */
	_handleSleepWakeFunction = OSSymbol::withCString(kHandleSleepWakeFunctionName);
#endif

	resetVectorTable();

	setProperty("Base Vector Number", _baseVector, 32);
	setProperty("Vector Count", _pinCount, 32);

	IOLog("AppleAPIC: %s at 0x%x, %u pins from GSI %u, vectors 0x%x-0x%x\n",
	    provider->getName(), (unsigned)address, (unsigned)_pinCount,
	    (unsigned)_gsiBase, (unsigned)_baseVector,
	    (unsigned)(_baseVector + _pinCount - 1));

	name = OSDynamicCast(OSSymbol, provider->getProperty("InterruptControllerName"));
	if (name != NULL) {
		name->retain();
	} else {
		name = (OSSymbol *)OSSymbol::withCString(provider->getName());
	}
	getPlatform()->registerInterruptController(name, this);
	name->release();

	registerService();
	return true;
}

void
AppleAPIC::free(void)
{
	if (vectors != NULL) {
		for (UInt32 i = 0; i < _vectorCount; i++) {
			if (vectors[i].interruptLock != NULL) {
				IOLockFree(vectors[i].interruptLock);
			}
		}
		IOFree(vectors, _vectorCount * sizeof(IOInterruptVector));
		vectors = NULL;
	}
	if (_entries != NULL) {
		IOFree(_entries, _vectorCount * sizeof(VectorEntry));
		_entries = NULL;
	}
	OSSafeReleaseNULL(_map);
	OSSafeReleaseNULL(_handleSleepWakeFunction);
	if (_regLock != NULL) {
		IOSimpleLockFree(_regLock);
		_regLock = NULL;
	}
	super::free();
}

/* Every pin masked, edge triggered, active high, to the boot processor. */
void
AppleAPIC::resetVectorTable(void)
{
	for (UInt32 gsi = _gsiBase; gsi < _vectorCount; gsi++) {
		_entries[gsi].l32 = ((kPICBaseVector + gsi) & kVectorMask) | kInterruptMasked;
		_entries[gsi].h32 = _destination << kDestinationShift;
		writeVectorEntry(gsi);
	}
}

void
AppleAPIC::writeVectorEntry(int gsi)
{
	writeVectorEntry(gsi, _entries[gsi]);
}

/* The high word first, so that an entry is unmasked only once whole. */
void
AppleAPIC::writeVectorEntry(int gsi, VectorEntry entry)
{
	UInt32 pin = (UInt32)gsi - _gsiBase;

	writeRegister(kIOAPICRedirection(pin) + 1, entry.h32);
	writeRegister(kIOAPICRedirection(pin), entry.l32);
}

void
AppleAPIC::setVectorPhysicalDestination(UInt32 gsi, UInt32 apicID)
{
	if (gsi < _gsiBase || gsi >= _vectorCount) {
		return;
	}
	_entries[gsi].l32 &= ~kDestinationLogical;
	_entries[gsi].h32 = apicID << kDestinationShift;
	writeVectorEntry(gsi);
}

/* The first word read as the GSI: MINKAR-INTERFACE-UNSOURCED-WAITING, see
 * PICShared.h. */
bool
AppleAPIC::specifierFor(IOService *nub, int source, UInt32 *gsi, UInt32 *flags)
{
	OSArray *specs = OSDynamicCast(OSArray, nub->getProperty(gIOInterruptSpecifiersKey));
	OSData *data = specs ? OSDynamicCast(OSData, specs->getObject(source)) : NULL;
	const UInt32 *words;

	if (data == NULL || data->getLength() < sizeof(UInt32)) {
		return false;
	}
	words = (const UInt32 *)data->getBytesNoCopy();
	*gsi = words[0];
	*flags = data->getLength() >= 2 * sizeof(UInt32) ? words[1] : 0;
	return true;
}

/* The specifier's trigger and polarity go into the pin's entry, still
 * masked, before IOInterruptController registers the handler. */
IOReturn
AppleAPIC::registerInterrupt(IOService *nub, int source, void *target,
    IOInterruptHandler handler, void *refCon)
{
	UInt32 gsi, flags;

	if (!specifierFor(nub, source, &gsi, &flags)) {
		return kIOReturnBadArgument;
	}
	if (gsi < _gsiBase || gsi >= _vectorCount) {
		return kIOReturnBadArgument;
	}
	IOLockLock(vectors[gsi].interruptLock);
	if (!vectors[gsi].interruptRegistered) {
		_entries[gsi].l32 &= ~(kTriggerLevel | kPolarityLow);
		if (flags & kInterruptTriggerLevel) {
			_entries[gsi].l32 |= kTriggerLevel;
		}
		if (flags & kInterruptPolarityLow) {
			_entries[gsi].l32 |= kPolarityLow;
		}
		_entries[gsi].l32 |= kInterruptMasked;
		writeVectorEntry(gsi);
	}
	IOLockUnlock(vectors[gsi].interruptLock);

	return super::registerInterrupt(nub, source, target, handler, refCon);
}

IOReturn
AppleAPIC::getInterruptType(IOService *nub, int source, int *interruptType)
{
	UInt32 gsi, flags;

	if (interruptType == NULL || !specifierFor(nub, source, &gsi, &flags)) {
		return kIOReturnBadArgument;
	}
	*interruptType = (flags & kInterruptTriggerLevel) ?
	    kIOInterruptTypeLevel : kIOInterruptTypeEdge;
	return kIOReturnSuccess;
}

IOInterruptAction
AppleAPIC::getInterruptHandlerAddress(void)
{
	return OSMemberFunctionCast(IOInterruptAction, this, &AppleAPIC::handleInterrupt);
}

IOReturn
AppleAPIC::handleInterrupt(void *savedState, IOService *nub, int source)
{
	IOInterruptVector *vector;
	UInt32 gsi = (UInt32)source - kPICBaseVector;
	bool level;

	(void)savedState;
	(void)nub;
	if ((UInt32)source < kPICBaseVector || gsi < _gsiBase || gsi >= _vectorCount) {
		return kIOReturnSuccess;
	}
	vector = &vectors[gsi];
	level = (_entries[gsi].l32 & kTriggerLevel) != 0;

	if (level) {
		disableVectorHard(gsi, vector);
	}
	vector->interruptActive = 1;
	if (!vector->interruptDisabledSoft && vector->interruptRegistered) {
		vector->handler(vector->target, vector->refCon, vector->nub, vector->source);
	}
	if (vector->interruptDisabledSoft) {
		/* Stays off until the driver enables it again. */
		vector->interruptDisabledHard = 1;
		if (!level) {
			disableVectorHard(gsi, vector);
		}
	} else if (level) {
		enableVector(gsi, vector);
	}
	vector->interruptActive = 0;
	return kIOReturnSuccess;
}

bool
AppleAPIC::vectorCanBeShared(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector *vector)
{
	(void)vector;
	return (_entries[vectorNumber].l32 & kTriggerLevel) != 0;
}

void
AppleAPIC::initVector(IOInterruptVectorNumber vectorNumber, IOInterruptVector *vector)
{
	super::initVector(vectorNumber, vector);
}

void
AppleAPIC::disableVectorHard(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector *vector)
{
	(void)vector;
	_entries[vectorNumber].l32 |= kInterruptMasked;
	writeRegister(kIOAPICRedirection((UInt32)vectorNumber - _gsiBase),
	    _entries[vectorNumber].l32);
}

void
AppleAPIC::enableVector(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector *vector)
{
	(void)vector;
	_entries[vectorNumber].l32 &= ~kInterruptMasked;
	writeRegister(kIOAPICRedirection((UInt32)vectorNumber - _gsiBase),
	    _entries[vectorNumber].l32);
}

/* The table is kept in _entries; the hardware may lose it while asleep. */
void
AppleAPIC::prepareForSleep(void)
{
}

void
AppleAPIC::resumeFromSleep(void)
{
	for (UInt32 gsi = _gsiBase; gsi < _vectorCount; gsi++) {
		writeVectorEntry(gsi);
	}
}

void
AppleAPIC::dumpRegisters(void)
{
	kprintf("AppleAPIC: id 0x%08x version 0x%08x\n",
	    (unsigned)readRegister(kIOAPICID), (unsigned)readRegister(kIOAPICVersion));
	for (UInt32 pin = 0; pin < _pinCount; pin++) {
		kprintf("  pin %2u: 0x%08x 0x%08x\n", (unsigned)pin,
		    (unsigned)readRegister(kIOAPICRedirection(pin) + 1),
		    (unsigned)readRegister(kIOAPICRedirection(pin)));
	}
}

IOReturn
AppleAPIC::callPlatformFunction(const OSSymbol *function, bool waitForFunction,
    void *param1, void *param2, void *param3, void *param4)
{
	if (function != NULL && function == _handleSleepWakeFunction) {
		if (param1 != NULL) {
			prepareForSleep();
		} else {
			resumeFromSleep();
		}
		return kIOReturnSuccess;
	}
	return super::callPlatformFunction(function, waitForFunction,
	           param1, param2, param3, param4);
}
