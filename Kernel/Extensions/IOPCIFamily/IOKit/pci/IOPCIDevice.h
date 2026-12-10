/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * IOPCIDevice: the nub of one PCI function. A driver matches on it and
 * reaches the function's configuration space, its memory and I/O ranges,
 * its interrupts and its power states through it.
 *
 * Written for Minkar in a clean room, from the users of this header in the
 * tree (the drivers in Kernel/Extensions, IOACPIFamily, IOGraphics and
 * IOPCIConfigurator.cpp), the PCI Local Bus and PCI Express Base
 * specifications, the PCI Bus Power Management Interface specification and
 * the IEEE 1275 PCI bus binding (for the "reg" encoding).
 */

#ifndef _IOKIT_PCI_IOPCIDEVICE_H
#define _IOKIT_PCI_IOPCIDEVICE_H

#include <IOKit/IOService.h>
#include <IOKit/IODeviceMemory.h>
#include <IOKit/IOMemoryDescriptor.h>
#include <IOKit/pci/IOPCIFamilyDefinitions.h>

/*
 * The address of a function, or of one of its ranges, as the first cell of
 * an IEEE 1275 PCI "reg" entry (phys.hi): npt000ss bbbbbbbb dddddfff
 * rrrrrrrr, read as a little-endian 32-bit word. For configuration cycles
 * the bits above the bus number carry the upper four bits of a PCI Express
 * register offset instead ("es").
 */
union IOPCIAddressSpace {
	UInt32 bits;
	struct {
		unsigned int registerNum : 8;
		unsigned int functionNum : 3;
		unsigned int deviceNum   : 5;
		unsigned int busNum      : 8;
		unsigned int space       : 2;
		unsigned int resv        : 3;
		unsigned int t           : 1;   /* aliased */
		unsigned int prefetch    : 1;
		unsigned int reloc       : 1;   /* "n": the address is absolute */
	} s;
	struct {
		unsigned int registerNum         : 8;
		unsigned int functionNum         : 3;
		unsigned int deviceNum           : 5;
		unsigned int busNum              : 8;
		unsigned int registerNumExtended : 4;
		unsigned int resv                : 4;
	} es;
};
typedef union IOPCIAddressSpace IOPCIAddressSpace;

/* One IEEE 1275 "reg" or "assigned-addresses" entry: 3 address cells, 2 size cells. */
struct IOPCIPhysicalAddress {
	IOPCIAddressSpace physHi;
	UInt32            physMid;
	UInt32            physLo;
	UInt32            lengthHi;
	UInt32            lengthLo;
};
typedef struct IOPCIPhysicalAddress IOPCIPhysicalAddress;

/* The "ss" field. */
enum {
	kIOPCIConfigSpace      = 0,
	kIOPCIIOSpace          = 1,
	kIOPCI32BitMemorySpace = 2,
	kIOPCI64BitMemorySpace = 3
};

/* bus:device:function, for printf("%u:%u:%u"). */
#define PCI_ADDRESS_TUPLE(entry) \
	(entry)->space.s.busNum, (entry)->space.s.deviceNum, (entry)->space.s.functionNum

/* Configuration registers, by their traditional names. */
enum {
	kIOPCIConfigVendorID         = kIOPCIConfigurationOffsetVendorID,
	kIOPCIConfigDeviceID         = kIOPCIConfigurationOffsetDeviceID,
	kIOPCIConfigCommand          = kIOPCIConfigurationOffsetCommand,
	kIOPCIConfigStatus           = kIOPCIConfigurationOffsetStatus,
	kIOPCIConfigRevisionID       = kIOPCIConfigurationOffsetRevisionID,
	kIOPCIConfigClassCode        = kIOPCIConfigurationOffsetClassCode,
	kIOPCIConfigCacheLineSize    = kIOPCIConfigurationOffsetCacheLineSize,
	kIOPCIConfigLatencyTimer     = kIOPCIConfigurationOffsetLatencyTimer,
	kIOPCIConfigHeaderType       = kIOPCIConfigurationOffsetHeaderType,
	kIOPCIConfigBIST             = kIOPCIConfigurationOffsetBIST,
	kIOPCIConfigBaseAddress0     = kIOPCIConfigurationOffsetBaseAddress0,
	kIOPCIConfigBaseAddress1     = kIOPCIConfigurationOffsetBaseAddress1,
	kIOPCIConfigBaseAddress2     = kIOPCIConfigurationOffsetBaseAddress2,
	kIOPCIConfigBaseAddress3     = kIOPCIConfigurationOffsetBaseAddress3,
	kIOPCIConfigBaseAddress4     = kIOPCIConfigurationOffsetBaseAddress4,
	kIOPCIConfigBaseAddress5     = kIOPCIConfigurationOffsetBaseAddress5,
	kIOPCIConfigCardBusCISPtr    = kIOPCIConfigurationOffsetCardBusCISPtr,
	kIOPCIConfigSubSystemVendorID = kIOPCIConfigurationOffsetSubSystemVendorID,
	kIOPCIConfigSubSystemID      = kIOPCIConfigurationOffsetSubSystemID,
	kIOPCIConfigExpansionROMBase = kIOPCIConfigurationOffsetExpansionROMBase,
	kIOPCIConfigCapabilitiesPtr  = kIOPCIConfigurationOffsetCapabilitiesPtr,
	kIOPCIConfigInterruptLine    = kIOPCIConfigurationOffsetInterruptLine,
	kIOPCIConfigInterruptPin     = kIOPCIConfigurationOffsetInterruptPin,
	kIOPCIConfigMinimumGrant     = kIOPCIConfigurationOffsetMinimumGrant,
	kIOPCIConfigMaximumLatency   = kIOPCIConfigurationOffsetMaximumLatency
};

/* Capability IDs, by their traditional names. */
enum {
	kIOPCIPowerManagementCapability = kIOPCICapabilityIDPowerManagement,
	kIOPCIAGPCapability             = kIOPCICapabilityIDAGP,
	kIOPCIVitalProductDataCapability = kIOPCICapabilityIDVitalProductData,
	kIOPCISlotIDCapability          = kIOPCICapabilityIDSlotID,
	kIOPCIMSICapability             = kIOPCICapabilityIDMSI,
	kIOPCICPCIHotswapCapability     = kIOPCICapabilityIDCPCIHotswap,
	kIOPCIPCIXCapability            = kIOPCICapabilityIDPCIX,
	kIOPCILDTCapability             = kIOPCICapabilityIDLDT,
	kIOPCIVendorSpecificCapability  = kIOPCICapabilityIDVendorSpecific,
	kIOPCIDebugPortCapability       = kIOPCICapabilityIDDebugPort,
	kIOPCICPCIResourceControlCapability = kIOPCICapabilityIDCPCIResourceControl,
	kIOPCIHotplugCapability         = kIOPCICapabilityIDHotplug,
	kIOPCIAGP8Capability            = kIOPCICapabilityIDAGP8,
	kIOPCISecureCapability          = kIOPCICapabilityIDSecure,
	kIOPCIPCIExpressCapability      = kIOPCICapabilityIDPCIExpress,
	kIOPCIMSIXCapability            = kIOPCICapabilityIDMSIX,
	kIOPCIFPBCapability             = kIOPCICapabilityIDFPB
};

/*
 * PCI Express capability registers used by the family (PCI Express Base
 * specification, 7.5.3): Link Capabilities bit 20, Link Status bit 13.
 */
enum {
	kLinkCapDataLinkLayerActiveReportingCapable = (1 << 20),
	kLinkStatusDataLinkLayerLinkActive          = (1 << 13),
	kSlotCapHotplug                             = (1 << 6)
};

/*
 * Interrupt types a PCI function's sources may have, on top of
 * kIOInterruptTypeEdge/Level: a message-signalled source (MSI), and one
 * from an MSI-X table.
 */
enum {
	kIOInterruptTypePCIMessaged  = 0x00010000,
	kIOInterruptTypePCIMessagedX = 0x00020000
};

/*
 * The power states of a nub (and of a bridge). The paused state keeps the
 * function's configuration while its driver is quiesced, so the
 * configurator can move its ranges; it was added after the others and is
 * ordered between doze and on (IOPCIFamily/pause.rtf).
 */
enum {
	kIOPCIDeviceOffState        = 0,
	kIOPCIDeviceDozeState       = 1,
	kIOPCIDeviceOnState         = 2,
	kIOPCIDevicePausedState     = 3,
	kIOPCIDevicePowerStateCount = 4
};

/* Properties the family puts on nubs and bridges. */
#define kIOPCIDeviceDeviceTreeEntryKey "IOPCIDeviceDeviceTreeEntry"
#define kIOPCIHotPlugKey               "IOPCIHotPlug"
#define kIOPCILinkChangeKey            "IOPCILinkChange"
#define kIOPCITunnelLinkChangeKey      "IOPCITunnelLinkChange"
#define kIOPCITunnelBootDeferKey       "IOPCITunnelBootDefer"
#define kIOPCITunnelledKey             "IOPCITunnelled"
#define kIOPCIOnlineKey                "IOPCIOnline"
#define kIOPCIConfiguredKey            "IOPCIConfigured"
#define kIOPCIResourcedKey             "IOPCIResourced"
#define kIOPCIPauseCompatibleKey       "IOPCIPauseCompatible"
#define kIOPCITunnelCompatibleKey      "IOPCITunnelCompatible"
#define kIOPCIMSIModeKey               "IOPCIMSIMode"
#define kIOPCIASPMDefaultKey           "pci-aspm-default"

class IOPCIBridge;
class IOPCI2PCIBridge;
class IOPCIConfigurator;
class IOPCIMessagedInterruptController;
struct IOPCIDeviceExpansionData;

class IOPCIDevice : public IOService
{
	OSDeclareDefaultStructors(IOPCIDevice)

	friend class IOPCIBridge;
	friend class IOPCI2PCIBridge;
	friend class IOPCIConfigurator;
	friend class IOPCIMessagedInterruptController;

public:
	/* The bridge the function is on, and its address. */
	IOPCIBridge *              parent;
	IOPCIAddressSpace          space;
	/* The family's own state (IOPCIPrivate.h). */
	IOPCIDeviceExpansionData * reserved;

	/* IOService */
	virtual bool init(OSDictionary * propTable = NULL) APPLE_KEXT_OVERRIDE;
	virtual bool init(IORegistryEntry * from, const IORegistryPlane * inPlane) APPLE_KEXT_OVERRIDE;
	virtual void free(void) APPLE_KEXT_OVERRIDE;
	virtual bool attach(IOService * provider) APPLE_KEXT_OVERRIDE;
	virtual void detach(IOService * provider) APPLE_KEXT_OVERRIDE;
	virtual bool matchPropertyTable(OSDictionary * table, SInt32 * score) APPLE_KEXT_OVERRIDE;
	virtual bool compareName(OSString * name, OSString ** matched = NULL) const APPLE_KEXT_OVERRIDE;
	virtual IOService * matchLocation(IOService * client) APPLE_KEXT_OVERRIDE;
	virtual IOReturn getResources(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setPowerState(unsigned long state, IOService * whatDevice) APPLE_KEXT_OVERRIDE;
	/* Registering the pin source turns unused messages off (IOPCIDevice.cpp). */
	virtual IOReturn registerInterrupt(int source, OSObject * target,
	    IOInterruptAction handler, void * refCon = NULL) APPLE_KEXT_OVERRIDE;

	/* Configuration space of any function, through this one's bridge. */
	virtual UInt32 configRead32(IOPCIAddressSpace space, UInt8 offset);
	virtual void   configWrite32(IOPCIAddressSpace space, UInt8 offset, UInt32 data);

	/* This function's configuration space: offsets up to 4095 (PCI Express). */
	UInt32 configRead32(IOByteCount offset);
	UInt16 configRead16(IOByteCount offset);
	UInt8  configRead8(IOByteCount offset);
	void   configWrite32(IOByteCount offset, UInt32 data);
	void   configWrite16(IOByteCount offset, UInt16 data);
	void   configWrite8(IOByteCount offset, UInt8 data);

	UInt32 extendedConfigRead32(IOByteCount offset);
	UInt16 extendedConfigRead16(IOByteCount offset);
	UInt8  extendedConfigRead8(IOByteCount offset);
	void   extendedConfigWrite32(IOByteCount offset, UInt32 data);
	void   extendedConfigWrite16(IOByteCount offset, UInt16 data);
	void   extendedConfigWrite8(IOByteCount offset, UInt8 data);

	/* Sets the bits of mask in a 32-bit register to value; returns the old value. */
	virtual UInt32 setConfigBits(UInt8 offset, UInt32 mask, UInt32 value);

	/* The command register's enables; each returns the old setting. */
	virtual bool setMemoryEnable(bool enable);
	virtual bool setIOEnable(bool enable, bool exclusive = false);
	virtual bool setBusMasterEnable(bool enable);

	virtual UInt8 getBusNumber(void);
	virtual UInt8 getDeviceNumber(void);
	virtual UInt8 getFunctionNumber(void);

	/* A range by its base address register (kIOPCIConfigBaseAddress0... or
	 * kIOPCIConfigExpansionROMBase). Not retained for the caller. */
	virtual IODeviceMemory * getDeviceMemoryWithRegister(UInt8 reg);
	virtual IOMemoryMap * mapDeviceMemoryWithRegister(UInt8 reg, IOOptionBits options = 0);

	/* The bridge's I/O space, and port access in it. Without a map, the
	 * function's first I/O range is used. */
	virtual IODeviceMemory * ioDeviceMemory(void);
	virtual void   ioWrite32(UInt16 offset, UInt32 value, IOMemoryMap * map = NULL);
	virtual void   ioWrite16(UInt16 offset, UInt16 value, IOMemoryMap * map = NULL);
	virtual void   ioWrite8(UInt16 offset, UInt8 value, IOMemoryMap * map = NULL);
	virtual UInt32 ioRead32(UInt16 offset, IOMemoryMap * map = NULL);
	virtual UInt16 ioRead16(UInt16 offset, IOMemoryMap * map = NULL);
	virtual UInt8  ioRead8(UInt16 offset, IOMemoryMap * map = NULL);

	/*
	 * Capabilities. findPCICapability returns the offset of the first
	 * capability capabilityID after *offset (from the start when offset is
	 * NULL or *offset is 0), 0 when there is none, and stores it in *offset.
	 * extendedFindPCICapability also finds PCI Express extended
	 * capabilities, whose IDs are given negated
	 * (kIOPCIExpressCapabilityID...).
	 */
	virtual UInt32 findPCICapability(UInt8 capabilityID, UInt8 * offset = NULL);
	virtual UInt32 extendedFindPCICapability(UInt32 capabilityID, IOByteCount * offset = NULL);

	/* PCI Bus Power Management. */
	virtual bool     hasPCIPowerManagement(IOOptionBits state = 0);
	virtual IOReturn enablePCIPowerManagement(IOOptionBits state = kPCIPMCSDefaultEnableBits);

	/* Wake from this function (PME), through the platform. */
	virtual IOReturn setDeviceWakeEnable(bool enable);

	/* Saves and restores the function's standard header and its MSI state. */
	virtual IOReturn saveDeviceState(IOOptionBits options = 0);
	virtual IOReturn restoreDeviceState(IOOptionBits options = 0);

	/* The configurator moved the function's ranges: read them again. */
	virtual IOReturn relocate(bool paused);

	/* Internal: the family's per-function setup and teardown. */
	bool     initReserved(void);
	void     probeCapabilities(void);
	IOReturn setupMessagedInterrupts(void);
	void     messagedInterruptEnable(bool enable, UInt32 index);
	void     messagedInterruptMask(bool mask, UInt32 index);
	bool     messagedInterruptCanMask(void);
	bool     messagedEntry(int source, UInt32 * entry);
	IOReturn messagedVectorAssign(UInt32 entry, bool * assigned);
	void     messagedVectorRelease(UInt32 entry);
	UInt32   ioPort(UInt16 offset, IOMemoryMap * map);
	UInt16   updateCommand(UInt16 clear, UInt16 set);

	/* Room for the class to grow without moving its subclasses' methods.
	 * The driver ABI of this family is Minkar's own (Docs/Licensing.md);
	 * the number of slots is the family's choice. */
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 0);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 1);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 2);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 3);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 4);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 5);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 6);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 7);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 8);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 9);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 10);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 11);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 12);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 13);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 14);
	OSMetaClassDeclareReservedUnused(IOPCIDevice, 15);
};

#endif /* _IOKIT_PCI_IOPCIDEVICE_H */
