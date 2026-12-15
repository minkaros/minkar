/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * IOPCIBridge and IOPCI2PCIBridge (IOKit/pci/IOPCIBridge.h).
 *
 * A host bridge (a subclass that knows how to make configuration cycles)
 * reports the windows it decodes and hands its buses to the configurator,
 * once: the configurator (IOPCIConfigurator.cpp) scans them, numbers the
 * buses behind PCI-to-PCI bridges, places every range, and attaches an
 * IOPCIDevice nub for each function under the bridge's provider in the
 * device tree plane, with its "reg", "assigned-addresses", IDs, "name" and
 * "compatible". Each bridge then publishes the nubs of its bus in the
 * service plane: their address, their ranges as device memory, their pin's
 * interrupt (resolved by the platform) and a message-signalled one.
 *
 * Matching on a nub: IOPCIMatch, IOPCIPrimaryMatch, IOPCISecondaryMatch
 * and IOPCIClassMatch are lists of 32-bit values with optional masks
 * ("0x10001af4 0x10421af4", "0x06040000&0xffff0000"), compared with the
 * function's first configuration register (device and vendor), its
 * subsystem register (0x2C) and its class register (0x08: class code and
 * revision); IOPCIMatch takes either of the first two. Every key present
 * must match. Names match the nub's "name" and "compatible".
 *
 * Written for Minkar in a clean room, from the users of these classes in the
 * tree (IOPCIConfigurator.cpp, IOACPIFamily's ACPIPCIBridge and platform
 * expert, the drivers' Info.plist personalities), xnu's IOService,
 * IOPlatformExpert and IODeviceTreeSupport, the PCI Local Bus and
 * PCI-to-PCI Bridge Architecture specifications and the IEEE 1275 PCI bus
 * binding.
 */

#include <IOKit/IOLib.h>
#include <IOKit/IOWorkLoop.h>
#include <IOKit/IOPlatformExpert.h>
#include <IOKit/IODeviceTreeSupport.h>
#include <IOKit/pci/IOPCIPrivate.h>
#include <IOKit/pci/IOPCIConfigurator.h>

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * The family's globals
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

const IORegistryPlane * gIOPCIACPIPlane;
UInt32                  gIOPCIFlags;
const OSSymbol *        gIOPCIHPTypeKey;
const OSSymbol *        gIOPCITunnelledKey;
const OSSymbol *        gIOPCIHotplugCapableKey;
const OSSymbol *        gIOPCIThunderboltKey;
const OSSymbol *        gIOPCIDeviceHiddenKey;

static IOPCIConfigurator *                gIOPCIConfigurator;
static IOWorkLoop *                       gIOPCIConfiguratorWorkLoop;
static IOLock *                           gIOPCILock;
static IOPCIMessagedInterruptController * gIOPCIMessagedController;
static const OSSymbol *                   gIOPCIGetMSIControllerSymbol;
static const OSSymbol *                   gIOPCIGetMSIAddressSymbol;
static const OSSymbol *                   gIOPCIResolveIntxSymbol;
static const OSSymbol *                   gIOPCISetInterruptsSymbol;
static bool                               gIOPCIMessagedLookedUp;
static OSArray *                          gIOPCIDEXTEntitlements;

/*
 * The configurator's flags when no "pci" boot argument gives them: the
 * value the reference build prints at boot ("pci (build ...), flags
 * 0x20c3082"; registro-4.md, 3).
 */
#define kIOPCIDefaultFlags  (kIOPCIConfiguratorKPrintf | kIOPCIConfiguratorMapInterrupts \
	| kIOPCIConfiguratorTBMSIEnable | kIOPCIConfiguratorPFM64 \
	| kIOPCIConfiguratorUsePause | kIOPCIConfiguratorCheckTunnel \
	| kIOPCIConfiguratorTBUSBCPanics)

static void
IOPCIFamilyInitialize(void)
{
	static bool initialized;
	UInt32 flags;

	if (initialized) {
		return;
	}
	initialized = true;
	gIOPCILock = IOLockAlloc();
	gIOPCIACPIPlane = IORegistryEntry::getPlane("IOACPIPlane");
	gIOPCIHPTypeKey = OSSymbol::withCStringNoCopy("IOPCIHPType");
	gIOPCITunnelledKey = OSSymbol::withCStringNoCopy(kIOPCITunnelledKey);
	gIOPCIHotplugCapableKey = OSSymbol::withCStringNoCopy("PCIHotplugCapable");
	gIOPCIThunderboltKey = OSSymbol::withCStringNoCopy("PCI-Thunderbolt");
	/* gIOPCIDeviceHiddenKey: MINKAR-INTERFACE-UNSOURCED-WAITING, left NULL
	 * (IOPCIPrivate.h). */
	gIOPCIGetMSIControllerSymbol = OSSymbol::withCStringNoCopy(kIOPCIGetMessagedInterruptControllerFunction);
	gIOPCIGetMSIAddressSymbol = OSSymbol::withCStringNoCopy(kIOPCIGetMessagedInterruptAddressFunction);
	gIOPCIResolveIntxSymbol = OSSymbol::withCStringNoCopy(kIOPCIResolvePCIInterruptFunction);
	gIOPCISetInterruptsSymbol = OSSymbol::withCStringNoCopy(kIOPCISetDeviceInterruptsFunction);
	/* A user-space driver of a PCI function needs the PCI transport
	 * entitlement ("IOServiceDEXTEntitlements": a list of alternatives,
	 * each a list of entitlements). */
	{
		const OSSymbol * entitlement =
		    OSSymbol::withCStringNoCopy("com.apple.developer.driverkit.transport.pci");
		OSArray * all = OSArray::withObjects((const OSObject **)&entitlement, 1);

		gIOPCIDEXTEntitlements = OSArray::withObjects((const OSObject **)&all, 1);
		OSSafeReleaseNULL(all);
		OSSafeReleaseNULL(entitlement);
	}
	gIOPCIFlags = kIOPCIDefaultFlags;
	if (PE_parse_boot_argn("pci", &flags, sizeof(flags))) {
		gIOPCIFlags = flags;
	}
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * IOPCIBridge
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

#define super IOService
OSDefineMetaClassAndAbstractStructors(IOPCIBridge, IOService);
OSMetaClassDefineReservedUnused(IOPCIBridge, 0);
OSMetaClassDefineReservedUnused(IOPCIBridge, 1);
OSMetaClassDefineReservedUnused(IOPCIBridge, 2);
OSMetaClassDefineReservedUnused(IOPCIBridge, 3);
OSMetaClassDefineReservedUnused(IOPCIBridge, 4);
OSMetaClassDefineReservedUnused(IOPCIBridge, 5);
OSMetaClassDefineReservedUnused(IOPCIBridge, 6);
OSMetaClassDefineReservedUnused(IOPCIBridge, 7);
OSMetaClassDefineReservedUnused(IOPCIBridge, 8);
OSMetaClassDefineReservedUnused(IOPCIBridge, 9);
OSMetaClassDefineReservedUnused(IOPCIBridge, 10);
OSMetaClassDefineReservedUnused(IOPCIBridge, 11);
OSMetaClassDefineReservedUnused(IOPCIBridge, 12);
OSMetaClassDefineReservedUnused(IOPCIBridge, 13);
OSMetaClassDefineReservedUnused(IOPCIBridge, 14);
OSMetaClassDefineReservedUnused(IOPCIBridge, 15);

bool
IOPCIBridge::init(OSDictionary * propTable)
{
	if (!super::init(propTable)) {
		return false;
	}
	reserved = IONew(IOPCIBridgeExpansionData, 1);
	if (reserved == NULL) {
		return false;
	}
	bzero(reserved, sizeof(*reserved));
	return true;
}

void
IOPCIBridge::free(void)
{
	if (reserved != NULL) {
		for (int type = 0; type < kIOPCIResourceTypeCount; type++) {
			IOPCIRange * range;
			IOPCIRange * next;

			for (range = reserved->rangeLists[type]; range; range = next) {
				next = range->next;
				IOPCIRangeFree(range);
			}
		}
		IODelete(reserved, IOPCIBridgeExpansionData, 1);
		reserved = NULL;
	}
	super::free();
}

bool
IOPCIBridge::isHostBridge(void) const
{
	return reserved != NULL && reserved->hostBridge;
}

bool
IOPCIBridge::configure(IOService * provider)
{
	(void)provider;
	return true;
}

/*
 * Address-cell comparison for a PCI node of the device tree
 * (IODTSetResolving).  A PCI address has three cells: phys.hi holds the
 * space code in bits 24-25 (and the bus, device, function and register,
 * which a "ranges" entry leaves zero), phys.mid and phys.lo hold the 64-bit
 * address.  Addresses in different spaces never overlap: they compare by
 * space code, so both ends of a range give the same sign.  Only the sign of
 * the result is used.
 */
static SInt32
compareAddressCell(UInt32 cellCount, UInt32 left[], UInt32 right[])
{
	UInt32 leftSpace, rightSpace;
	UInt64 leftAddress, rightAddress;

	if (cellCount != 3) {
		return (SInt32)(left[cellCount - 1] - right[cellCount - 1]);
	}
	leftSpace = (left[0] >> 24) & 3;
	rightSpace = (right[0] >> 24) & 3;
	if (leftSpace != rightSpace) {
		return (leftSpace < rightSpace) ? -1 : 1;
	}
	leftAddress = ((UInt64)left[1] << 32) | left[2];
	rightAddress = ((UInt64)right[1] << 32) | right[2];
	if (leftAddress == rightAddress) {
		return 0;
	}
	return (leftAddress < rightAddress) ? -1 : 1;
}

/* Where a device-tree PCI node is: from phys.hi of its first "reg" entry. */
static void
nvLocation(IORegistryEntry * entry, UInt8 * busNum, UInt8 * deviceNum, UInt8 * functionNum)
{
	OSData * reg = OSDynamicCast(OSData, entry->getProperty("reg"));
	UInt32 hi = 0;

	if (reg != NULL && reg->getLength() >= sizeof(hi)) {
		bcopy(reg->getBytesNoCopy(), &hi, sizeof(hi));
	}
	*busNum = (UInt8)(hi >> 16);
	*deviceNum = (UInt8)((hi >> 11) & 0x1F);
	*functionNum = (UInt8)((hi >> 8) & 7);
}

bool
IOPCIBridge::start(IOService * provider)
{
	if (!super::start(provider)) {
		return false;
	}
	IOPCIFamilyInitialize();
	reserved->hostBridge = (OSDynamicCast(IOPCIDevice, provider) == NULL);

	if (!configure(provider)) {
		return false;
	}

	PMinit();
	provider->joinPMtree(this);
	/* A bridge has its nubs' power states; it starts, and stays, on. */
	registerPowerDriver(this, gIOPCIPowerStates, kIOPCIDevicePowerStateCount);

	if (reserved->hostBridge) {
		if (provider->inPlane(gIODTPlane)) {
			IODTSetResolving(provider, &compareAddressCell, &nvLocation);
		}
		/* The configurator is made once, by the first host bridge, and
		 * configures each host bridge's buses as it is added. */
		IOLockLock(gIOPCILock);
		if (gIOPCIConfigurator == NULL) {
			gIOPCIConfiguratorWorkLoop = IOWorkLoop::workLoop();
			IOPCIConfigurator * configurator = OSTypeAlloc(IOPCIConfigurator);
			if (configurator != NULL && gIOPCIConfiguratorWorkLoop != NULL
			    && configurator->init(gIOPCIConfiguratorWorkLoop, gIOPCIFlags)) {
				gIOPCIConfigurator = configurator;
			} else if (configurator != NULL) {
				configurator->release();
			}
		}
		IOLockUnlock(gIOPCILock);
		if (gIOPCIConfigurator == NULL) {
			IOLog("%s: no PCI configurator\n", getName());
			return false;
		}
		IOReturn ret = gIOPCIConfigurator->configOp(this, kConfigOpAddHostBridge, NULL);
		if (ret != kIOReturnSuccess) {
			IOLog("%s: configuring the host bridge failed (0x%x)\n", getName(), ret);
			return false;
		}
	}

	probeBus(provider, firstBusNum());
	registerService();
	return true;
}

void
IOPCIBridge::stop(IOService * provider)
{
	PMstop();
	super::stop(provider);
}

IOReturn
IOPCIBridge::setPowerState(unsigned long state, IOService * whatDevice)
{
	(void)state;
	(void)whatDevice;
	return IOPMAckImplied;
}

IOReturn
IOPCIBridge::callPlatformFunction(const OSSymbol * functionName, bool waitForFunction,
    void * param1, void * param2, void * param3, void * param4)
{
	return super::callPlatformFunction(functionName, waitForFunction,
	           param1, param2, param3, param4);
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Host windows
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

bool
IOPCIBridge::addRange(UInt32 type, UInt64 start, UInt64 length)
{
	if (type >= kIOPCIResourceTypeCount || length == 0) {
		return false;
	}
	return IOPCIRangeListAddRange(&reserved->rangeLists[type], type, start, length);
}

bool
IOPCIBridge::addBridgeMemoryRange(IOPhysicalAddress64 start, IOPhysicalLength64 length,
    bool host)
{
	(void)host;
	return addRange(kIOPCIResourceTypeMemory, start, length);
}

bool
IOPCIBridge::addBridgePrefetchableMemoryRange(IOPhysicalAddress64 start,
    IOPhysicalLength64 length, bool host)
{
	(void)host;
	return addRange(kIOPCIResourceTypePrefetchMemory, start, length);
}

bool
IOPCIBridge::addBridgeIORange(IOByteCount start, IOByteCount length)
{
	return addRange(kIOPCIResourceTypeIO, start, length);
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Publishing nubs
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

/* The nubs of this bus are the IOPCIDevices the configurator attached under
 * the provider in the device tree plane that are not published yet. */
void
IOPCIBridge::probeBus(IOService * provider, UInt8 busNum)
{
	OSIterator * iter;
	OSArray * nubs;
	IORegistryEntry * entry;
	IOPCIDevice * nub;
	UInt32 index = 0;

	(void)busNum;
	nubs = OSArray::withCapacity(8);
	iter = provider->getChildIterator(gIODTPlane);
	if (nubs == NULL || iter == NULL) {
		OSSafeReleaseNULL(nubs);
		OSSafeReleaseNULL(iter);
		return;
	}
	while ((entry = (IORegistryEntry *)iter->getNextObject())) {
		nub = OSDynamicCast(IOPCIDevice, entry);
		if (nub != NULL && !nub->inPlane(gIOServicePlane)) {
			nubs->setObject(nub);
		}
	}
	iter->release();

	for (unsigned int i = 0; (nub = (IOPCIDevice *)nubs->getObject(i)); i++) {
		if (publishNub(nub, index)) {
			index++;
		}
	}
	nubs->release();
}

bool
IOPCIBridge::initializeNub(IOPCIDevice * nub, OSDictionary * from)
{
	(void)from;
	OSData * reg = OSDynamicCast(OSData, nub->getProperty("reg"));
	const IOPCIPhysicalAddress * phys;

	if (reg == NULL || reg->getLength() < sizeof(IOPCIPhysicalAddress)) {
		return false;
	}
	phys = (const IOPCIPhysicalAddress *)reg->getBytesNoCopy();
	nub->space = phys->physHi;
	nub->space.s.registerNum = 0;
	nub->space.s.space = 0;
	nub->space.s.prefetch = 0;
	nub->space.s.reloc = 0;
	nub->space.s.t = 0;
	nub->parent = this;
	return true;
}

/*
 * The function's ranges, from its "assigned-addresses", as device memory
 * tagged with their base address register, in that order. An I/O range is
 * a part of the bridge's I/O space (ioDeviceMemory); a memory range is its
 * physical addresses.
 */
static void
setNubDeviceMemory(IOPCIBridge * bridge, IOPCIDevice * nub)
{
	IODeviceMemory * ioSpace = bridge->ioDeviceMemory();
	OSData * assigned = OSDynamicCast(OSData, nub->getProperty("assigned-addresses"));
	const IOPCIPhysicalAddress * phys;
	OSArray * array;
	unsigned int count;

	nub->reserved->hasIO = false;
	if (assigned == NULL) {
		return;
	}
	count = assigned->getLength() / sizeof(IOPCIPhysicalAddress);
	phys = (const IOPCIPhysicalAddress *)assigned->getBytesNoCopy();
	array = OSArray::withCapacity(count);
	if (array == NULL) {
		return;
	}
	for (unsigned int i = 0; i < count; i++) {
		UInt64 start = ((UInt64)phys[i].physMid << 32) | phys[i].physLo;
		UInt64 length = ((UInt64)phys[i].lengthHi << 32) | phys[i].lengthLo;
		IODeviceMemory * range;

		if (length == 0) {
			continue;
		}
		if (phys[i].physHi.s.space == kIOPCIIOSpace && !nub->reserved->hasIO) {
			nub->reserved->ioBase = (UInt32)start;
			nub->reserved->hasIO = true;
		}
		if (phys[i].physHi.s.space == kIOPCIIOSpace && ioSpace != NULL) {
			range = IODeviceMemory::withSubRange(ioSpace, start, length);
		} else {
			range = IODeviceMemory::withRange(start, length);
		}
		if (range == NULL) {
			continue;
		}
		range->setTag(phys[i].physHi.s.registerNum);
		array->setObject(range);
		range->release();
	}
	if (array->getCount()) {
		nub->setDeviceMemory(array);
	}
	array->release();
}

bool
IOPCIBridge::publishNub(IOPCIDevice * nub, UInt32 index)
{
	char location[24];

	(void)index;
	if (nub == NULL || !initializeNub(nub, NULL)) {
		return false;
	}
	/* "dev" or "dev,func", in hexadecimal (as "1F,2"). */
	if (nub->space.s.functionNum) {
		snprintf(location, sizeof(location), "%X,%X",
		    nub->space.s.deviceNum, nub->space.s.functionNum);
	} else {
		snprintf(location, sizeof(location), "%X", nub->space.s.deviceNum);
	}
	nub->setLocation(location);
	nub->setProperty("IOServiceDEXTEntitlements", gIOPCIDEXTEntitlements);

	if (nub->getResources() != kIOReturnSuccess) {
		return false;
	}
	if (!nub->attach(this)) {
		return false;
	}
	nub->registerService();
	return true;
}

bool
IOPCIBridge::resolveIntx(IOPCIDevice * nub, UInt8 pin, UInt32 * gsi)
{
	IOReturn ret;

	ret = getPlatform()->callPlatformFunction(gIOPCIResolveIntxSymbol, false,
	    getProvider(), (void *)(uintptr_t)nub->space.s.deviceNum,
	    (void *)(uintptr_t)(pin - 1), gsi);
	return ret == kIOReturnSuccess;
}

/* The PCI Express registers shown on a nub (PCI Express Base, 7.5.3). */
static void
setNubExpressProperties(IOPCIDevice * nub)
{
	UInt16 cap = nub->reserved->expressCap;

	if (cap == 0) {
		return;
	}
	nub->setProperty(kIOPCIExpressCapabilitiesKey,
	    nub->extendedConfigRead16(cap + 0x02), 32);
	nub->setProperty(kIOPCIExpressLinkCapabilitiesKey,
	    nub->extendedConfigRead32(cap + 0x0C), 32);
	nub->setProperty(kIOPCIExpressLinkStatusKey,
	    nub->extendedConfigRead16(cap + 0x12), 32);
	/* Link Control's ASPM field as the firmware left it. */
	nub->setProperty(kIOPCIASPMDefaultKey,
	    nub->extendedConfigRead16(cap + 0x10) & 0x3, 32);
}

/*
 * A nub's resources, once: its capabilities, its ranges, the interrupt of
 * its pin as the platform routes it, then its message interrupts.
 * IOService also calls this while matching, so it does nothing the second
 * time ("IOPCIResourced").
 */
IOReturn
IOPCIBridge::getNubResources(IOService * service)
{
	IOPCIDevice * nub = OSDynamicCast(IOPCIDevice, service);
	UInt32 gsi;
	UInt8 pin;

	if (nub == NULL) {
		return kIOReturnBadArgument;
	}
	if (nub->getProperty(kIOPCIResourcedKey) != NULL) {
		if (nub->getDeviceMemory() == NULL) {
			setNubDeviceMemory(this, nub);
		}
		return kIOReturnSuccess;
	}
	IOLog("%s[%p]::getResources() parent %p\n", nub->getName(), nub, this);

	nub->probeCapabilities();
	setNubDeviceMemory(this, nub);
	setNubExpressProperties(nub);

	pin = nub->extendedConfigRead8(kIOPCIConfigInterruptPin);
	if (pin >= 1 && pin <= 4 && resolveIntx(nub, pin, &gsi)) {
		IOLog("pci: Resolved interrupt %u (%u) for %s\n", gsi, pin - 1, nub->getName());
		getPlatform()->callPlatformFunction(gIOPCISetInterruptsSymbol, false,
		    nub, &gsi, (void *)(uintptr_t)1, NULL);
	}
	nub->setupMessagedInterrupts();
	nub->setProperty(kIOPCIResourcedKey, kOSBooleanTrue);
	return kIOReturnSuccess;
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Matching
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

/* Whether one of the "value[&mask]" words of list matches reg. */
static bool
matchValueList(const char * list, UInt32 reg)
{
	const char * p = list;

	while (*p) {
		char * end;
		UInt32 value, mask = 0xFFFFFFFF;

		while (*p == ' ' || *p == '\t' || *p == '\n' || *p == ',') {
			p++;
		}
		if (*p == '\0') {
			break;
		}
		value = (UInt32)strtoul(p, &end, 16);
		if (end == p) {
			return false;
		}
		p = end;
		if (*p == '&') {
			p++;
			mask = (UInt32)strtoul(p, &end, 16);
			if (end == p) {
				return false;
			}
			p = end;
		}
		if ((reg & mask) == (value & mask)) {
			return true;
		}
	}
	return false;
}

bool
IOPCIBridge::pciMatchNub(IOPCIDevice * nub, OSDictionary * table, SInt32 * score)
{
	OSString * string;
	UInt32 primary = 0, secondary = 0, classReg = 0;
	bool havePrimary = false, haveSecondary = false, haveClass = false;

	(void)score;
#define PRIMARY()   (havePrimary ? primary : (havePrimary = true, primary = nub->extendedConfigRead32(kIOPCIConfigVendorID)))
#define SECONDARY() (haveSecondary ? secondary : (haveSecondary = true, secondary = nub->extendedConfigRead32(kIOPCIConfigSubSystemVendorID)))
#define CLASSREG()  (haveClass ? classReg : (haveClass = true, classReg = nub->extendedConfigRead32(kIOPCIConfigRevisionID)))

	if ((string = OSDynamicCast(OSString, table->getObject(kIOPCIMatchKey)))) {
		if (!matchValueList(string->getCStringNoCopy(), PRIMARY())
		    && !matchValueList(string->getCStringNoCopy(), SECONDARY())) {
			return false;
		}
	}
	if ((string = OSDynamicCast(OSString, table->getObject(kIOPCIPrimaryMatchKey)))) {
		if (!matchValueList(string->getCStringNoCopy(), PRIMARY())) {
			return false;
		}
	}
	if ((string = OSDynamicCast(OSString, table->getObject(kIOPCISecondaryMatchKey)))) {
		if (!matchValueList(string->getCStringNoCopy(), SECONDARY())) {
			return false;
		}
	}
	if ((string = OSDynamicCast(OSString, table->getObject(kIOPCIClassMatchKey)))) {
		if (!matchValueList(string->getCStringNoCopy(), CLASSREG())) {
			return false;
		}
	}
#undef PRIMARY
#undef SECONDARY
#undef CLASSREG
	return true;
}

bool
IOPCIBridge::matchNubWithPropertyTable(IOService * nub, OSDictionary * table, SInt32 * score)
{
	IOPCIDevice * device = OSDynamicCast(IOPCIDevice, nub);

	return device != NULL && pciMatchNub(device, table, score);
}

bool
IOPCIBridge::compareNubName(const IOService * nub, OSString * name, OSString ** matched) const
{
	return IODTCompareNubName(nub, name, matched)
	       || nub->IORegistryEntry::compareName(name, matched);
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Capabilities
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

UInt32
IOPCIBridge::findPCICapability(IOPCIAddressSpace space, UInt8 capabilityID, UInt8 * offset)
{
	UInt8 after = offset ? *offset : 0;
	UInt8 at;

	space.es.registerNumExtended = 0;
	if (!(configRead16(space, kIOPCIConfigStatus) & kIOPCIStatusCapabilities)) {
		return 0;
	}
	at = configRead8(space, kIOPCIConfigCapabilitiesPtr) & 0xFC;
	/* 48 is the most capabilities the 192 bytes after the header hold. */
	for (int n = 0; at >= 0x40 && n < 48; n++) {
		UInt8 id = configRead8(space, at);

		if (id == 0xFF) {
			break;
		}
		if (id == capabilityID && at > after) {
			if (offset) {
				*offset = at;
			}
			return at;
		}
		at = configRead8(space, at + 1) & 0xFC;
	}
	return 0;
}

UInt32
IOPCIBridge::extendedFindPCICapability(IOPCIAddressSpace space, UInt32 capabilityID,
    IOByteCount * offset)
{
	IOByteCount after = offset ? *offset : 0;
	UInt32 at = 0x100;

	if ((SInt32)capabilityID >= 0) {
		UInt8 small = (UInt8)(after < 0x100 ? after : 0);
		UInt32 found = findPCICapability(space, (UInt8)capabilityID, &small);

		if (found && offset) {
			*offset = found;
		}
		return found;
	}
	/* PCI Express extended capabilities, from 0x100 (PCIe Base 7.6). */
	if (!findPCICapability(space, kIOPCIPCIExpressCapability)) {
		return 0;
	}
	capabilityID = (UInt32)(-(SInt32)capabilityID);
	for (int n = 0; at >= 0x100 && at <= 0xFFC && n < 960; n++) {
		IOPCIAddressSpace where = space;
		UInt32 header;

		where.es.registerNumExtended = (at >> 8) & 0xF;
		header = configRead32(where, (UInt8)at);
		if (header == 0 || header == 0xFFFFFFFF) {
			break;
		}
		if ((header & 0xFFFF) == capabilityID && at > after) {
			if (offset) {
				*offset = at;
			}
			return at;
		}
		at = (header >> 20) & 0xFFC;
	}
	return 0;
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Power
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

IOReturn
IOPCIBridge::setDevicePowerState(IOPCIDevice * device, unsigned long powerState)
{
	UInt16 control;
	UInt16 at;

	if (device == NULL || device->reserved->powerCap == 0 || powerState > 3) {
		return kIOReturnUnsupported;
	}
	at = device->reserved->powerCap + 4;
	control = device->extendedConfigRead16(at);
	control = (UInt16)((control & ~(kPCIPMCSPowerStateMask | kPCIPMCSPMEStatus)) | powerState);
	device->extendedConfigWrite16(at, control);
	/* D3hot to D0 needs 10 ms (PCI PM 1.2, 5.6.1). */
	if (device->reserved->pciPowerState == 3 && powerState == 0) {
		IOSleep(10);
	}
	device->reserved->pciPowerState = (UInt8)powerState;
	return kIOReturnSuccess;
}

IOReturn
IOPCIBridge::saveDeviceState(IOPCIDevice * device, IOOptionBits options)
{
	(void)options;
	if (device == NULL) {
		return kIOReturnBadArgument;
	}
	for (int i = 0; i < 16; i++) {
		device->reserved->savedHeader[i] = device->extendedConfigRead32(i * 4);
	}
	if (device->reserved->expressCap) {
		/* Device, Link and Slot Control. */
		static const UInt8 controls[3] = { 0x08, 0x10, 0x18 };
		for (int i = 0; i < 3; i++) {
			device->reserved->savedExpressControl[i] =
			    device->extendedConfigRead16(device->reserved->expressCap + controls[i]);
		}
	}
	device->reserved->stateSaved = true;
	return kIOReturnSuccess;
}

IOReturn
IOPCIBridge::restoreDeviceState(IOPCIDevice * device, IOOptionBits options)
{
	IOPCIDeviceExpansionData * r;

	(void)options;
	if (device == NULL || !device->reserved->stateSaved) {
		return kIOReturnNotReady;
	}
	r = device->reserved;
	if (r->pciPowerState != 0) {
		setDevicePowerState(device, 0);
	}
	/* Everything after the command and status word, then the command. */
	for (int i = 15; i >= 2; i--) {
		device->extendedConfigWrite32(i * 4, r->savedHeader[i]);
	}
	if (r->expressCap) {
		static const UInt8 controls[3] = { 0x08, 0x10, 0x18 };
		for (int i = 0; i < 3; i++) {
			device->extendedConfigWrite16(r->expressCap + controls[i],
			    r->savedExpressControl[i]);
		}
	}
	if (r->msiMode == kMSIModeMSI) {
		UInt16 cap = r->msiCap;
		device->extendedConfigWrite32(cap + 0x04, r->msiMessage[0]);
		if (r->msiControl & 0x0080) {
			device->extendedConfigWrite32(cap + 0x08, r->msiMessage[1]);
			device->extendedConfigWrite16(cap + 0x0C, (UInt16)r->msiMessage[2]);
		} else {
			device->extendedConfigWrite16(cap + 0x08, (UInt16)r->msiMessage[2]);
		}
		device->extendedConfigWrite16(cap + 0x02, r->msiControl);
	} else if (r->msiMode == kMSIModeMSIX) {
		device->extendedConfigWrite16(r->msixCap + 0x02, r->msiControl);
	}
	device->extendedConfigWrite16(kIOPCIConfigCommand, (UInt16)r->savedHeader[1]);
	r->stateSaved = false;
	return kIOReturnSuccess;
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * Message-signalled interrupts, through the platform expert
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

IOPCIMessagedInterruptController *
IOPCIBridge::messagedInterruptController(void)
{
	IOPCIMessagedInterruptController * ic = NULL;

	IOLockLock(gIOPCILock);
	if (!gIOPCIMessagedLookedUp) {
		gIOPCIMessagedLookedUp = true;
		if (getPlatform()->callPlatformFunction(gIOPCIGetMSIControllerSymbol,
		    false, getProvider(), &ic, NULL, NULL) == kIOReturnSuccess && ic != NULL) {
			/* Shown under the platform expert; sources find it by name. */
			ic->publish(getPlatform());
			gIOPCIMessagedController = ic;
		}
	}
	ic = gIOPCIMessagedController;
	IOLockUnlock(gIOPCILock);
	return ic;
}

IOReturn
IOPCIBridge::messagedInterruptAddress(UInt32 vector, UInt32 message[3])
{
	return getPlatform()->callPlatformFunction(gIOPCIGetMSIAddressSymbol,
	           false, getProvider(), NULL, (void *)(uintptr_t)vector, message);
}

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
 * IOPCI2PCIBridge
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

#undef super
#define super IOPCIBridge
OSDefineMetaClassAndStructors(IOPCI2PCIBridge, IOPCIBridge);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 0);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 1);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 2);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 3);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 4);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 5);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 6);
OSMetaClassDefineReservedUnused(IOPCI2PCIBridge, 7);

IOService *
IOPCI2PCIBridge::probe(IOService * provider, SInt32 * score)
{
	(void)score;
	fBridgeDevice = OSDynamicCast(IOPCIDevice, provider);
	return fBridgeDevice != NULL ? this : NULL;
}

bool
IOPCI2PCIBridge::start(IOService * provider)
{
	fBridgeDevice = OSDynamicCast(IOPCIDevice, provider);
	if (fBridgeDevice == NULL || fBridgeDevice->parent == NULL) {
		return false;
	}
	/* The bridge forwards its windows and requests from its bus. */
	fBridgeDevice->setMemoryEnable(true);
	fBridgeDevice->setIOEnable(true);
	fBridgeDevice->setBusMasterEnable(true);
	return super::start(provider);
}

void
IOPCI2PCIBridge::stop(IOService * provider)
{
	super::stop(provider);
}

UInt8
IOPCI2PCIBridge::firstBusNum(void)
{
	return fBridgeDevice->extendedConfigRead8(kPCI2PCISecondaryBus);
}

UInt8
IOPCI2PCIBridge::lastBusNum(void)
{
	return fBridgeDevice->extendedConfigRead8(kPCI2PCISubordinateBus);
}

IOPCIAddressSpace
IOPCI2PCIBridge::getBridgeSpace(void)
{
	return fBridgeDevice->space;
}

IODeviceMemory *
IOPCI2PCIBridge::ioDeviceMemory(void)
{
	return fBridgeDevice->ioDeviceMemory();
}

UInt32
IOPCI2PCIBridge::configRead32(IOPCIAddressSpace space, UInt8 offset)
{
	return fBridgeDevice->parent->configRead32(space, offset);
}

void
IOPCI2PCIBridge::configWrite32(IOPCIAddressSpace space, UInt8 offset, UInt32 data)
{
	fBridgeDevice->parent->configWrite32(space, offset, data);
}

UInt16
IOPCI2PCIBridge::configRead16(IOPCIAddressSpace space, UInt8 offset)
{
	return fBridgeDevice->parent->configRead16(space, offset);
}

void
IOPCI2PCIBridge::configWrite16(IOPCIAddressSpace space, UInt8 offset, UInt16 data)
{
	fBridgeDevice->parent->configWrite16(space, offset, data);
}

UInt8
IOPCI2PCIBridge::configRead8(IOPCIAddressSpace space, UInt8 offset)
{
	return fBridgeDevice->parent->configRead8(space, offset);
}

void
IOPCI2PCIBridge::configWrite8(IOPCIAddressSpace space, UInt8 offset, UInt8 data)
{
	fBridgeDevice->parent->configWrite8(space, offset, data);
}
