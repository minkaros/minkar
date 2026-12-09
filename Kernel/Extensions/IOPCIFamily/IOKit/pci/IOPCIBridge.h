/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * IOPCIBridge: a driver for one PCI bus. A host bridge (a subclass for the
 * platform's way to reach configuration space, as AppleI386PCI or
 * IOACPIFamily's ACPIPCIBridge) starts on a platform nub and hands its bus
 * to the configurator, which numbers the buses, places every range and
 * makes an IOPCIDevice nub for each function in the device tree plane. A
 * bridge then publishes the nubs of its own bus in the service plane;
 * IOPCI2PCIBridge does the same for the bus behind a PCI-to-PCI bridge.
 *
 * Written for Minkar in a clean room, from the users of this header in the
 * tree (IOACPIFamily's ACPIPCIBridge and platform expert,
 * IOPCIConfigurator.cpp, xnu's IOPMrootDomain), the PCI Local Bus and
 * PCI-to-PCI Bridge Architecture specifications and the IEEE 1275 PCI bus
 * binding.
 */

#ifndef _IOKIT_PCI_IOPCIBRIDGE_H
#define _IOKIT_PCI_IOPCIBRIDGE_H

#include <IOKit/IOService.h>
#include <IOKit/IODeviceMemory.h>
#include <IOKit/pci/IOPCIDevice.h>

/* A PCI-to-PCI bridge's type 1 header, by the traditional names. */
enum {
	kPCI2PCIPrimaryBus          = kPCI2PCIOffsetPrimaryBus,
	kPCI2PCISecondaryBus        = kPCI2PCIOffsetSecondaryBus,
	kPCI2PCISubordinateBus      = kPCI2PCIOffsetSubordinateBus,
	kPCI2PCISecondaryLT         = kPCI2PCIOffsetSecondaryLT,
	kPCI2PCIIORange             = kPCI2PCIOffsetIORange,
	kPCI2PCIMemoryRange         = kPCI2PCIOffsetMemoryRange,
	kPCI2PCIPrefetchMemoryRange = kPCI2PCIOffsetPrefetchMemoryRange,
	kPCI2PCIPrefetchUpperBase   = kPCI2PCIOffsetPrefetchUpperBase,
	kPCI2PCIPrefetchUpperLimit  = kPCI2PCIOffsetPrefetchUpperLimit,
	kPCI2PCIUpperIORange        = kPCI2PCIOffsetUpperIORange,
	kPCI2PCIBridgeControl       = kPCI2PCIOffsetBridgeControl
};

/* The kinds of range a bridge forwards, in the configurator's order. */
enum {
	kIOPCIResourceTypeMemory         = 0,
	kIOPCIResourceTypePrefetchMemory = 1,
	kIOPCIResourceTypeIO             = 2,
	kIOPCIResourceTypeBusNumber      = 3,
	kIOPCIResourceTypeCount          = 4
};

struct IOPCIBridgeExpansionData;

class IOPCIBridge : public IOService
{
	OSDeclareAbstractStructors(IOPCIBridge)

	friend class IOPCIDevice;
	friend class IOPCI2PCIBridge;
	friend class IOPCIConfigurator;

public:
	/* The family's own state (IOPCIPrivate.h). */
	IOPCIBridgeExpansionData * reserved;

	/* IOService */
	virtual bool init(OSDictionary * propTable = NULL) APPLE_KEXT_OVERRIDE;
	virtual void free(void) APPLE_KEXT_OVERRIDE;
	virtual bool start(IOService * provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService * provider) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setPowerState(unsigned long state, IOService * whatDevice) APPLE_KEXT_OVERRIDE;
	virtual IOReturn callPlatformFunction(const OSSymbol * functionName, bool waitForFunction,
	    void * param1, void * param2, void * param3, void * param4) APPLE_KEXT_OVERRIDE;

	/* What a subclass provides: its bus and how to reach configuration space. */
	virtual UInt8 firstBusNum(void) = 0;
	virtual UInt8 lastBusNum(void) = 0;
	virtual IOPCIAddressSpace getBridgeSpace(void) = 0;
	virtual IODeviceMemory * ioDeviceMemory(void) = 0;

	virtual UInt32 configRead32(IOPCIAddressSpace space, UInt8 offset) = 0;
	virtual void   configWrite32(IOPCIAddressSpace space, UInt8 offset, UInt32 data) = 0;
	virtual UInt16 configRead16(IOPCIAddressSpace space, UInt8 offset) = 0;
	virtual void   configWrite16(IOPCIAddressSpace space, UInt8 offset, UInt16 data) = 0;
	virtual UInt8  configRead8(IOPCIAddressSpace space, UInt8 offset) = 0;
	virtual void   configWrite8(IOPCIAddressSpace space, UInt8 offset, UInt8 data) = 0;

	/* A host bridge's subclass sets up its hardware here (start calls it). */
	virtual bool configure(IOService * provider);

	/* A host bridge reports the windows it decodes, before start returns
	 * to IOPCIBridge::start. */
	virtual bool addBridgeMemoryRange(IOPhysicalAddress64 start, IOPhysicalLength64 length,
	    bool host);
	virtual bool addBridgePrefetchableMemoryRange(IOPhysicalAddress64 start,
	    IOPhysicalLength64 length, bool host);
	virtual bool addBridgeIORange(IOByteCount start, IOByteCount length);

	/* Nubs. */
	virtual void probeBus(IOService * provider, UInt8 busNum);
	virtual bool publishNub(IOPCIDevice * nub, UInt32 index);
	virtual bool initializeNub(IOPCIDevice * nub, OSDictionary * from);
	virtual IOReturn getNubResources(IOService * nub);
	virtual bool matchNubWithPropertyTable(IOService * nub, OSDictionary * table, SInt32 * score);
	virtual bool compareNubName(const IOService * nub, OSString * name,
	    OSString ** matched = NULL) const;
	virtual bool pciMatchNub(IOPCIDevice * nub, OSDictionary * table, SInt32 * score);

	/* Capabilities of any function on this bridge's buses. */
	virtual UInt32 findPCICapability(IOPCIAddressSpace space, UInt8 capabilityID,
	    UInt8 * offset = NULL);
	virtual UInt32 extendedFindPCICapability(IOPCIAddressSpace space, UInt32 capabilityID,
	    IOByteCount * offset = NULL);

	/* Power: a function's PCI power state (D0..D3) and its saved header. */
	virtual IOReturn setDevicePowerState(IOPCIDevice * device, unsigned long powerState);
	virtual IOReturn saveDeviceState(IOPCIDevice * device, IOOptionBits options = 0);
	virtual IOReturn restoreDeviceState(IOPCIDevice * device, IOOptionBits options = 0);

	/* Internal. */
	bool isHostBridge(void) const;
	IOPCIMessagedInterruptController * messagedInterruptController(void);
	IOReturn messagedInterruptAddress(UInt32 vector, UInt32 message[3]);
	bool resolveIntx(IOPCIDevice * nub, UInt8 pin, UInt32 * gsi);
	bool addRange(UInt32 type, UInt64 start, UInt64 length);

	/* Room for the class to grow without moving its subclasses' methods.
	 * The driver ABI of this family is Minkar's own (Docs/Licensing.md);
	 * the number of slots is the family's choice. */
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 0);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 1);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 2);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 3);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 4);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 5);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 6);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 7);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 8);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 9);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 10);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 11);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 12);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 13);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 14);
	OSMetaClassDeclareReservedUnused(IOPCIBridge, 15);
};

/* The bus behind a PCI-to-PCI bridge; its provider is the bridge's nub. */
class IOPCI2PCIBridge : public IOPCIBridge
{
	OSDeclareDefaultStructors(IOPCI2PCIBridge)

protected:
	IOPCIDevice * fBridgeDevice;

public:
	virtual IOService * probe(IOService * provider, SInt32 * score) APPLE_KEXT_OVERRIDE;
	virtual bool start(IOService * provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService * provider) APPLE_KEXT_OVERRIDE;

	virtual UInt8 firstBusNum(void) APPLE_KEXT_OVERRIDE;
	virtual UInt8 lastBusNum(void) APPLE_KEXT_OVERRIDE;
	virtual IOPCIAddressSpace getBridgeSpace(void) APPLE_KEXT_OVERRIDE;
	virtual IODeviceMemory * ioDeviceMemory(void) APPLE_KEXT_OVERRIDE;

	virtual UInt32 configRead32(IOPCIAddressSpace space, UInt8 offset) APPLE_KEXT_OVERRIDE;
	virtual void   configWrite32(IOPCIAddressSpace space, UInt8 offset, UInt32 data) APPLE_KEXT_OVERRIDE;
	virtual UInt16 configRead16(IOPCIAddressSpace space, UInt8 offset) APPLE_KEXT_OVERRIDE;
	virtual void   configWrite16(IOPCIAddressSpace space, UInt8 offset, UInt16 data) APPLE_KEXT_OVERRIDE;
	virtual UInt8  configRead8(IOPCIAddressSpace space, UInt8 offset) APPLE_KEXT_OVERRIDE;
	virtual void   configWrite8(IOPCIAddressSpace space, UInt8 offset, UInt8 data) APPLE_KEXT_OVERRIDE;

	/* Room for the class to grow without moving its subclasses' methods.
	 * The driver ABI of this family is Minkar's own (Docs/Licensing.md);
	 * the number of slots is the family's choice. */
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 0);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 1);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 2);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 3);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 4);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 5);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 6);
	OSMetaClassDeclareReservedUnused(IOPCI2PCIBridge, 7);
};

#endif /* _IOKIT_PCI_IOPCIBRIDGE_H */
