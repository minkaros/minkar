/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the PCI family's own files and its close users (the configurator,
 * IOACPIFamily) share and drivers do not: the state behind
 * IOPCIDevice::reserved and IOPCIBridge::reserved, the family's globals,
 * and the controller of message-signalled interrupts.
 *
 * Written for Minkar in a clean room, from the users of this header in the
 * tree (IOPCIConfigurator.cpp, IOPCIRange.cpp, IOACPIFamily's platform
 * expert and ACPIPCIBridge) and the MSI and MSI-X chapters of the PCI Local
 * Bus specification.
 */

#ifndef _IOKIT_PCI_IOPCIPRIVATE_H
#define _IOKIT_PCI_IOPCIPRIVATE_H

#include <IOKit/IOInterruptController.h>
#include <IOKit/IOLocks.h>
#include <libkern/OSDebug.h>
#include <IOKit/pci/IOPCIBridge.h>

struct IOPCIConfigEntry;
struct IOPCIRange;

/* What the family keeps for each function. */
struct IOPCIDeviceExpansionData {
	/* The configurator's entry for the function (it sets and clears it). */
	IOPCIConfigEntry * configEntry;

	/* Capability offsets, 0 when absent. */
	UInt16 powerCap;
	UInt16 msiCap;
	UInt16 msixCap;
	UInt16 expressCap;

	/* Message-signalled interrupts. Every entry the function has (one for
	 * MSI, the MSI-X table's Table Size) is an interrupt source, from
	 * msiFirstSource on; an entry gets a vector of the controller only
	 * while a driver has a handler on its source (msiVectors[entry], or
	 * kIOPCIMessagedNoVector). */
	IOPCIMessagedInterruptController * msiController;
	UInt32        msiFirstSource;
	UInt32        msiEntries;
	UInt32 *      msiVectors;
	IOLock *      msiLock;          /* assigning and releasing vectors */
	UInt8         msiMode;          /* kMSIModeNone, ...MSI, ...MSIX */
	UInt8         msiEnabled;       /* the capability's enable bit is set */
	UInt16        msiControl;       /* the capability's control register */
	IOMemoryMap * msixTable;        /* the BAR holding the MSI-X table */
	IOByteCount   msixTableOffset;
	IOMemoryMap * msixPending;      /* the BAR holding the pending bits */
	IOByteCount   msixPendingOffset;
	UInt32        msiMessage[3];    /* MSI: address low, high, data */

	/* The port of the first I/O range, for ioRead/ioWrite without a map. */
	UInt32        ioBase;
	bool          hasIO;

	/* PCI power state (0 = D0) and the header saved across a power off. */
	UInt8         pciPowerState;
	bool          stateSaved;
	UInt32        savedHeader[16];
	UInt16        savedExpressControl[3];

	/* Read-modify-writes of the command and MSI registers. */
	IOSimpleLock * lock;
};

enum {
	kMSIModeNone = 0,
	kMSIModeMSI  = 1,
	kMSIModeMSIX = 2
};

/* What the family keeps for each bridge. */
struct IOPCIBridgeExpansionData {
	/* The windows a host bridge reported (addBridge...Range), by
	 * kIOPCIResourceType*: the configurator reads them. */
	IOPCIRange * rangeLists[kIOPCIResourceTypeCount];
	IOWorkLoop * workLoop;
	bool         hostBridge;
	bool         published;
};

/* The power states of nubs and bridges (IOPCIDevice.cpp). */
extern IOPMPowerState gIOPCIPowerStates[kIOPCIDevicePowerStateCount];

/*
 * An entry without a vector. Its source's specifier carries it in place of
 * the vector's number until a driver registers a handler on the source;
 * then the specifier carries the vector's number. Minkar's own value: only
 * this family reads the specifiers of its message sources.
 */
#define kIOPCIMessagedNoVector 0xFFFFFFFFU

/* The family's globals (IOPCIBridge.cpp). */
extern const IORegistryPlane * gIOPCIACPIPlane;
extern UInt32                  gIOPCIFlags;
extern const OSSymbol *        gIOPCIHPTypeKey;
extern const OSSymbol *        gIOPCITunnelledKey;
extern const OSSymbol *        gIOPCIHotplugCapableKey;
extern const OSSymbol *        gIOPCIThunderboltKey;
/* MINKAR-INTERFACE-UNSOURCED-WAITING: no allowed input gives the name of the
 * property that hides a function, so this stays NULL and the configurator
 * hides none. The maintainer decides. */
extern const OSSymbol *        gIOPCIDeviceHiddenKey;

/*
 * Properties of ACPI namespace devices the configurator reads (the path of
 * a nub's ACPI device and its _DSD-style properties). Minkar's IOACPIFamily
 * publishes none of them yet.
 *
 * MINKAR-INTERFACE-UNSOURCED-WAITING: kACPIPCILinkChangeKey (the property among
 * those that marks a port whose link comes and goes) has no allowed input
 * for its value and is not defined; the configurator does without it. The
 * maintainer decides.
 */
#ifndef kACPIDevicePathKey
#define kACPIDevicePathKey       "acpi-path"
#endif
#ifndef kACPIDevicePropertiesKey
#define kACPIDevicePropertiesKey "device-properties"
#endif

/* The platform functions the family asks the platform expert for. */
#define kIOPCIGetMessagedInterruptControllerFunction "GetMessagedInterruptController"
#define kIOPCIGetMessagedInterruptAddressFunction    "GetMessagedInterruptAddress"
#define kIOPCIResolvePCIInterruptFunction            "ResolvePCIInterrupt"
#define kIOPCISetDeviceInterruptsFunction            "SetDeviceInterrupts"

/*
 * The controller of the processor vectors that PCI functions raise with
 * messages (MSI and MSI-X). The platform expert makes one, for its range
 * of free vectors, and passes it every interrupt on them (handleInterrupt,
 * with the processor vector as the source). Each entry of a function that
 * can signal messages is an interrupt source after the function's pin; an
 * entry gets one of the controller's vectors when a driver registers its
 * source and gives it back when the source is unregistered.
 */
class IOPCIMessagedInterruptController : public IOInterruptController
{
	OSDeclareDefaultStructors(IOPCIMessagedInterruptController)

protected:
	UInt32            fFirstVector;    /* the processor vector of vector 0 */
	UInt32            fVectorCount;
	UInt32 *          fAllocated;      /* one bit per vector */
	UInt8 *           fPending;        /* raised while disabled */
	UInt32 *          fEntry;          /* each vector's entry in its function */
	IOSimpleLock *    fAllocLock;
	const OSSymbol *  fName;
	bool              fPublished;

	void              updateFree(void);
	bool              sourceVector(IOService * nub, int source, UInt32 * vector);
	IOPCIDevice *     deviceOf(IOInterruptVector * vector, UInt32 vectorNumber,
	    UInt32 * entry);

public:
	/* vectorCount vectors, the first one being processor vector firstVector. */
	virtual bool init(UInt32 vectorCount, UInt32 firstVector);
	virtual void free(void) APPLE_KEXT_OVERRIDE;

	/* Keeps vectors [first, first + count) (relative to firstVector) from use. */
	virtual bool reserveVectors(UInt32 first, UInt32 count);

	/* A block of count vectors; aligned to count (a power of two), as MSI
	 * wants, when aligned. Returns the first or -1. */
	SInt32 allocateVectors(UInt32 count, bool aligned = true);
	void   deallocateVectors(UInt32 first, UInt32 count);

	/* Shows the controller in the service plane, under the platform
	 * expert, and lets interrupt sources find it by name. Once. */
	void   publish(IOService * platform);

	/* Whether one of the function's vectors has a handler. */
	bool   functionHasHandlers(IOPCIDevice * device);

	/* The processor vector of a vector of this controller. */
	UInt32 processorVector(UInt32 vector) const { return fFirstVector + vector; }
	const OSSymbol * getName(void) const { return fName; }

	/* Which entry of its function a vector was given to. */
	void   setVectorEntry(UInt32 vector, UInt32 entry);

	/* IOInterruptController. A source gets its vector when it is
	 * registered and gives it back when it is unregistered. */
	virtual IOReturn registerInterrupt(IOService * nub, int source, void * target,
	    IOInterruptHandler handler, void * refCon) APPLE_KEXT_OVERRIDE;
	virtual IOReturn unregisterInterrupt(IOService * nub, int source) APPLE_KEXT_OVERRIDE;
	virtual IOReturn enableInterrupt(IOService * nub, int source) APPLE_KEXT_OVERRIDE;
	virtual IOReturn disableInterrupt(IOService * nub, int source) APPLE_KEXT_OVERRIDE;
	virtual IOReturn causeInterrupt(IOService * nub, int source) APPLE_KEXT_OVERRIDE;
	virtual IOReturn getInterruptType(IOService * nub, int source,
	    int * interruptType) APPLE_KEXT_OVERRIDE;
	virtual IOInterruptAction getInterruptHandlerAddress(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn handleInterrupt(void * refCon, IOService * nub, int source) APPLE_KEXT_OVERRIDE;
	virtual bool vectorCanBeShared(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector * vector) APPLE_KEXT_OVERRIDE;
	virtual void initVector(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector * vector) APPLE_KEXT_OVERRIDE;
	virtual void disableVectorHard(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector * vector) APPLE_KEXT_OVERRIDE;
	virtual void enableVector(IOInterruptVectorNumber vectorNumber,
	    IOInterruptVector * vector) APPLE_KEXT_OVERRIDE;
};

#endif /* _IOKIT_PCI_IOPCIPRIVATE_H */
