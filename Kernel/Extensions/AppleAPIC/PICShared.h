/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the 8259 and I/O APIC interrupt controllers share with each other
 * and with the ACPI platform expert: where device interrupts start in the
 * processor's vector table, and the flags of an interrupt specifier.
 *
 * Written for Minkar in a clean room, from the drivers' users and the
 * public descriptions of the Intel 8259A and 82093AA.
 */

#ifndef _PICSHARED_H
#define _PICSHARED_H

/* Processor vectors below this are the processor's own exceptions. */
#define kPICBaseVector          0x40

/*
 * An interrupt specifier on the I/O APIC is two 32-bit words: the global
 * system interrupt (GSI), then these flags.
 */
enum {
	kInterruptTriggerLevel  = 0x1,  /* else edge */
	kInterruptPolarityLow   = 0x2,  /* else active high */
};

/* The platform function the platform expert calls around system sleep:
 * param1 non-zero before sleeping, zero after waking. */
#define kHandleSleepWakeFunctionName "HandleSleepWake"

#endif /* _PICSHARED_H */
