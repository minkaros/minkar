/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The pair of Intel 8259A programmable interrupt controllers of a PC
 * (master at 0x20, slave at 0xA0 on the master's line 2), and the
 * class that drives them (Apple8259PIC.cpp).
 *
 * Written for Minkar in a clean room, from Apple8259PIC.cpp, which uses
 * these declarations, and the public description of the 8259A.
 */

#ifndef _APPLE8259PIC_H
#define _APPLE8259PIC_H

#include <IOKit/IOInterrupts.h>
#include <IOKit/IOInterruptController.h>
#include <architecture/i386/pio.h>
#include "PICShared.h"

#define Apple8259PIC Apple8259PICInterruptController

/* Lines: 8 on each chip. */
#define kNumVectors             16
#define kPICSlaveID             2       /* the master's line for the slave */
#define kClockIRQ               0

/* I/O ports. */
#define kPIC1BasePort           0x20
#define kPIC2BasePort           0xA0
#define kPIC1TriggerTypePort    0x4D0   /* edge/level control (ELCR) */
#define kPIC2TriggerTypePort    0x4D1

/* Command words and the port each goes to. */
#define kPIC_ICW1(p)            (p)
#define kPIC_ICW2(p)            ((p) + 1)
#define kPIC_ICW3(p)            ((p) + 1)
#define kPIC_ICW4(p)            ((p) + 1)
#define kPIC_OCW1(p)            ((p) + 1)       /* the mask register */
#define kPIC_OCW2(p)            (p)
#define kPIC_OCW3(p)            (p)

/*
 * MINKAR-INTERFACE-UNSOURCED: no allowed input on disk gives kPIC_ICW1_SNGL,
 * kPIC_ICW1_LTIM or kPIC_OCW3_RIS, which nothing in the tree uses, so they
 * are not defined (a provisional value is never written). The reference
 * build never starts this controller (no "8259-pic" nub: no instance of
 * the class in its registry), so nothing here can be measured on it.
 */

/* ICW1 */
#define kPIC_ICW1_IC4           0x01    /* an ICW4 follows */
#define kPIC_ICW1_MBO           0x10    /* marks ICW1 */

/* ICW4. kPIC_ICW4_AEOI: the build host's Linux
 * arch/x86/include/asm/i8259.h, PIC_ICW4_AEOI (GPL-2.0, the number only). */
#define kPIC_ICW4_uPM           0x01    /* 8086 mode */
#define kPIC_ICW4_AEOI          0x02    /* automatic end of interrupt */

/* OCW2 */
#define kPIC_OCW2_LEVEL(n)      ((n) & 0x07)
/* MINKAR-INTERFACE-UNSOURCED: no allowed input on disk, and nothing to
 * measure (see above). Kept because ackInterrupt uses it; the maintainer
 * decides. */
#define kPIC_OCW2_EOI           0x20
#define kPIC_OCW2_SL            0x40    /* the level is given */
#define kPIC_OCW2_R             0x80    /* rotate */

/* OCW3 */
#define kPIC_OCW3_RR            0x02    /* read a register */
#define kPIC_OCW3_MBO           0x08    /* marks OCW3 */

extern OSSymbol *gIntelPICName;

/*
 * MINKAR-INTERFACE-UNSOURCED: the order of the virtual methods and the
 * members of Apple8259PICInterruptController matter only to a kext built
 * for the reference platform against the original header; no allowed
 * input gives them, so they stay as Apple8259PIC.cpp needs them and the
 * maintainer decides.
 */
class Apple8259PIC : public IOInterruptController
{
	OSDeclareDefaultStructors(Apple8259PIC);

protected:
	UInt16          _interruptMasks;        /* 1: masked */
	UInt16          _interruptTriggerTypes; /* 1: level */
	const OSSymbol *_handleSleepWakeFunction;

	/* The mask of the chip that has the line. */
	inline void writeInterruptMask(long line)
	{
		if (line < 8) {
			outb(kPIC_OCW1(kPIC1BasePort), _interruptMasks & 0xff);
		} else {
			outb(kPIC_OCW1(kPIC2BasePort), _interruptMasks >> 8);
		}
	}

	inline void disableInterrupt(long line)
	{
		_interruptMasks |= (UInt16)(1 << line);
		writeInterruptMask(line);
	}

	inline void enableInterrupt(long line)
	{
		_interruptMasks &= (UInt16)~(1 << line);
		writeInterruptMask(line);
	}

	/* A specific end of interrupt; a line of the slave also ends the
	 * master's cascade line. */
	inline void ackInterrupt(long line)
	{
		if (line >= 8) {
			outb(kPIC_OCW2(kPIC2BasePort),
			    kPIC_OCW2_SL | kPIC_OCW2_EOI | kPIC_OCW2_LEVEL(line - 8));
			outb(kPIC_OCW2(kPIC1BasePort),
			    kPIC_OCW2_SL | kPIC_OCW2_EOI | kPIC_OCW2_LEVEL(kPICSlaveID));
		} else {
			outb(kPIC_OCW2(kPIC1BasePort),
			    kPIC_OCW2_SL | kPIC_OCW2_EOI | kPIC_OCW2_LEVEL(line));
		}
	}

	inline int getTriggerType(long line)
	{
		return (_interruptTriggerTypes & (1 << line)) ?
		       kIOInterruptTypeLevel : kIOInterruptTypeEdge;
	}

	void initializePIC(UInt16 port, UInt8 icw1, UInt8 icw2, UInt8 icw3,
	    UInt8 icw4);
	void prepareForSleep(void);
	void resumeFromSleep(void);

	virtual void free(void) APPLE_KEXT_OVERRIDE;

public:
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual int getVectorType(long vectorNumber, IOInterruptVector *vector);
	virtual IOInterruptAction getInterruptHandlerAddress(void) APPLE_KEXT_OVERRIDE;
	virtual IOReturn handleInterrupt(void *savedState, IOService *nub,
	    int source) APPLE_KEXT_OVERRIDE;
	virtual bool vectorCanBeShared(long vectorNumber, IOInterruptVector *vector);
	virtual void initVector(long vectorNumber, IOInterruptVector *vector);
	virtual void disableVectorHard(long vectorNumber, IOInterruptVector *vector);
	virtual void enableVector(long vectorNumber, IOInterruptVector *vector);
	virtual IOReturn callPlatformFunction(const OSSymbol *function,
	    bool waitForFunction, void *param1, void *param2, void *param3,
	    void *param4) APPLE_KEXT_OVERRIDE;
};

#endif /* _APPLE8259PIC_H */
