/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * IOACPIPlatformDevice: a device of the ACPI namespace. Every request
 * about ACPI goes to the platform expert, which owns the interpreter;
 * the device adds the namespace node it stands for.
 *
 * Written for Minkar in a clean room, from the class's users (the ACPI
 * platform expert, IOPCIFamily, IOGraphics), the methods the kext exports
 * and the ACPI specification.
 */

#include <IOKit/IOLib.h>
#include <IOKit/pwr_mgt/RootDomain.h>
#include <architecture/i386/pio.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>
#include "ACPIPlatformExpert.h"

#undef  super
#define super IOPlatformDevice

OSDefineMetaClassAndStructors(IOACPIPlatformDevice, IOPlatformDevice);

/* The platform expert, which owns the interpreter. */
static inline ACPIPlatformExpert *
expertOf(const IOACPIPlatformDevice *device)
{
	(void)device;
	return OSDynamicCast(ACPIPlatformExpert, IOService::getPlatform());
}

bool
IOACPIPlatformDevice::init(IOService *platform, void *handle, OSDictionary *properties)
{
	if (!super::init(properties)) {
		return false;
	}
	_platform = platform;
	_deviceHandle = handle;
	_deviceType = kIOACPIDeviceTypeDevice;
	return true;
}

void
IOACPIPlatformDevice::free(void)
{
	super::free();
}

/* A name matches the device's own, its _HID or one of its _CIDs. */
bool
IOACPIPlatformDevice::compareName(OSString *name, OSString **matched) const
{
	static const char *keys[] = { kACPIDeviceHardwareIDKey, kACPICompatibleIDKey };

	if (super::compareName(name, matched)) {
		return true;
	}
	for (unsigned k = 0; k < sizeof(keys) / sizeof(keys[0]); k++) {
		OSObject *value = getProperty(keys[k]);
		OSString *s = OSDynamicCast(OSString, value);
		OSArray *a = OSDynamicCast(OSArray, value);

		if (s != NULL && s->isEqualTo(name)) {
			goto found;
		}
		for (unsigned i = 0; a != NULL && i < a->getCount(); i++) {
			if (name->isEqualTo(a->getObject(i))) {
				goto found;
			}
		}
	}
	return false;
found:
	if (matched != NULL) {
		name->retain();
		*matched = name;
	}
	return true;
}

/* In the ACPI plane a device is named by its node, "name@_ADR". */
bool
IOACPIPlatformDevice::getPathComponent(char *path, int *length,
    const IORegistryPlane *plane) const
{
	return super::getPathComponent(path, length, plane);
}

bool
IOACPIPlatformDevice::attachToParent(IORegistryEntry *parent,
    const IORegistryPlane *plane)
{
	return super::attachToParent(parent, plane);
}

void
IOACPIPlatformDevice::detachFromParent(IORegistryEntry *parent,
    const IORegistryPlane *plane)
{
	super::detachFromParent(parent, plane);
}

IOReturn
IOACPIPlatformDevice::getResources(void)
{
	return super::getResources();
}

#pragma mark Objects

IOReturn
IOACPIPlatformDevice::validateObject(const OSSymbol *objectName)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->validateObject(this, objectName) : kIOReturnNotReady;
}

IOReturn
IOACPIPlatformDevice::validateObject(const char *objectName)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->validateObject(this, objectName) : kIOReturnNotReady;
}

IOReturn
IOACPIPlatformDevice::evaluateObject(const OSSymbol *objectName, OSObject **result,
    OSObject *params[], IOItemCount paramCount, IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->evaluateObject(this, objectName, result, params, paramCount,
	           options) : kIOReturnNotReady;
}

IOReturn
IOACPIPlatformDevice::evaluateObject(const char *objectName, OSObject **result,
    OSObject *params[], IOItemCount paramCount, IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->evaluateObject(this, objectName, result, params, paramCount,
	           options) : kIOReturnNotReady;
}

/* An object whose value is a number. */
static IOReturn
numberOf(IOReturn ret, OSObject *obj, UInt64 *value)
{
	OSNumber *n = OSDynamicCast(OSNumber, obj);

	if (ret == kIOReturnSuccess) {
		if (n != NULL) {
			*value = n->unsigned64BitValue();
		} else {
			ret = kIOReturnBadArgument;
		}
	}
	OSSafeReleaseNULL(obj);
	return ret;
}

IOReturn
IOACPIPlatformDevice::evaluateInteger(const OSSymbol *objectName, UInt64 *resultInt64,
    OSObject *params[], IOItemCount paramCount, IOOptionBits options)
{
	OSObject *obj = NULL;
	IOReturn ret;

	if (resultInt64 == NULL) {
		return kIOReturnBadArgument;
	}
	ret = evaluateObject(objectName, &obj, params, paramCount, options);
	return numberOf(ret, obj, resultInt64);
}

IOReturn
IOACPIPlatformDevice::evaluateInteger(const char *objectName, UInt64 *resultInt64,
    OSObject *params[], IOItemCount paramCount, IOOptionBits options)
{
	OSObject *obj = NULL;
	IOReturn ret;

	if (resultInt64 == NULL) {
		return kIOReturnBadArgument;
	}
	ret = evaluateObject(objectName, &obj, params, paramCount, options);
	return numberOf(ret, obj, resultInt64);
}

IOReturn
IOACPIPlatformDevice::evaluateInteger(const OSSymbol *objectName, UInt32 *resultInt32,
    OSObject *params[], IOItemCount paramCount, IOOptionBits options)
{
	UInt64 value = 0;
	IOReturn ret;

	if (resultInt32 == NULL) {
		return kIOReturnBadArgument;
	}
	ret = evaluateInteger(objectName, &value, params, paramCount, options);
	if (ret == kIOReturnSuccess) {
		*resultInt32 = (UInt32)value;
	}
	return ret;
}

IOReturn
IOACPIPlatformDevice::evaluateInteger(const char *objectName, UInt32 *resultInt32,
    OSObject *params[], IOItemCount paramCount, IOOptionBits options)
{
	UInt64 value = 0;
	IOReturn ret;

	if (resultInt32 == NULL) {
		return kIOReturnBadArgument;
	}
	ret = evaluateInteger(objectName, &value, params, paramCount, options);
	if (ret == kIOReturnSuccess) {
		*resultInt32 = (UInt32)value;
	}
	return ret;
}

const OSData *
IOACPIPlatformDevice::getACPITableData(const char *tableName, UInt32 tableInstance) const
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->getACPITableData(tableName, tableInstance) : NULL;
}

void *
IOACPIPlatformDevice::getDeviceHandle(void) const
{
	return _deviceHandle;
}

/* Without _STA a device is present, enabled, shown and working. */
UInt32
IOACPIPlatformDevice::getDeviceStatus(void) const
{
	UInt32 status = 0;

	if (const_cast<IOACPIPlatformDevice *>(this)->evaluateInteger(
		    kACPIDeviceStatusKey, &status) != kIOReturnSuccess) {
		status = kIOACPIDeviceStatusPresent | kIOACPIDeviceStatusEnabled |
		    kIOACPIDeviceStatusShowInUI | kIOACPIDeviceStatusFunctioning;
	}
	return status;
}

UInt32
IOACPIPlatformDevice::getDeviceType(void) const
{
	return _deviceType;
}

void
IOACPIPlatformDevice::setDeviceType(UInt32 type)
{
	_deviceType = type;
}

#pragma mark Address spaces, lock and events

IOReturn
IOACPIPlatformDevice::registerAddressSpaceHandler(IOACPIAddressSpaceID spaceID,
    IOACPIAddressSpaceHandler handler, void *context, IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->registerAddressSpaceHandler(this, spaceID, handler, context,
	           options) : kIOReturnNotReady;
}

void
IOACPIPlatformDevice::unregisterAddressSpaceHandler(IOACPIAddressSpaceID spaceID,
    IOACPIAddressSpaceHandler handler, IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	if (pe != NULL) {
		pe->unregisterAddressSpaceHandler(this, spaceID, handler, options);
	}
}

IOReturn
IOACPIPlatformDevice::readAddressSpace(UInt64 *value, IOACPIAddressSpaceID spaceID,
    IOACPIAddress address, UInt32 bitWidth, UInt32 bitOffset, IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->readAddressSpace(value, spaceID, address, bitWidth, bitOffset,
	           options) : kIOReturnNotReady;
}

IOReturn
IOACPIPlatformDevice::writeAddressSpace(UInt64 value, IOACPIAddressSpaceID spaceID,
    IOACPIAddress address, UInt32 bitWidth, UInt32 bitOffset, IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->writeAddressSpace(value, spaceID, address, bitWidth, bitOffset,
	           options) : kIOReturnNotReady;
}

IOReturn
IOACPIPlatformDevice::acquireGlobalLock(UInt32 *lockToken, const mach_timespec_t *timeout)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->acquireGlobalLock(this, lockToken, timeout) : kIOReturnNotReady;
}

void
IOACPIPlatformDevice::releaseGlobalLock(UInt32 lockToken)
{
	ACPIPlatformExpert *pe = expertOf(this);

	if (pe != NULL) {
		pe->releaseGlobalLock(this, lockToken);
	}
}

/*
 * What the expert gives back, unchanged: the event's interrupt source on
 * this device, or a negative value (ACPIPlatformExpert.cpp, APSL 2.0:
 * installDeviceInterruptForFixedEvent and installDeviceInterruptForGPE
 * return an SInt32). Without an expert, -1.
 */
IOReturn
IOACPIPlatformDevice::installInterruptForFixedEvent(UInt32 fixedEvent)
{
	ACPIPlatformExpert *pe = expertOf(this);

	if (pe == NULL) {
		return -1;
	}
	return (IOReturn)pe->installDeviceInterruptForFixedEvent(this, fixedEvent);
}

IOReturn
IOACPIPlatformDevice::installInterruptForGPE(UInt32 gpeNumber, void *gpeBlockDevice,
    IOOptionBits options)
{
	ACPIPlatformExpert *pe = expertOf(this);

	if (pe == NULL) {
		return -1;
	}
	return (IOReturn)pe->installDeviceInterruptForGPE(this, gpeNumber,
	           gpeBlockDevice, options);
}

#pragma mark Power

/* D0 and D3 need _PS0/_PS3 (or _PR0/_PR3); D1 and D2 the same. */
bool
IOACPIPlatformDevice::hasACPIPowerStateSupport(UInt32 powerState) const
{
	char ps[5] = "_PS0", pr[5] = "_PR0";
	IOACPIPlatformDevice *self = const_cast<IOACPIPlatformDevice *>(this);

	if (powerState >= kIOACPIDevicePowerStateCount) {
		return false;
	}
	ps[3] = pr[3] = (char)('0' + powerState);
	return self->validateObject(ps) == kIOReturnSuccess ||
	       self->validateObject(pr) == kIOReturnSuccess;
}

bool
IOACPIPlatformDevice::hasSystemWakeCapability(void) const
{
	return const_cast<IOACPIPlatformDevice *>(this)->validateObject("_PRW") ==
	       kIOReturnSuccess;
}

IOReturn
IOACPIPlatformDevice::setSystemWakeCapabilityEnable(bool enable)
{
	ACPIPlatformExpert *pe = expertOf(this);

	return pe ? pe->setDeviceWakeEnable(this, enable) : kIOReturnNotReady;
}

IOReturn
IOACPIPlatformDevice::initACPIPowerManagement(IOService *powerClient)
{
	_powerClient = powerClient;
	return kIOReturnSuccess;
}

void
IOACPIPlatformDevice::stopACPIPowerManagement(IOService *powerClient)
{
	if (_powerClient == powerClient) {
		_powerClient = NULL;
		_powerManagementEnabled = false;
	}
}

IOReturn
IOACPIPlatformDevice::setACPIPowerManagementEnable(bool enable, UInt32 powerState,
    UInt32 options)
{
	(void)options;
	_powerManagementEnabled = enable;
	if (enable) {
		ACPIPlatformExpert *pe = expertOf(this);

		return pe ? pe->setDevicePowerState(this, powerState) : kIOReturnNotReady;
	}
	return kIOReturnSuccess;
}

IOReturn
IOACPIPlatformDevice::setPowerState(unsigned long powerState, IOService *whatDevice)
{
	(void)whatDevice;
	if (_powerManagementEnabled) {
		ACPIPlatformExpert *pe = expertOf(this);

		if (pe != NULL) {
			pe->setDevicePowerState(this, (UInt32)powerState);
		}
	}
	return IOPMAckImplied;
}

#pragma mark I/O ports

/* ACPI devices name absolute I/O ports. */
UInt32
IOACPIPlatformDevice::ioRead32(UInt16 offset, IOMemoryMap *map)
{
	(void)map;
	return inl(offset);
}

UInt16
IOACPIPlatformDevice::ioRead16(UInt16 offset, IOMemoryMap *map)
{
	(void)map;
	return inw(offset);
}

UInt8
IOACPIPlatformDevice::ioRead8(UInt16 offset, IOMemoryMap *map)
{
	(void)map;
	return inb(offset);
}

void
IOACPIPlatformDevice::ioWrite32(UInt16 offset, UInt32 value, IOMemoryMap *map)
{
	(void)map;
	outl(offset, value);
}

void
IOACPIPlatformDevice::ioWrite16(UInt16 offset, UInt16 value, IOMemoryMap *map)
{
	(void)map;
	outw(offset, value);
}

void
IOACPIPlatformDevice::ioWrite8(UInt16 offset, UInt8 value, IOMemoryMap *map)
{
	(void)map;
	outb(offset, value);
}

OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 0);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 1);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 2);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 3);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 4);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 5);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 6);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 7);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 8);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 9);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 10);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 11);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 12);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 13);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 14);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 15);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 16);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 17);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 18);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 19);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 20);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 21);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 22);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 23);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 24);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 25);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 26);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 27);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 28);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 29);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 30);
OSMetaClassDefineReservedUnused(IOACPIPlatformDevice, 31);
