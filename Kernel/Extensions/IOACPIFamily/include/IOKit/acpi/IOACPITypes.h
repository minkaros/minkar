/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <IOKit/acpi/IOACPITypes.h>: the types and constants of the ACPI
 * platform's interface (address spaces, device power states, the ACPI
 * registry plane and its property keys).
 *
 * Written for Minkar in a clean room, from the interface's users (the ACPI
 * platform expert, IOPCIFamily) and the ACPI specification.
 */

#ifndef _IOKIT_IOACPITYPES_H
#define _IOKIT_IOACPITYPES_H

#include <IOKit/IOTypes.h>

#ifdef KERNEL
#include <IOKit/IORegistryEntry.h>
#include <libkern/c++/OSSymbol.h>
#endif

/* The registry plane of the ACPI namespace, and its property keys. */
#define kIOACPIPlane                    "IOACPIPlane"
#define IOACPIPlane                     kIOACPIPlane
#define kACPIDeviceHardwareIDKey        "_HID"
#define kACPIDeviceUniqueIDKey          "_UID"
#define kACPIDeviceAddressKey           "_ADR"
#define kACPIDeviceStatusKey            "_STA"
#define kACPICompatibleIDKey            "_CID"

#ifdef KERNEL
extern const IORegistryPlane *gIOACPIPlane;
extern const OSSymbol *gIOACPIHardwareIDKey;
extern const OSSymbol *gIOACPIUniqueIDKey;
extern const OSSymbol *gIOACPIAddressKey;
extern const OSSymbol *gIOACPIDeviceStatusKey;
#endif

/* Address spaces (ACPI, Generic Address Structure). */
typedef UInt32 IOACPIAddressSpaceID;
enum {
	kIOACPIAddressSpaceIDSystemMemory       = 0,
	kIOACPIAddressSpaceIDSystemIO           = 1,
	kIOACPIAddressSpaceIDPCIConfiguration   = 2,
	kIOACPIAddressSpaceIDEmbeddedController = 3,
	kIOACPIAddressSpaceIDSMBus              = 4,
};

/* An address in one of those spaces; in PCI configuration space, the
 * register of a function by segment, bus, device and function. */
typedef union {
	UInt64 addr64;
	struct {
		unsigned int offset    : 16;
		unsigned int function  : 3;
		unsigned int device    : 5;
		unsigned int bus       : 8;
		unsigned int segment   : 16;
		unsigned int reserved  : 16;
	} pci;
} IOACPIAddress;

/* What an address space handler is asked to do. */
enum {
	kIOACPIAddressSpaceOpRead  = 0,
	kIOACPIAddressSpaceOpWrite = 1,
};

typedef IOReturn (*IOACPIAddressSpaceHandler)(UInt32 operation,
    IOACPIAddress address, UInt64 *value, UInt32 bitWidth, UInt32 bitOffset,
    void *context);

/* The tag of a device memory range (IOMemoryDescriptor::getTag), from the
 * resource type of the ACPI address space descriptors. */
enum {
	kIOACPIMemoryRange              = 0,
	kIOACPIIORange                  = 1,
	kIOACPIBusNumberRange           = 2,
};

/* Device power states. */
enum {
	kIOACPIDevicePowerStateD0       = 0,
	kIOACPIDevicePowerStateD1       = 1,
	kIOACPIDevicePowerStateD2       = 2,
	kIOACPIDevicePowerStateD3       = 3,
	kIOACPIDevicePowerStateCount    = 4,
};

/* _STA bits. */
enum {
	kIOACPIDeviceStatusPresent      = 0x01,
	kIOACPIDeviceStatusEnabled      = 0x02,
	kIOACPIDeviceStatusShowInUI     = 0x04,
	kIOACPIDeviceStatusFunctioning  = 0x08,
	kIOACPIDeviceStatusBatteryPresent = 0x10,
};

/* Device types (setDeviceType). */
enum {
	kIOACPIDeviceTypeDevice         = 0,
	kIOACPIDeviceTypeProcessor      = 1,
	kIOACPIDeviceTypeThermalZone    = 2,
	kIOACPIDeviceTypePowerResource  = 3,
};

/* ACPI fixed events (installInterruptForFixedEvent). */
enum {
	kIOACPIFixedEventPMTimer        = 0,
	kIOACPIFixedEventGlobalLock     = 1,
	kIOACPIFixedEventPowerButton    = 2,
	kIOACPIFixedEventSleepButton    = 3,
	kIOACPIFixedEventRealTimeClock  = 4,
};

#endif /* _IOKIT_IOACPITYPES_H */
