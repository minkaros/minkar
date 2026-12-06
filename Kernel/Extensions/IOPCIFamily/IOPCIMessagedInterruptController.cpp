/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The controller of message-signalled interrupts (MSI and MSI-X).
 *
 * The platform expert (IOACPIFamily) makes one for the processor vectors it
 * leaves free, keeps back those the kernel uses (reserveVectors), and sends
 * it every interrupt on its vectors with the processor vector as the
 * source. The vectors of a function are interrupt sources of its nub, after
 * its pin's; each source's specifier is two words: the vector's number here
 * and the source's type (kIOInterruptTypePCIMessaged).
 *
 * The controller is shown in the service plane under the platform expert,
 * with its range ("Base Vector Number", "Vector Count"), how many vectors
 * are left ("MSIFree") and the name sources find it by
 * ("InterruptControllerName").
 *
 * When the last of a function's message sources loses its handler, the
 * function goes back to its pin: MSI (or MSI-X) Enable and the command
 * register's Interrupt Disable are cleared (PCI Local Bus specification
 * 3.0, 6.2.2 and 6.8). A driver that tries messages and then falls back to
 * the pin gets its pin interrupt.
 *
 * Masking: an MSI-X vector and an MSI vector of a function with per-vector
 * masking are masked in the function, which then holds the message and
 * raises it when unmasked (PCI Local Bus specification, 6.8.3.4 and
 * 6.8.2.10). Without masking, a message that comes while the source is
 * disabled is remembered and its handler is called when it is enabled.
 *
 * Written for Minkar in a clean room, from its users in the tree
 * (IOACPIFamily's ACPIPlatformExpert), xnu's IOInterruptController and the
 * PCI Local Bus specification.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOPlatformExpert.h>
#include <IOKit/pci/IOPCIPrivate.h>

#define super IOInterruptController
OSDefineMetaClassAndStructors(IOPCIMessagedInterruptController, IOInterruptController);

#define kMSIControllerName "IOPCIMessagedInterruptController"

bool
IOPCIMessagedInterruptController::init(UInt32 vectorCount, UInt32 firstVector)
{
	size_t words;

	if (!super::init() || vectorCount == 0) {
		return false;
	}
	fFirstVector = firstVector;
	fVectorCount = vectorCount;
	words = (vectorCount + 31) / 32;
	fAllocated = IONew(UInt32, words);
	fPending = IONew(UInt8, vectorCount);
	vectors = IONew(IOInterruptVector, vectorCount);
	fAllocLock = IOSimpleLockAlloc();
	if (fAllocated == NULL || fPending == NULL || vectors == NULL || fAllocLock == NULL) {
		return false;
	}
	bzero(fAllocated, words * sizeof(UInt32));
	bzero(fPending, vectorCount);
	bzero(vectors, vectorCount * sizeof(IOInterruptVector));
	for (UInt32 i = 0; i < vectorCount; i++) {
		vectors[i].interruptLock = IOLockAlloc();
		if (vectors[i].interruptLock == NULL) {
			return false;
		}
	}
	/* The vectors past the end of the last word are not there. */
	for (UInt32 i = vectorCount; i < words * 32; i++) {
		fAllocated[i / 32] |= (1U << (i % 32));
	}

	fName = OSSymbol::withCString(kMSIControllerName);
	if (fName == NULL) {
		return false;
	}
	setName(kMSIControllerName);
	setProperty("InterruptControllerName", fName->getCStringNoCopy());
	setProperty("Base Vector Number", firstVector, 32);
	setProperty("Vector Count", vectorCount, 32);
	updateFree();
	return true;
}

/* "MSIFree": the vectors neither reserved nor given to a function. */
void
IOPCIMessagedInterruptController::updateFree(void)
{
	IOInterruptState is;
	UInt32 count = 0;

	is = IOSimpleLockLockDisableInterrupt(fAllocLock);
	for (UInt32 v = 0; v < fVectorCount; v++) {
		if (!(fAllocated[v / 32] & (1U << (v % 32)))) {
			count++;
		}
	}
	IOSimpleLockUnlockEnableInterrupt(fAllocLock, is);
	setProperty("MSIFree", count, 32);
}

void
IOPCIMessagedInterruptController::publish(IOService * platform)
{
	if (fPublished || platform == NULL) {
		return;
	}
	fPublished = true;
	if (attach(platform)) {
		registerService();
	}
	getPlatform()->registerInterruptController((OSSymbol *)fName, this);
}

void
IOPCIMessagedInterruptController::free(void)
{
	size_t words = (fVectorCount + 31) / 32;

	if (vectors != NULL) {
		for (UInt32 i = 0; i < fVectorCount; i++) {
			if (vectors[i].interruptLock != NULL) {
				IOLockFree(vectors[i].interruptLock);
			}
		}
		IODelete(vectors, IOInterruptVector, fVectorCount);
		vectors = NULL;
	}
	if (fAllocated != NULL) {
		IODelete(fAllocated, UInt32, words);
	}
	if (fPending != NULL) {
		IODelete(fPending, UInt8, fVectorCount);
	}
	if (fAllocLock != NULL) {
		IOSimpleLockFree(fAllocLock);
	}
	OSSafeReleaseNULL(fName);
	super::free();
}

static bool
vectorTaken(const UInt32 * map, UInt32 v)
{
	return (map[v / 32] & (1U << (v % 32))) != 0;
}

static void
setVectors(UInt32 * map, UInt32 first, UInt32 count, bool taken)
{
	for (UInt32 v = first; v < first + count; v++) {
		if (taken) {
			map[v / 32] |= (1U << (v % 32));
		} else {
			map[v / 32] &= ~(1U << (v % 32));
		}
	}
}

bool
IOPCIMessagedInterruptController::reserveVectors(UInt32 first, UInt32 count)
{
	IOInterruptState is;

	if (first >= fVectorCount || count > fVectorCount - first) {
		return false;
	}
	is = IOSimpleLockLockDisableInterrupt(fAllocLock);
	setVectors(fAllocated, first, count, true);
	IOSimpleLockUnlockEnableInterrupt(fAllocLock, is);
	updateFree();
	return true;
}

SInt32
IOPCIMessagedInterruptController::allocateVectors(UInt32 count, bool aligned)
{
	IOInterruptState is;
	SInt32 found = -1;

	if (count == 0 || count > fVectorCount
	    || (aligned && (count & (count - 1)) != 0)) {
		return -1;
	}
	is = IOSimpleLockLockDisableInterrupt(fAllocLock);
	/*
	 * MSI with several messages puts the message number in the low bits
	 * of the data, so the block's processor vectors must be aligned to
	 * its size.
	 */
	for (UInt32 v = 0; v + count <= fVectorCount; v++) {
		UInt32 cpuVector = fFirstVector + v;
		bool free = true;

		if (aligned && (cpuVector & (count - 1))) {
			continue;
		}
		for (UInt32 i = 0; i < count && free; i++) {
			free = !vectorTaken(fAllocated, v + i);
		}
		if (free) {
			setVectors(fAllocated, v, count, true);
			found = (SInt32)v;
			break;
		}
	}
	IOSimpleLockUnlockEnableInterrupt(fAllocLock, is);
	if (found >= 0) {
		updateFree();
	}
	return found;
}

void
IOPCIMessagedInterruptController::deallocateVectors(UInt32 first, UInt32 count)
{
	IOInterruptState is;

	if (first >= fVectorCount || count > fVectorCount - first) {
		return;
	}
	is = IOSimpleLockLockDisableInterrupt(fAllocLock);
	setVectors(fAllocated, first, count, false);
	IOSimpleLockUnlockEnableInterrupt(fAllocLock, is);
	updateFree();
}

/* The function a source of this controller belongs to, and its index there. */
static IOPCIDevice *
deviceOf(IOInterruptVector * vector, UInt32 vectorNumber, UInt32 * index)
{
	IOPCIDevice * device = OSDynamicCast(IOPCIDevice, vector->nub);

	if (device == NULL || device->reserved == NULL) {
		return NULL;
	}
	if (vectorNumber < device->reserved->msiFirstVector
	    || vectorNumber >= device->reserved->msiFirstVector + device->reserved->msiCount) {
		return NULL;
	}
	*index = vectorNumber - device->reserved->msiFirstVector;
	return device;
}

bool
IOPCIMessagedInterruptController::functionHasHandlers(IOPCIDevice * device)
{
	IOPCIDeviceExpansionData * r = device->reserved;

	if (r == NULL || r->msiController != this) {
		return false;
	}
	for (UInt32 v = r->msiFirstVector;
	    v < r->msiFirstVector + r->msiCount && v < fVectorCount; v++) {
		if (vectors[v].interruptRegistered) {
			return true;
		}
	}
	return false;
}

/*
 * xnu masks the vector (disableVectorHard) and forgets its handler; once
 * none of the function's vectors has one, its messages go off and its pin
 * is enabled again.
 */
IOReturn
IOPCIMessagedInterruptController::unregisterInterrupt(IOService * nub, int source)
{
	IOPCIDevice * device = OSDynamicCast(IOPCIDevice, nub);
	IOReturn ret = super::unregisterInterrupt(nub, source);

	if (ret == kIOReturnSuccess && device != NULL && device->reserved != NULL
	    && !functionHasHandlers(device)) {
		device->messagedInterruptEnable(false, 0);
	}
	return ret;
}

IOReturn
IOPCIMessagedInterruptController::getInterruptType(IOService * nub, int source,
    int * interruptType)
{
	IOPCIDevice * device = OSDynamicCast(IOPCIDevice, nub);
	int type = kIOInterruptTypeEdge | kIOInterruptTypePCIMessaged;

	if (interruptType == NULL || nub == NULL || source < 0) {
		return kIOReturnBadArgument;
	}
	if (device != NULL && device->reserved != NULL
	    && device->reserved->msiMode == kMSIModeMSIX) {
		type |= kIOInterruptTypePCIMessagedX;
	}
	*interruptType = type;
	return kIOReturnSuccess;
}

IOInterruptAction
IOPCIMessagedInterruptController::getInterruptHandlerAddress(void)
{
	return OSMemberFunctionCast(IOInterruptAction, this,
	           &IOPCIMessagedInterruptController::handleInterrupt);
}

IOReturn
IOPCIMessagedInterruptController::handleInterrupt(void * refCon, IOService * nub, int source)
{
	UInt32 vectorNumber = ((UInt32)source & 0xFF) - fFirstVector;
	IOInterruptVector * vector;

	(void)refCon;
	(void)nub;
	if (((UInt32)source & 0xFF) < fFirstVector || vectorNumber >= fVectorCount) {
		return kIOReturnSuccess;
	}
	vector = &vectors[vectorNumber];
	vector->interruptActive = 1;
	if (vector->interruptRegistered && !vector->interruptDisabledSoft) {
		vector->handler(vector->target, vector->refCon, vector->nub, vector->source);
	} else if (vector->interruptRegistered) {
		/* Disabled: mask it if the function can, and remember it. */
		fPending[vectorNumber] = 1;
		if (!vector->interruptDisabledHard) {
			vector->interruptDisabledHard = 1;
			disableVectorHard(vectorNumber, vector);
		}
	}
	vector->interruptActive = 0;
	return kIOReturnSuccess;
}

bool
IOPCIMessagedInterruptController::vectorCanBeShared(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector * vector)
{
	(void)vectorNumber;
	(void)vector;
	return false;
}

void
IOPCIMessagedInterruptController::initVector(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector * vector)
{
	(void)vector;
	if ((UInt32)vectorNumber < fVectorCount) {
		fPending[vectorNumber] = 0;
	}
}

void
IOPCIMessagedInterruptController::disableVectorHard(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector * vector)
{
	IOPCIDevice * device;
	UInt32 index;

	if ((UInt32)vectorNumber >= fVectorCount) {
		return;
	}
	device = deviceOf(vector, (UInt32)vectorNumber, &index);
	if (device != NULL) {
		device->messagedInterruptMask(true, index);
	}
}

void
IOPCIMessagedInterruptController::enableVector(IOInterruptVectorNumber vectorNumber,
    IOInterruptVector * vector)
{
	IOPCIDevice * device;
	UInt32 index;
	bool pending;

	if ((UInt32)vectorNumber >= fVectorCount) {
		return;
	}
	device = deviceOf(vector, (UInt32)vectorNumber, &index);
	if (device == NULL) {
		return;
	}
	/* The first enable turns messages on in the function. */
	device->messagedInterruptEnable(true, index);
	device->messagedInterruptMask(false, index);

	/*
	 * A message that came while the source was disabled is not raised
	 * again by a function that cannot mask: call its handler now. A
	 * function that masks holds it and raises it on the unmask above.
	 */
	pending = fPending[vectorNumber] != 0;
	fPending[vectorNumber] = 0;
	if (pending && !device->messagedInterruptCanMask()
	    && vector->interruptRegistered && !vector->interruptDisabledSoft) {
		vector->handler(vector->target, vector->refCon, vector->nub, vector->source);
	}
}
