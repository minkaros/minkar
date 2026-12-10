/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * IOPCIDevice: the nub of one PCI function (IOKit/pci/IOPCIDevice.h).
 *
 * The configurator makes the nub in the device tree plane; the bridge of
 * its bus publishes it (IOPCIBridge::publishNub), which sets `parent' and
 * `space'. Configuration cycles go through the bridge. Message-signalled
 * interrupts: setupMessagedInterrupts makes every entry of the function's
 * MSI capability (one message) or MSI-X table (its Table Size, PCI Local
 * Bus specification 3.0, 6.8.2.3) an interrupt source of the nub, after
 * its pin's. An entry gets a vector of the platform's
 * IOPCIMessagedInterruptController, and its message, only when a driver
 * registers a handler on its source, and gives it back when the handler
 * is unregistered (messagedVectorAssign, messagedVectorRelease), so the
 * controller's vectors go only to the sources drivers use. MSI is left
 * off until a driver enables a source. MSI-X is turned on at once, with
 * every entry masked, because a function may tie its entries to its
 * queues when the driver creates them, before the driver registers a
 * handler (QEMU's NVMe controller does); a masked entry sends nothing
 * (6.8.2.9), and its message is written while it is still masked.
 * Registering the pin source while no message source has a handler turns
 * the messages off, and so does unregistering the last message source
 * (IOPCIMessagedInterruptController::unregisterInterrupt), so the pin is
 * the function's interrupt again.
 *
 * Written for Minkar in a clean room, from the users of IOPCIDevice in the
 * tree, the PCI Local Bus specification (configuration header,
 * capabilities list, MSI and MSI-X), the PCI Express Base specification
 * (extended capabilities) and the PCI Bus Power Management Interface
 * specification.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOPlatformExpert.h>
#include <IOKit/IODeviceTreeSupport.h>
#include <IOKit/pci/IOPCIPrivate.h>

#define super IOService
OSDefineMetaClassAndStructors(IOPCIDevice, IOService);
OSMetaClassDefineReservedUnused(IOPCIDevice, 0);
OSMetaClassDefineReservedUnused(IOPCIDevice, 1);
OSMetaClassDefineReservedUnused(IOPCIDevice, 2);
OSMetaClassDefineReservedUnused(IOPCIDevice, 3);
OSMetaClassDefineReservedUnused(IOPCIDevice, 4);
OSMetaClassDefineReservedUnused(IOPCIDevice, 5);
OSMetaClassDefineReservedUnused(IOPCIDevice, 6);
OSMetaClassDefineReservedUnused(IOPCIDevice, 7);
OSMetaClassDefineReservedUnused(IOPCIDevice, 8);
OSMetaClassDefineReservedUnused(IOPCIDevice, 9);
OSMetaClassDefineReservedUnused(IOPCIDevice, 10);
OSMetaClassDefineReservedUnused(IOPCIDevice, 11);
OSMetaClassDefineReservedUnused(IOPCIDevice, 12);
OSMetaClassDefineReservedUnused(IOPCIDevice, 13);
OSMetaClassDefineReservedUnused(IOPCIDevice, 14);
OSMetaClassDefineReservedUnused(IOPCIDevice, 15);

/* The command register's bits the family manages. */
enum {
	kCommandIO           = kIOPCICommandIOSpace,
	kCommandMemory       = kIOPCICommandMemorySpace,
	kCommandBusMaster    = kIOPCICommandBusMaster,
	kCommandINTxDisable  = kIOPCICommandInterruptDisable
};

/* MSI capability (PCI Local Bus specification 6.8.1). */
enum {
	kMSIControl          = 0x02,
	kMSIAddressLow       = 0x04,
	kMSIAddressHigh      = 0x08,   /* 64-bit capable only */
	kMSIControlEnable    = 0x0001,
	kMSIControlMMEMask   = 0x0070,
	kMSIControl64Bit     = 0x0080,
	kMSIControlMaskable  = 0x0100
};

/* MSI-X capability and table (6.8.2). */
enum {
	kMSIXControl          = 0x02,
	kMSIXTable            = 0x04,
	kMSIXPending          = 0x08,
	kMSIXControlEnable    = 0x8000,
	kMSIXControlFuncMask  = 0x4000,
	kMSIXControlSizeMask  = 0x07FF,
	kMSIXBIRMask          = 0x7,
	kMSIXEntrySize        = 16,
	kMSIXEntryAddressLow  = 0,
	kMSIXEntryAddressHigh = 4,
	kMSIXEntryData        = 8,
	kMSIXEntryControl     = 12,
	kMSIXEntryMasked      = 0x1
};

/* PCI power management capability (PCI Bus PM Interface specification 3.2). */
enum {
	kPMCapabilities = 0x02,
	kPMControl      = 0x04
};

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

bool
IOPCIDevice::initReserved(void)
{
	if (reserved != NULL) {
		return true;
	}
	reserved = IONew(IOPCIDeviceExpansionData, 1);
	if (reserved == NULL) {
		return false;
	}
	bzero(reserved, sizeof(*reserved));
	reserved->lock = IOSimpleLockAlloc();
	reserved->msiLock = IOLockAlloc();
	return reserved->lock != NULL && reserved->msiLock != NULL;
}

bool
IOPCIDevice::init(OSDictionary * propTable)
{
	return super::init(propTable) && initReserved();
}

bool
IOPCIDevice::init(IORegistryEntry * from, const IORegistryPlane * inPlane)
{
	return super::init(from, inPlane) && initReserved();
}

void
IOPCIDevice::free(void)
{
	if (reserved != NULL) {
		if (reserved->msiVectors != NULL) {
			for (UInt32 i = 0; i < reserved->msiEntries; i++) {
				if (reserved->msiVectors[i] != kIOPCIMessagedNoVector
				    && reserved->msiController != NULL) {
					reserved->msiController->deallocateVectors(
						reserved->msiVectors[i], 1);
				}
			}
			IODelete(reserved->msiVectors, UInt32, reserved->msiEntries);
		}
		OSSafeReleaseNULL(reserved->msixTable);
		OSSafeReleaseNULL(reserved->msixPending);
		if (reserved->lock != NULL) {
			IOSimpleLockFree(reserved->lock);
		}
		if (reserved->msiLock != NULL) {
			IOLockFree(reserved->msiLock);
		}
		IODelete(reserved, IOPCIDeviceExpansionData, 1);
		reserved = NULL;
	}
	super::free();
}

/*
 * Power: off, doze, on and paused (kIOPCIDevice*State). Each state's
 * output is what a driver's state must ask for to be chosen in it: on
 * gives kIOPMPowerOn, doze kIOPMSoftSleep and paused kIOPMConfigRetained
 * (IOPCIFamily/pause.rtf). Paused is ordered between doze and on. The
 * function is on when the nub is made, so on is also the initial state,
 * entered without a call to setPowerState.
 *
 * A nub asks for its highest state until it has power children
 * (temporaryPowerClampOn); after that its driver decides.
 */
IOPMPowerState gIOPCIPowerStates[kIOPCIDevicePowerStateCount] = {
	/* off */
	{ kIOPMPowerStateVersion2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
	/* doze */
	{ kIOPMPowerStateVersion2, 0, kIOPMSoftSleep, kIOPMSoftSleep, 0, 1, 0, 0, 0, 0, 0, 0 },
	/* on */
	{ kIOPMPowerStateVersion2, kIOPMPowerOn | kIOPMInitialDeviceState, kIOPMPowerOn,
	  kIOPMPowerOn, 0, 3, 0, 0, 0, 0, 0, 0 },
	/* paused */
	{ kIOPMPowerStateVersion2, kIOPMConfigRetained, kIOPMConfigRetained,
	  kIOPMPowerOn, 0, 2, 0, 0, 0, 0, 0, 0 }
};

bool
IOPCIDevice::attach(IOService * provider)
{
	if (!super::attach(provider)) {
		return false;
	}
	PMinit();
	provider->joinPMtree(this);
	registerPowerDriver(this, gIOPCIPowerStates, kIOPCIDevicePowerStateCount);
	temporaryPowerClampOn();
	return true;
}

void
IOPCIDevice::detach(IOService * provider)
{
	PMstop();
	super::detach(provider);
}

IOReturn
IOPCIDevice::setPowerState(unsigned long state, IOService * whatDevice)
{
	(void)whatDevice;
	if (parent == NULL) {
		return IOPMAckImplied;
	}
	switch (state) {
	case kIOPCIDeviceOffState:
	case kIOPCIDeviceDozeState:
		/* The function may lose power: keep its header. */
		saveDeviceState(0);
		break;
	case kIOPCIDeviceOnState:
		if (reserved->stateSaved) {
			restoreDeviceState(0);
		}
		break;
	default:
		/* Paused: the function keeps power and configuration. */
		break;
	}
	return IOPMAckImplied;
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

bool
IOPCIDevice::matchPropertyTable(OSDictionary * table, SInt32 * score)
{
	return parent != NULL && parent->matchNubWithPropertyTable(this, table, score);
}

bool
IOPCIDevice::compareName(OSString * name, OSString ** matched) const
{
	return parent != NULL && parent->compareNubName(this, name, matched);
}

IOService *
IOPCIDevice::matchLocation(IOService * client)
{
	(void)client;
	return this;
}

IOReturn
IOPCIDevice::getResources(void)
{
	return parent != NULL ? parent->getNubResources(this) : kIOReturnNotReady;
}

IOReturn
IOPCIDevice::relocate(bool paused)
{
	(void)paused;
	removeProperty(kIOPCIDeviceMemoryArrayKey);
	return getResources();
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Configuration space
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

UInt32
IOPCIDevice::configRead32(IOPCIAddressSpace where, UInt8 offset)
{
	return parent != NULL ? parent->configRead32(where, offset) : 0xFFFFFFFF;
}

void
IOPCIDevice::configWrite32(IOPCIAddressSpace where, UInt8 offset, UInt32 data)
{
	if (parent != NULL) {
		parent->configWrite32(where, offset, data);
	}
}

/* The address of a register of this function: the upper bits of a PCI
 * Express offset go in the extended register number. */
static inline IOPCIAddressSpace
registerSpace(IOPCIAddressSpace space, IOByteCount offset)
{
	space.es.registerNumExtended = (unsigned int)((offset >> 8) & 0xF);
	return space;
}

UInt32
IOPCIDevice::extendedConfigRead32(IOByteCount offset)
{
	if (parent == NULL || offset > 0xFFC) {
		return 0xFFFFFFFF;
	}
	return parent->configRead32(registerSpace(space, offset), (UInt8)offset);
}

UInt16
IOPCIDevice::extendedConfigRead16(IOByteCount offset)
{
	if (parent == NULL || offset > 0xFFE) {
		return 0xFFFF;
	}
	return parent->configRead16(registerSpace(space, offset), (UInt8)offset);
}

UInt8
IOPCIDevice::extendedConfigRead8(IOByteCount offset)
{
	if (parent == NULL || offset > 0xFFF) {
		return 0xFF;
	}
	return parent->configRead8(registerSpace(space, offset), (UInt8)offset);
}

void
IOPCIDevice::extendedConfigWrite32(IOByteCount offset, UInt32 data)
{
	if (parent != NULL && offset <= 0xFFC) {
		parent->configWrite32(registerSpace(space, offset), (UInt8)offset, data);
	}
}

void
IOPCIDevice::extendedConfigWrite16(IOByteCount offset, UInt16 data)
{
	if (parent != NULL && offset <= 0xFFE) {
		parent->configWrite16(registerSpace(space, offset), (UInt8)offset, data);
	}
}

void
IOPCIDevice::extendedConfigWrite8(IOByteCount offset, UInt8 data)
{
	if (parent != NULL && offset <= 0xFFF) {
		parent->configWrite8(registerSpace(space, offset), (UInt8)offset, data);
	}
}

UInt32 IOPCIDevice::configRead32(IOByteCount offset) { return extendedConfigRead32(offset); }
UInt16 IOPCIDevice::configRead16(IOByteCount offset) { return extendedConfigRead16(offset); }
UInt8  IOPCIDevice::configRead8(IOByteCount offset)  { return extendedConfigRead8(offset); }
void IOPCIDevice::configWrite32(IOByteCount offset, UInt32 data) { extendedConfigWrite32(offset, data); }
void IOPCIDevice::configWrite16(IOByteCount offset, UInt16 data) { extendedConfigWrite16(offset, data); }
void IOPCIDevice::configWrite8(IOByteCount offset, UInt8 data)   { extendedConfigWrite8(offset, data); }

UInt32
IOPCIDevice::setConfigBits(UInt8 offset, UInt32 mask, UInt32 value)
{
	IOInterruptState is;
	UInt32 was;

	is = IOSimpleLockLockDisableInterrupt(reserved->lock);
	was = extendedConfigRead32(offset);
	extendedConfigWrite32(offset, (was & ~mask) | (value & mask));
	IOSimpleLockUnlockEnableInterrupt(reserved->lock, is);
	return was;
}

/* Clears and sets bits of the command register (16 bits wide, so that the
 * status register's write-one-to-clear bits are left alone). */
UInt16
IOPCIDevice::updateCommand(UInt16 clear, UInt16 set)
{
	IOInterruptState is;
	UInt16 was;

	is = IOSimpleLockLockDisableInterrupt(reserved->lock);
	was = extendedConfigRead16(kIOPCIConfigCommand);
	extendedConfigWrite16(kIOPCIConfigCommand, (UInt16)((was & ~clear) | set));
	IOSimpleLockUnlockEnableInterrupt(reserved->lock, is);
	return was;
}

bool
IOPCIDevice::setMemoryEnable(bool enable)
{
	UInt16 was = updateCommand(enable ? 0 : kCommandMemory, enable ? kCommandMemory : 0);
	return (was & kCommandMemory) != 0;
}

bool
IOPCIDevice::setIOEnable(bool enable, bool exclusive)
{
	(void)exclusive;
	UInt16 was = updateCommand(enable ? 0 : kCommandIO, enable ? kCommandIO : 0);
	return (was & kCommandIO) != 0;
}

bool
IOPCIDevice::setBusMasterEnable(bool enable)
{
	UInt16 was = updateCommand(enable ? 0 : kCommandBusMaster, enable ? kCommandBusMaster : 0);
	return (was & kCommandBusMaster) != 0;
}

UInt8 IOPCIDevice::getBusNumber(void)      { return (UInt8)space.s.busNum; }
UInt8 IOPCIDevice::getDeviceNumber(void)   { return (UInt8)space.s.deviceNum; }
UInt8 IOPCIDevice::getFunctionNumber(void) { return (UInt8)space.s.functionNum; }

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Ranges
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

IODeviceMemory *
IOPCIDevice::getDeviceMemoryWithRegister(UInt8 reg)
{
	OSArray * array = getDeviceMemory();
	IODeviceMemory * range;

	if (array == NULL) {
		return NULL;
	}
	for (unsigned int i = 0; (range = (IODeviceMemory *)array->getObject(i)); i++) {
		if (range->getTag() == reg) {
			return range;
		}
	}
	return NULL;
}

IOMemoryMap *
IOPCIDevice::mapDeviceMemoryWithRegister(UInt8 reg, IOOptionBits options)
{
	IODeviceMemory * range = getDeviceMemoryWithRegister(reg);

	return range != NULL ? range->map(options) : NULL;
}

IODeviceMemory *
IOPCIDevice::ioDeviceMemory(void)
{
	return parent != NULL ? parent->ioDeviceMemory() : NULL;
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Capabilities
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

UInt32
IOPCIDevice::findPCICapability(UInt8 capabilityID, UInt8 * offset)
{
	UInt32 found;

	if (parent == NULL) {
		return 0;
	}
	found = parent->findPCICapability(space, capabilityID, offset);
	return found;
}

UInt32
IOPCIDevice::extendedFindPCICapability(UInt32 capabilityID, IOByteCount * offset)
{
	if (parent == NULL) {
		return 0;
	}
	return parent->extendedFindPCICapability(space, capabilityID, offset);
}

void
IOPCIDevice::probeCapabilities(void)
{
	reserved->powerCap   = (UInt16)findPCICapability(kIOPCIPowerManagementCapability);
	reserved->msiCap     = (UInt16)findPCICapability(kIOPCIMSICapability);
	reserved->msixCap    = (UInt16)findPCICapability(kIOPCIMSIXCapability);
	reserved->expressCap = (UInt16)findPCICapability(kIOPCIPCIExpressCapability);
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Power management
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

bool
IOPCIDevice::hasPCIPowerManagement(IOOptionBits state)
{
	UInt16 pmc;

	if (reserved->powerCap == 0) {
		return false;
	}
	pmc = extendedConfigRead16(reserved->powerCap + kPMCapabilities);
	switch (state) {
	case kPCIPMCSPowerStateD1:
		return (pmc & kPCIPMCD1Support) != 0;
	case kPCIPMCSPowerStateD2:
		return (pmc & kPCIPMCD2Support) != 0;
	default:
		/* D0 and D3hot are required of every function with the capability. */
		return true;
	}
}

IOReturn
IOPCIDevice::enablePCIPowerManagement(IOOptionBits state)
{
	(void)state;
	return reserved->powerCap != 0 ? kIOReturnSuccess : kIOReturnUnsupported;
}

IOReturn
IOPCIDevice::setDeviceWakeEnable(bool enable)
{
	UInt16 control;

	if (reserved->powerCap == 0) {
		return kIOReturnUnsupported;
	}
	control = extendedConfigRead16(reserved->powerCap + kPMControl);
	/* Writing PME_Status back as one clears a wake already signalled. */
	control |= kPCIPMCSPMEStatus;
	if (enable) {
		control |= kPCIPMCSPMEEnable;
	} else {
		control &= ~kPCIPMCSPMEEnable;
	}
	extendedConfigWrite16(reserved->powerCap + kPMControl, control);
	return kIOReturnSuccess;
}

IOReturn
IOPCIDevice::saveDeviceState(IOOptionBits options)
{
	return parent != NULL ? parent->saveDeviceState(this, options) : kIOReturnNotReady;
}

IOReturn
IOPCIDevice::restoreDeviceState(IOOptionBits options)
{
	return parent != NULL ? parent->restoreDeviceState(this, options) : kIOReturnNotReady;
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Message-signalled interrupts
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

/* Maps the BAR an MSI-X structure lives in (its BIR) and gives the offset. */
static IOMemoryMap *
mapMSIXStructure(IOPCIDevice * device, UInt32 location, IOByteCount * offset)
{
	UInt8 reg = (UInt8)(kIOPCIConfigBaseAddress0 + 4 * (location & kMSIXBIRMask));

	*offset = location & ~(UInt32)kMSIXBIRMask;
	return device->mapDeviceMemoryWithRegister(reg, kIOMapInhibitCache);
}

static inline volatile UInt32 *
msixWord(IOMemoryMap * map, IOByteCount offset)
{
	return (volatile UInt32 *)(map->getVirtualAddress() + offset);
}

/*
 * Makes every entry of the function's MSI capability (one message) or, without
 * MSI, of its MSI-X table an interrupt source, after the ones it has (its
 * pin's, if any). No vector is taken here: a source gets one when a driver
 * registers it (messagedVectorAssign). The specifier of a source without a
 * vector carries kIOPCIMessagedNoVector. MSI is left off until a source is
 * enabled; MSI-X is turned on with every entry masked (see the top of the
 * file).
 */
IOReturn
IOPCIDevice::setupMessagedInterrupts(void)
{
	IOPCIMessagedInterruptController * ic;
	UInt32 entries;
	UInt16 cap, control;
	OSArray * controllers;
	OSArray * specifiers;

	if (reserved->msiEntries != 0) {
		return kIOReturnSuccess;
	}
	if (reserved->msiCap == 0 && reserved->msixCap == 0) {
		return kIOReturnUnsupported;
	}
	ic = parent->messagedInterruptController();
	if (ic == NULL) {
		return kIOReturnUnsupported;
	}

	if (reserved->msiCap != 0) {
		cap = reserved->msiCap;
		control = extendedConfigRead16(cap + kMSIControl);
		entries = 1;
		control &= ~(kMSIControlEnable | kMSIControlMMEMask);  /* one message */
		extendedConfigWrite16(cap + kMSIControl, control);
		reserved->msiControl = control;
		reserved->msiMode = kMSIModeMSI;
		setProperty(kIOPCIMSIModeKey, kOSBooleanTrue);
	} else {
		UInt32 tableAt, pendingAt;

		cap = reserved->msixCap;
		control = extendedConfigRead16(cap + kMSIXControl);
		entries = (UInt32)(control & kMSIXControlSizeMask) + 1;
		tableAt = extendedConfigRead32(cap + kMSIXTable);
		pendingAt = extendedConfigRead32(cap + kMSIXPending);
		reserved->msixTable = mapMSIXStructure(this, tableAt, &reserved->msixTableOffset);
		reserved->msixPending = mapMSIXStructure(this, pendingAt, &reserved->msixPendingOffset);
		if (reserved->msixTable == NULL) {
			OSSafeReleaseNULL(reserved->msixPending);
			return kIOReturnNoResources;
		}
		/* Every entry masked, until a driver's handler is on it. */
		for (UInt32 i = 0; i < entries; i++) {
			IOByteCount entry = reserved->msixTableOffset + i * kMSIXEntrySize;

			*msixWord(reserved->msixTable, entry + kMSIXEntryControl) = kMSIXEntryMasked;
		}
		control &= ~kMSIXControlEnable;
		extendedConfigWrite16(cap + kMSIXControl, control);
		reserved->msiControl = control;
		reserved->msiMode = kMSIModeMSIX;
	}
	reserved->msiVectors = IONew(UInt32, entries);
	if (reserved->msiVectors == NULL) {
		OSSafeReleaseNULL(reserved->msixTable);
		OSSafeReleaseNULL(reserved->msixPending);
		reserved->msiMode = kMSIModeNone;
		return kIOReturnNoMemory;
	}
	for (UInt32 i = 0; i < entries; i++) {
		reserved->msiVectors[i] = kIOPCIMessagedNoVector;
	}

	/* The sources: the controller's name and a specifier per entry. */
	controllers = OSDynamicCast(OSArray, getProperty(gIOInterruptControllersKey));
	specifiers = OSDynamicCast(OSArray, getProperty(gIOInterruptSpecifiersKey));
	reserved->msiFirstSource = specifiers != NULL ? specifiers->getCount() : 0;
	controllers = controllers ? OSArray::withArray(controllers, controllers->getCount() + entries)
	    : OSArray::withCapacity(entries);
	specifiers = specifiers ? OSArray::withArray(specifiers, specifiers->getCount() + entries)
	    : OSArray::withCapacity(entries);
	if (controllers == NULL || specifiers == NULL
	    || controllers->getCount() != reserved->msiFirstSource) {
		OSSafeReleaseNULL(controllers);
		OSSafeReleaseNULL(specifiers);
		IODelete(reserved->msiVectors, UInt32, entries);
		reserved->msiVectors = NULL;
		OSSafeReleaseNULL(reserved->msixTable);
		OSSafeReleaseNULL(reserved->msixPending);
		reserved->msiMode = kMSIModeNone;
		return kIOReturnNoMemory;
	}
	for (UInt32 i = 0; i < entries; i++) {
		UInt32 spec[2] = { kIOPCIMessagedNoVector, kIOInterruptTypePCIMessaged };
		OSData * data = OSData::withBytes(spec, sizeof(spec));

		if (data == NULL) {
			entries = i;
			break;
		}
		controllers->setObject(ic->getName());
		specifiers->setObject(data);
		data->release();
	}
	reserved->msiController = ic;
	reserved->msiEntries = entries;
	setProperty(gIOInterruptControllersKey, controllers);
	setProperty(gIOInterruptSpecifiersKey, specifiers);
	controllers->release();
	specifiers->release();
	if (reserved->msiMode == kMSIModeMSIX) {
		messagedInterruptEnable(true, 0);
	}
	return kIOReturnSuccess;
}

/* Whether source is one of the function's message entries, and which. */
bool
IOPCIDevice::messagedEntry(int source, UInt32 * entry)
{
	if (reserved == NULL || reserved->msiEntries == 0 || source < 0
	    || (UInt32)source < reserved->msiFirstSource
	    || (UInt32)source - reserved->msiFirstSource >= reserved->msiEntries) {
		return false;
	}
	*entry = (UInt32)source - reserved->msiFirstSource;
	return true;
}

/*
 * Puts a specifier carrying vector on the entry's source: in the nub's
 * IOInterruptSpecifiers, and where xnu's IOInterruptController reads it
 * (_interruptSources[].vectorData, which points at the property's own
 * object, so the property must hold the same object). Called with msiLock.
 */
static bool
setEntrySpecifier(IOPCIDevice * device, UInt32 source, UInt32 vector)
{
	UInt32 spec[2] = { vector, kIOInterruptTypePCIMessaged };
	OSArray * specifiers = OSDynamicCast(OSArray,
	    device->getProperty(gIOInterruptSpecifiersKey));
	OSData * data;

	if (specifiers == NULL || source >= specifiers->getCount()) {
		return false;
	}
	data = OSData::withBytes(spec, sizeof(spec));
	specifiers = OSArray::withArray(specifiers);
	if (data == NULL || specifiers == NULL) {
		OSSafeReleaseNULL(data);
		OSSafeReleaseNULL(specifiers);
		return false;
	}
	specifiers->replaceObject(source, data);
	device->setProperty(gIOInterruptSpecifiersKey, specifiers);
	if (device->_interruptSources != NULL
	    && (int)source < device->_numInterruptSources) {
		device->_interruptSources[source].vectorData = data;
	}
	specifiers->release();
	data->release();
	return true;
}

/*
 * Gives the entry a vector of the controller and writes its message: into
 * the MSI capability, or into the entry of the MSI-X table, which stays
 * masked until its source is enabled. *assigned says whether this call gave
 * it (false when the entry had one already).
 */
IOReturn
IOPCIDevice::messagedVectorAssign(UInt32 entry, bool * assigned)
{
	IOPCIMessagedInterruptController * ic = reserved->msiController;
	UInt32 message[3];
	SInt32 vector;
	IOReturn ret;

	*assigned = false;
	if (ic == NULL || entry >= reserved->msiEntries) {
		return kIOReturnBadArgument;
	}
	IOLockLock(reserved->msiLock);
	if (reserved->msiVectors[entry] != kIOPCIMessagedNoVector) {
		IOLockUnlock(reserved->msiLock);
		return kIOReturnSuccess;
	}
	vector = ic->allocateVectors(1, false);
	if (vector < 0) {
		IOLockUnlock(reserved->msiLock);
		return kIOReturnNoResources;
	}
	ret = parent->messagedInterruptAddress(ic->processorVector((UInt32)vector), message);
	if (ret != kIOReturnSuccess) {
		ic->deallocateVectors((UInt32)vector, 1);
		IOLockUnlock(reserved->msiLock);
		return ret;
	}
	if (reserved->msiMode == kMSIModeMSI) {
		UInt16 cap = reserved->msiCap;

		extendedConfigWrite32(cap + kMSIAddressLow, message[0]);
		if (reserved->msiControl & kMSIControl64Bit) {
			extendedConfigWrite32(cap + kMSIAddressHigh, message[1]);
			extendedConfigWrite16(cap + 0x0C, (UInt16)message[2]);
		} else {
			extendedConfigWrite16(cap + 0x08, (UInt16)message[2]);
		}
		bcopy(message, reserved->msiMessage, sizeof(message));
	} else {
		IOByteCount at = reserved->msixTableOffset + entry * kMSIXEntrySize;

		*msixWord(reserved->msixTable, at + kMSIXEntryControl) = kMSIXEntryMasked;
		*msixWord(reserved->msixTable, at + kMSIXEntryAddressLow) = message[0];
		*msixWord(reserved->msixTable, at + kMSIXEntryAddressHigh) = message[1];
		*msixWord(reserved->msixTable, at + kMSIXEntryData) = message[2];
		(void)*msixWord(reserved->msixTable, at + kMSIXEntryControl);
	}
	ic->setVectorEntry((UInt32)vector, entry);
	if (!setEntrySpecifier(this, reserved->msiFirstSource + entry, (UInt32)vector)) {
		ic->deallocateVectors((UInt32)vector, 1);
		IOLockUnlock(reserved->msiLock);
		return kIOReturnNoMemory;
	}
	reserved->msiVectors[entry] = (UInt32)vector;
	*assigned = true;
	IOLockUnlock(reserved->msiLock);
	return kIOReturnSuccess;
}

/* Takes the entry's vector back: the entry is masked and has no message. */
void
IOPCIDevice::messagedVectorRelease(UInt32 entry)
{
	IOPCIMessagedInterruptController * ic = reserved->msiController;
	UInt32 vector;

	if (ic == NULL || entry >= reserved->msiEntries) {
		return;
	}
	IOLockLock(reserved->msiLock);
	vector = reserved->msiVectors[entry];
	if (vector == kIOPCIMessagedNoVector) {
		IOLockUnlock(reserved->msiLock);
		return;
	}
	/* Without memory for the new specifier the entry keeps its vector. */
	if (!setEntrySpecifier(this, reserved->msiFirstSource + entry, kIOPCIMessagedNoVector)) {
		IOLockUnlock(reserved->msiLock);
		return;
	}
	if (reserved->msiMode == kMSIModeMSIX) {
		IOByteCount at = reserved->msixTableOffset + entry * kMSIXEntrySize;

		*msixWord(reserved->msixTable, at + kMSIXEntryControl) = kMSIXEntryMasked;
		(void)*msixWord(reserved->msixTable, at + kMSIXEntryControl);
		*msixWord(reserved->msixTable, at + kMSIXEntryAddressLow) = 0;
		*msixWord(reserved->msixTable, at + kMSIXEntryAddressHigh) = 0;
		*msixWord(reserved->msixTable, at + kMSIXEntryData) = 0;
	}
	reserved->msiVectors[entry] = kIOPCIMessagedNoVector;
	ic->deallocateVectors(vector, 1);
	IOLockUnlock(reserved->msiLock);
}

void
IOPCIDevice::messagedInterruptEnable(bool enable, UInt32 index)
{
	IOInterruptState is;
	UInt16 cap;

	(void)index;
	if (reserved->msiMode == kMSIModeNone || (bool)reserved->msiEnabled == enable) {
		return;
	}
	is = IOSimpleLockLockDisableInterrupt(reserved->lock);
	if (reserved->msiMode == kMSIModeMSI) {
		cap = reserved->msiCap;
		if (enable) {
			reserved->msiControl |= kMSIControlEnable;
		} else {
			reserved->msiControl &= ~kMSIControlEnable;
		}
		extendedConfigWrite16(cap + kMSIControl, reserved->msiControl);
	} else {
		cap = reserved->msixCap;
		reserved->msiControl &= ~kMSIXControlFuncMask;
		if (enable) {
			reserved->msiControl |= kMSIXControlEnable;
		} else {
			reserved->msiControl &= ~kMSIXControlEnable;
		}
		extendedConfigWrite16(cap + kMSIXControl, reserved->msiControl);
	}
	reserved->msiEnabled = enable;
	IOSimpleLockUnlockEnableInterrupt(reserved->lock, is);

	/* With messages on, the pin must stay quiet (PCI 6.8.1.3). */
	updateCommand(enable ? 0 : kCommandINTxDisable, enable ? kCommandINTxDisable : 0);
}

/*
 * A driver that registers the pin source (one whose type is not
 * kIOInterruptTypePCIMessaged) while none of the message sources has a
 * handler gets its pin: the messages go off and Interrupt Disable is
 * cleared, since a function with MSI-X Enable set does not use its pin
 * (PCI Local Bus specification 3.0, 6.8.2.3).
 */
IOReturn
IOPCIDevice::registerInterrupt(int source, OSObject * target,
    IOInterruptAction handler, void * refCon)
{
	int type;

	if (reserved != NULL && reserved->msiEnabled
	    && getInterruptType(source, &type) == kIOReturnSuccess
	    && (type & kIOInterruptTypePCIMessaged) == 0
	    && (reserved->msiController == NULL
	    || !reserved->msiController->functionHasHandlers(this))) {
		messagedInterruptEnable(false, 0);
	}
	return super::registerInterrupt(source, target, handler, refCon);
}

bool
IOPCIDevice::messagedInterruptCanMask(void)
{
	if (reserved->msiMode == kMSIModeMSIX) {
		return true;
	}
	return reserved->msiMode == kMSIModeMSI && (reserved->msiControl & kMSIControlMaskable);
}

void
IOPCIDevice::messagedInterruptMask(bool mask, UInt32 index)
{
	if (reserved->msiMode == kMSIModeMSIX) {
		volatile UInt32 * control = msixWord(reserved->msixTable,
		    reserved->msixTableOffset + index * kMSIXEntrySize + kMSIXEntryControl);
		*control = mask ? kMSIXEntryMasked : 0;
		(void)*control;   /* flush the posted write */
	} else if (reserved->msiMode == kMSIModeMSI
	    && (reserved->msiControl & kMSIControlMaskable)) {
		/* The mask bits follow the data register (and its padding). */
		UInt16 at = reserved->msiCap
		    + ((reserved->msiControl & kMSIControl64Bit) ? 0x10 : 0x0C);
		IOInterruptState is = IOSimpleLockLockDisableInterrupt(reserved->lock);
		UInt32 bits = extendedConfigRead32(at);
		bits = mask ? (bits | (1U << index)) : (bits & ~(1U << index));
		extendedConfigWrite32(at, bits);
		IOSimpleLockUnlockEnableInterrupt(reserved->lock, is);
	}
}
