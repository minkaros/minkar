/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <IOKit/acpi/IOACPIPlatformDevice.h>: a device of the ACPI namespace, and
 * what its clients may ask of ACPI through it (objects, tables, address
 * spaces, the global lock, events, power states). The device passes every
 * request to the ACPI platform expert.
 *
 * Written for Minkar in a clean room, from the class's users (the ACPI
 * platform expert, IOPCIFamily, IOGraphics), the methods the kext exports
 * and the ACPI specification.
 */

#ifndef _IOKIT_IOACPIPLATFORMDEVICE_H
#define _IOKIT_IOACPIPLATFORMDEVICE_H

#include <IOKit/IOService.h>
#include <IOKit/IOPlatformExpert.h>
#include <IOKit/acpi/IOACPITypes.h>

/*
 * MINKAR-INTERFACE-UNSOURCED: the order of the virtual methods, the
 * instance members, initACPIPowerManagement's return type and access, the
 * type of the I/O methods' map parameter and the methods' default
 * arguments matter only to a kext built for the reference platform
 * against the original header (the tree's only client, IOPCIFamily, uses
 * none of them). No allowed input gives them and the reference build has
 * no instance of the class to measure, so they stay as written and the
 * maintainer decides. Left out, because nothing in the tree asks for
 * them: the class's kTypeDevice, kTypeProcessor and kTypePowerResource,
 * and its own power management (power states, joinPMtree).
 */
class IOACPIPlatformDevice : public IOPlatformDevice
{
	OSDeclareDefaultStructors(IOACPIPlatformDevice);

	friend class ACPIPlatformExpert;

protected:
	void           *_deviceHandle;  /* the namespace node */
	UInt32          _deviceType;
	IOService      *_platform;
	IOService      *_powerClient;
	bool            _powerManagementEnabled;

	virtual void free(void) APPLE_KEXT_OVERRIDE;

public:
	/* A device of the namespace node handle, under the platform expert. */
	virtual bool init(IOService *platform, void *handle, OSDictionary *properties);

	virtual bool compareName(OSString *name, OSString **matched = NULL) const APPLE_KEXT_OVERRIDE;
	virtual bool getPathComponent(char *path, int *length,
	    const IORegistryPlane *plane) const APPLE_KEXT_OVERRIDE;
	virtual bool attachToParent(IORegistryEntry *parent,
	    const IORegistryPlane *plane) APPLE_KEXT_OVERRIDE;
	virtual void detachFromParent(IORegistryEntry *parent,
	    const IORegistryPlane *plane) APPLE_KEXT_OVERRIDE;
	virtual IOReturn getResources(void) APPLE_KEXT_OVERRIDE;

	/* Objects of the namespace, relative to this device. */
	virtual IOReturn validateObject(const OSSymbol *objectName);
	virtual IOReturn validateObject(const char *objectName);
	virtual IOReturn evaluateObject(const OSSymbol *objectName,
	    OSObject **result = NULL, OSObject *params[] = NULL,
	    IOItemCount paramCount = 0, IOOptionBits options = 0);
	virtual IOReturn evaluateObject(const char *objectName,
	    OSObject **result = NULL, OSObject *params[] = NULL,
	    IOItemCount paramCount = 0, IOOptionBits options = 0);
	virtual IOReturn evaluateInteger(const OSSymbol *objectName,
	    UInt32 *resultInt32, OSObject *params[] = NULL,
	    IOItemCount paramCount = 0, IOOptionBits options = 0);
	virtual IOReturn evaluateInteger(const char *objectName,
	    UInt32 *resultInt32, OSObject *params[] = NULL,
	    IOItemCount paramCount = 0, IOOptionBits options = 0);
	virtual IOReturn evaluateInteger(const OSSymbol *objectName,
	    UInt64 *resultInt64, OSObject *params[] = NULL,
	    IOItemCount paramCount = 0, IOOptionBits options = 0);
	virtual IOReturn evaluateInteger(const char *objectName,
	    UInt64 *resultInt64, OSObject *params[] = NULL,
	    IOItemCount paramCount = 0, IOOptionBits options = 0);

	/* A table by signature and instance (the first is 1). */
	virtual const OSData *getACPITableData(const char *tableName,
	    UInt32 tableInstance) const;

	virtual void *getDeviceHandle(void) const;
	virtual UInt32 getDeviceStatus(void) const;     /* _STA, or all bits */
	virtual UInt32 getDeviceType(void) const;
	virtual void setDeviceType(UInt32 type);

	/* Address spaces. */
	virtual IOReturn registerAddressSpaceHandler(IOACPIAddressSpaceID spaceID,
	    IOACPIAddressSpaceHandler handler, void *context, IOOptionBits options = 0);
	virtual void unregisterAddressSpaceHandler(IOACPIAddressSpaceID spaceID,
	    IOACPIAddressSpaceHandler handler, IOOptionBits options = 0);
	virtual IOReturn readAddressSpace(UInt64 *value, IOACPIAddressSpaceID spaceID,
	    IOACPIAddress address, UInt32 bitWidth, UInt32 bitOffset,
	    IOOptionBits options = 0);
	virtual IOReturn writeAddressSpace(UInt64 value, IOACPIAddressSpaceID spaceID,
	    IOACPIAddress address, UInt32 bitWidth, UInt32 bitOffset,
	    IOOptionBits options = 0);

	/* The ACPI global lock. */
	virtual IOReturn acquireGlobalLock(UInt32 *lockToken,
	    const mach_timespec_t *timeout = NULL);
	virtual void releaseGlobalLock(UInt32 lockToken);

	/*
	 * ACPI events as this device's interrupts. Each returns what the
	 * platform expert's installDeviceInterruptForFixedEvent and
	 * installDeviceInterruptForGPE return (ACPIPlatformExpert.cpp, APSL
	 * 2.0, an SInt32): the event's interrupt source on this device, or a
	 * negative number if it has none.
	 */
	virtual IOReturn installInterruptForFixedEvent(UInt32 fixedEvent);
	virtual IOReturn installInterruptForGPE(UInt32 gpeNumber,
	    void *gpeBlockDevice, IOOptionBits options);

	/* Power: the D-states the namespace supports, and system wake. */
	virtual bool hasACPIPowerStateSupport(UInt32 powerState) const;
	virtual bool hasSystemWakeCapability(void) const;
	virtual IOReturn setSystemWakeCapabilityEnable(bool enable);
	virtual IOReturn initACPIPowerManagement(IOService *powerClient);
	virtual void stopACPIPowerManagement(IOService *powerClient);
	virtual IOReturn setACPIPowerManagementEnable(bool enable,
	    UInt32 powerState, UInt32 options);
	virtual IOReturn setPowerState(unsigned long powerState,
	    IOService *whatDevice) APPLE_KEXT_OVERRIDE;

	/* I/O ports. */
	virtual UInt32 ioRead32(UInt16 offset, IOMemoryMap *map = NULL);
	virtual UInt16 ioRead16(UInt16 offset, IOMemoryMap *map = NULL);
	virtual UInt8 ioRead8(UInt16 offset, IOMemoryMap *map = NULL);
	virtual void ioWrite32(UInt16 offset, UInt32 value, IOMemoryMap *map = NULL);
	virtual void ioWrite16(UInt16 offset, UInt16 value, IOMemoryMap *map = NULL);
	virtual void ioWrite8(UInt16 offset, UInt8 value, IOMemoryMap *map = NULL);

	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 0);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 1);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 2);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 3);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 4);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 5);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 6);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 7);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 8);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 9);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 10);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 11);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 12);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 13);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 14);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 15);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 16);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 17);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 18);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 19);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 20);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 21);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 22);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 23);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 24);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 25);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 26);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 27);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 28);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 29);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 30);
	OSMetaClassDeclareReservedUnused(IOACPIPlatformDevice, 31);
};

#endif /* _IOKIT_IOACPIPLATFORMDEVICE_H */
