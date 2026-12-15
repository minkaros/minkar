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
 * these declarations, and the public description of the 8259A. Its hardware
 * values cite FreeBSD's sources (below).
 */

#ifndef _APPLE8259PIC_H
#define _APPLE8259PIC_H

#include <IOKit/IOInterrupts.h>
#include <IOKit/IOInterruptController.h>
#include <architecture/i386/pio.h>
#include "PICShared.h"

#define Apple8259PIC Apple8259PICInterruptController

/*
 * The sources cited below are FreeBSD's, at the tag release/14.2.0 (commit
 * c8918d6c7412fce87922e9bd7e4f5c7d7ca96eb7), each license checked by the file's own
 * header: sys/dev/ic/i8259.h (BSD-2-Clause), sys/x86/isa/icu.h (BSD-3-Clause),
 * sys/x86/isa/atpic.c (BSD-2-Clause), sys/x86/isa/elcr.c (BSD-2-Clause),
 * sys/isa/isareg.h (BSD-3-Clause) and sys/x86/isa/clock.c (BSD-3-Clause). Only
 * the numbers and their meaning are taken.
 */

/* Lines: 8 on each chip.
 * kNumVectors: atpic.c, NUM_ISA_IRQS (the lines of both chips; INTSRC puts
 * line n on chip n / 8).
 * kPICSlaveID: icu.h, ICU_SLAVEID (the master's line the slave is wired to).
 * kClockIRQ: FreeBSD release/14.2.0, sys/x86/isa/clock.c (BSD-3-Clause), whose
 * attimer_attach takes the i8254 system timer's interrupt as source 0
 * (intr_lookup_source(0), line 574; the IRQ resource 0 to 0, line 596) and
 * hooks clkintr to it (line 604). atpic.c says that source 0 of the 8259s is
 * line 0 of the master: INTSRC(0) (lines 115 and 157) puts it on chip 0 / 8,
 * atpics[0], which is IO_ICU1's with IRQ base 0 (line 152), as line 0 % 8, and
 * atpic_vector gives the base plus the line (lines 93 and 314-319), the number
 * atpic_handle_intr indexes its sources by (line 530). */
#define kNumVectors             16
#define kPICSlaveID             2       /* the master's line for the slave */
#define kClockIRQ               0

/* I/O ports.
 * kPIC1BasePort and kPIC2BasePort: isareg.h, IO_ICU1 and IO_ICU2 (the first and
 * second 8259A); atpic.c makes IO_ICU1's chip the master and IO_ICU2's the slave. */
#define kPIC1BasePort           0x20
#define kPIC2BasePort           0xA0
/* The edge/level control register (ELCR), the chipset's rather than the 8259A's.
 * kPIC1TriggerTypePort: elcr.c, ELCR_PORT. kPIC2TriggerTypePort is ELCR_PORT + 1:
 * elcr.c's elcr_probe reads lines 0-7 at ELCR_PORT and lines 8-15 at the next
 * port, a bit set meaning level triggered. */
#define kPIC1TriggerTypePort    0x4D0   /* edge/level control (ELCR) */
#define kPIC2TriggerTypePort    0x4D1

/* Command words and the port each goes to.
 * i8259.h says ICW1, OCW2 and OCW3 are written to the even address (the base)
 * and ICW2, ICW3, ICW4 and OCW1 to the odd one; atpic.c's i8259_init writes ICW1
 * to the base, then ICW2, ICW3 and ICW4 to the base + ICU_IMR_OFFSET (icu.h, 1),
 * and the mask (OCW1) there too, and OCW2 and OCW3 to the base. */
#define kPIC_ICW1(p)            (p)
#define kPIC_ICW2(p)            ((p) + 1)
#define kPIC_ICW3(p)            ((p) + 1)
#define kPIC_ICW4(p)            ((p) + 1)
#define kPIC_OCW1(p)            ((p) + 1)       /* the mask register */
#define kPIC_OCW2(p)            (p)
#define kPIC_OCW3(p)            (p)

/*
 * kPIC_ICW1_SNGL, kPIC_ICW1_LTIM and kPIC_OCW3_RIS have a source (FreeBSD
 * release/14.2.0, sys/dev/ic/i8259.h, BSD-2-Clause: ICW1_SNGL, ICW1_LTIM,
 * OCW3_RIS), but nothing in the tree uses them, so they are not defined.
 */

/* ICW1. kPIC_ICW1_IC4: i8259.h, ICW1_IC4. kPIC_ICW1_MBO: i8259.h, ICW1_RESET,
 * the bit that must be 1 in ICW1 and 0 in OCW2 and OCW3, so it marks ICW1. */
#define kPIC_ICW1_IC4           0x01    /* an ICW4 follows */
#define kPIC_ICW1_MBO           0x10    /* marks ICW1 */

/* ICW4. kPIC_ICW4_AEOI: the build host's Linux
 * arch/x86/include/asm/i8259.h, PIC_ICW4_AEOI (GPL-2.0, the number only). */
/* kPIC_ICW4_uPM: i8259.h, ICW4_8086 (8086 mode, the one icu.h's
 * BASE_MASTER_MODE and BASE_SLAVE_MODE use). */
#define kPIC_ICW4_uPM           0x01    /* 8086 mode */
#define kPIC_ICW4_AEOI          0x02    /* automatic end of interrupt */

/* OCW2. The level mask, 0x07, is the sum of i8259.h's three level bits
 * OCW2_L0, OCW2_L1 and OCW2_L2. kPIC_OCW2_SL and kPIC_OCW2_R: i8259.h, OCW2_SL
 * and OCW2_R; atpic.c's i8259_init sends them with level 2 to set the master's
 * priority order to 3-7, 0-2, as Apple8259PIC.cpp does. */
#define kPIC_OCW2_LEVEL(n)      ((n) & 0x07)
/* kPIC_OCW2_EOI: FreeBSD release/14.2.0, sys/dev/ic/i8259.h (BSD-2-Clause),
 * OCW2_EOI. */
#define kPIC_OCW2_EOI           0x20
#define kPIC_OCW2_SL            0x40    /* the level is given */
#define kPIC_OCW2_R             0x80    /* rotate */

/* OCW3. kPIC_OCW3_RR: i8259.h, OCW3_RR. kPIC_OCW3_MBO: i8259.h, OCW3_SEL, the
 * bit that must be 1 in OCW3 and 0 in OCW2, so it marks OCW3. */
#define kPIC_OCW3_RR            0x02    /* read a register */
#define kPIC_OCW3_MBO           0x08    /* marks OCW3 */

extern OSSymbol *gIntelPICName;

/*
 * MINKAR-OWN-INTERFACE: the order of the virtual methods and the members of
 * Apple8259PICInterruptController, as Apple8259PIC.cpp needs them. Read only by
 * the tree's AppleAPIC kext, built with this header; the header is installed
 * nowhere outside the build (not in the SDK, not in the image), and kexts built
 * for the reference platform are not a target (Docs/Decisions.md, 2026-12-15).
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
