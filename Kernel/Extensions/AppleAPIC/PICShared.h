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

/* Processor vectors below this are the processor's own exceptions.
 * Measured on Minkar's reference build made with the originals: its I/O
 * APIC controller reports "Base Vector Number" 64 and programs pin n with
 * vector 0x40 + n (QEMU 8.2's ioapic trace events). */
#define kPICBaseVector          0x40

/*
 * An interrupt specifier on the I/O APIC is two 32-bit words: the global
 * system interrupt (GSI), then these flags. The platform expert writes
 * them so (ACPIPlatformExpert.cpp, setNubDeviceInterrupt, APSL 2.0); on the
 * reference build a PCI device's specifier is {16, 1} and the SCI's
 * {9, 1}, and its controller programs pin 16 with vector 0x50 and pin 9
 * level triggered (QEMU 8.2's ioapic trace events).
 *
 * MINKAR-INTERFACE-UNSOURCED: whether the first word is the GSI or the
 * pin of the controller it names (the same on an I/O APIC whose first GSI
 * is 0, the only kind QEMU has and the one the platform expert sends every
 * specifier to) has no allowed input; this file reads it as the GSI. The
 * maintainer decides. The shareable flag and its masks
 * (kInterruptShareableMask, kInterruptIsShareable, kInterruptNotShareable)
 * are left out: their only trace on disk, xnu's lldbmacros/ioreg.py, has
 * no license header of its own and so is not a source (2026-12-09), and
 * nothing in the tree sets or reads them.
 */
enum {
	kInterruptTriggerLevel  = 0x1,  /* else edge */
	kInterruptPolarityLow   = 0x2,  /* else active high */
};

/*
 * MINKAR-INTERFACE-UNSOURCED: the name of the platform function a platform
 * expert calls on the interrupt controllers around system sleep has no
 * allowed input, and nothing in the tree calls it (the platform does not
 * sleep): kHandleSleepWakeFunctionName is not defined, and the
 * controllers answer no such function until it has a source. The names
 * kSetVectorPhysicalDestination and kTimerVectorNumberKey are left out
 * too: nothing in the tree asks for them.
 */

#endif /* _PICSHARED_H */
