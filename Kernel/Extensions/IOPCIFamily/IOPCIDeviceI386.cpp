/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * IOPCIDevice's I/O space access on x86, where I/O space is the processor's
 * port space: an I/O range's "physical address" is its first port, and
 * ioRead/ioWrite are in and out instructions.
 *
 * Written for Minkar in a clean room, from IOPCIDevice.h's interface and the
 * Intel 64 and IA-32 Architectures Software Developer's Manual (IN, OUT).
 */

#include <IOKit/IOLib.h>
#include <IOKit/pci/IOPCIPrivate.h>
#include <architecture/i386/pio.h>

/*
 * The port of offset: in the range of map (one of this function's I/O
 * ranges, mapped by its driver), or without a map in the function's first
 * I/O range (IOPCIBridge::getNubResources notes it).
 */
UInt32
IOPCIDevice::ioPort(UInt16 offset, IOMemoryMap * map)
{
	if (map != NULL) {
		return (UInt32)(map->getPhysicalAddress() + offset);
	}
	return reserved->ioBase + offset;
}

void
IOPCIDevice::ioWrite32(UInt16 offset, UInt32 value, IOMemoryMap * map)
{
	outl((UInt16)ioPort(offset, map), value);
}

void
IOPCIDevice::ioWrite16(UInt16 offset, UInt16 value, IOMemoryMap * map)
{
	outw((UInt16)ioPort(offset, map), value);
}

void
IOPCIDevice::ioWrite8(UInt16 offset, UInt8 value, IOMemoryMap * map)
{
	outb((UInt16)ioPort(offset, map), value);
}

UInt32
IOPCIDevice::ioRead32(UInt16 offset, IOMemoryMap * map)
{
	return inl((UInt16)ioPort(offset, map));
}

UInt16
IOPCIDevice::ioRead16(UInt16 offset, IOMemoryMap * map)
{
	return inw((UInt16)ioPort(offset, map));
}

UInt8
IOPCIDevice::ioRead8(UInt16 offset, IOMemoryMap * map)
{
	return inb((UInt16)ioPort(offset, map));
}
