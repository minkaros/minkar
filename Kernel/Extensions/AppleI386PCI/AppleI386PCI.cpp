/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AppleI386PCI: the PCI host bridge of a PC, reached with configuration
 * mechanism #1 (the CONFIG_ADDRESS port 0xCF8 and the CONFIG_DATA ports
 * 0xCFC-0xCFF).
 *
 * The ACPI platform expert publishes a "pci" platform nub with a
 * "pci-bus-info" property (IOACPIFamily/util.cpp: the last bus number, the
 * PCI version, and which configuration mechanisms the platform has); this
 * driver matches it by name, reports the windows the host bridge decodes
 * and leaves the rest to IOPCIBridge and the configurator.
 *
 * Mechanism #1 reaches the first 256 bytes of a function's configuration
 * space; a PCI Express extended register (above 255) reads as all ones and
 * is not written.
 *
 * Written for Minkar in a clean room, from its users in the tree
 * (IOACPIFamily, IOPCIFamily's IOPCIBridge.h), the PCI Local Bus
 * specification (3.2.2.3.2, configuration mechanism #1) and measurements of
 * the reference build's behavior.
 */

#include <IOKit/IOLib.h>
#include <IOKit/pci/IOPCIBridge.h>
#include <architecture/i386/pio.h>

/* What IOACPIFamily puts in "pci-bus-info". */
struct PCIBusInfo {
	UInt8 maxBusNum;
	UInt8 majorVersion;
	UInt8 minorVersion;
	UInt8 biosPresent;
	UInt8 configMethod1;
	UInt8 configMethod2;
	UInt8 specialCycle1;
	UInt8 specialCycle2;
};

enum {
	kConfigAddressPort = 0xCF8,
	kConfigDataPort    = 0xCFC,
	kConfigEnable      = 0x80000000U
};

class AppleI386PCI : public IOPCIBridge
{
	OSDeclareDefaultStructors(AppleI386PCI)

	IOSimpleLock *   fLock;
	IODeviceMemory * fIOMemory;
	UInt8            fLastBus;

	bool    address(IOPCIAddressSpace space, UInt8 offset, UInt32 * cf8);

public:
	virtual bool start(IOService * provider) APPLE_KEXT_OVERRIDE;
	virtual void free(void) APPLE_KEXT_OVERRIDE;
	virtual bool configure(IOService * provider) APPLE_KEXT_OVERRIDE;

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
};

#define super IOPCIBridge
OSDefineMetaClassAndStructors(AppleI386PCI, IOPCIBridge);

bool
AppleI386PCI::start(IOService * provider)
{
	OSData * data = OSDynamicCast(OSData, provider->getProperty("pci-bus-info"));
	PCIBusInfo info;

	if (data == NULL || data->getLength() < sizeof(info)) {
		IOLog("%s: no pci-bus-info\n", getName());
		return false;
	}
	bcopy(data->getBytesNoCopy(), &info, sizeof(info));
	IOLog("PCI Ver=%x.%02x BusCount=%u Features=[ %s%s%s%s]\n",
	    info.majorVersion, info.minorVersion, info.maxBusNum + 1U,
	    info.configMethod1 ? "CM1 " : "", info.configMethod2 ? "CM2 " : "",
	    info.specialCycle1 ? "SC1 " : "", info.specialCycle2 ? "SC2 " : "");
	if (!info.configMethod1) {
		IOLog("%s: configuration mechanism #1 is not there\n", getName());
		return false;
	}
	fLastBus = info.maxBusNum;
	fLock = IOSimpleLockAlloc();
	fIOMemory = IODeviceMemory::withRange(0, 0x10000);
	if (fLock == NULL || fIOMemory == NULL) {
		return false;
	}
	return super::start(provider);
}

void
AppleI386PCI::free(void)
{
	if (fLock != NULL) {
		IOSimpleLockFree(fLock);
		fLock = NULL;
	}
	OSSafeReleaseNULL(fIOMemory);
	super::free();
}

bool
AppleI386PCI::configure(IOService * provider)
{
	(void)provider;
	return true;
}

UInt8
AppleI386PCI::firstBusNum(void)
{
	return 0;
}

UInt8
AppleI386PCI::lastBusNum(void)
{
	return fLastBus;
}

IOPCIAddressSpace
AppleI386PCI::getBridgeSpace(void)
{
	IOPCIAddressSpace space;

	space.bits = 0;
	return space;
}

IODeviceMemory *
AppleI386PCI::ioDeviceMemory(void)
{
	return fIOMemory;
}

/* CONFIG_ADDRESS for a register: enable, bus, device, function, dword. */
bool
AppleI386PCI::address(IOPCIAddressSpace space, UInt8 offset, UInt32 * cf8)
{
	if (space.es.registerNumExtended != 0) {
		return false;
	}
	*cf8 = kConfigEnable
	    | ((UInt32)space.s.busNum << 16)
	    | ((UInt32)space.s.deviceNum << 11)
	    | ((UInt32)space.s.functionNum << 8)
	    | (offset & 0xFC);
	return true;
}

UInt32
AppleI386PCI::configRead32(IOPCIAddressSpace space, UInt8 offset)
{
	IOInterruptState is;
	UInt32 cf8, data;

	if (!address(space, offset, &cf8)) {
		return 0xFFFFFFFF;
	}
	is = IOSimpleLockLockDisableInterrupt(fLock);
	outl(kConfigAddressPort, cf8);
	data = inl(kConfigDataPort);
	IOSimpleLockUnlockEnableInterrupt(fLock, is);
	return data;
}

void
AppleI386PCI::configWrite32(IOPCIAddressSpace space, UInt8 offset, UInt32 data)
{
	IOInterruptState is;
	UInt32 cf8;

	if (!address(space, offset, &cf8)) {
		return;
	}
	is = IOSimpleLockLockDisableInterrupt(fLock);
	outl(kConfigAddressPort, cf8);
	outl(kConfigDataPort, data);
	IOSimpleLockUnlockEnableInterrupt(fLock, is);
}

UInt16
AppleI386PCI::configRead16(IOPCIAddressSpace space, UInt8 offset)
{
	IOInterruptState is;
	UInt32 cf8;
	UInt16 data;

	if (!address(space, offset, &cf8)) {
		return 0xFFFF;
	}
	is = IOSimpleLockLockDisableInterrupt(fLock);
	outl(kConfigAddressPort, cf8);
	data = inw(kConfigDataPort + (offset & 2));
	IOSimpleLockUnlockEnableInterrupt(fLock, is);
	return data;
}

void
AppleI386PCI::configWrite16(IOPCIAddressSpace space, UInt8 offset, UInt16 data)
{
	IOInterruptState is;
	UInt32 cf8;

	if (!address(space, offset, &cf8)) {
		return;
	}
	is = IOSimpleLockLockDisableInterrupt(fLock);
	outl(kConfigAddressPort, cf8);
	outw(kConfigDataPort + (offset & 2), data);
	IOSimpleLockUnlockEnableInterrupt(fLock, is);
}

UInt8
AppleI386PCI::configRead8(IOPCIAddressSpace space, UInt8 offset)
{
	IOInterruptState is;
	UInt32 cf8;
	UInt8 data;

	if (!address(space, offset, &cf8)) {
		return 0xFF;
	}
	is = IOSimpleLockLockDisableInterrupt(fLock);
	outl(kConfigAddressPort, cf8);
	data = inb(kConfigDataPort + (offset & 3));
	IOSimpleLockUnlockEnableInterrupt(fLock, is);
	return data;
}

void
AppleI386PCI::configWrite8(IOPCIAddressSpace space, UInt8 offset, UInt8 data)
{
	IOInterruptState is;
	UInt32 cf8;

	if (!address(space, offset, &cf8)) {
		return;
	}
	is = IOSimpleLockLockDisableInterrupt(fLock);
	outl(kConfigAddressPort, cf8);
	outb(kConfigDataPort + (offset & 3), data);
	IOSimpleLockUnlockEnableInterrupt(fLock, is);
}
