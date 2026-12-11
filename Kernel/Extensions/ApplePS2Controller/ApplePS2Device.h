/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the PS/2 keyboard and mouse drivers ask of ApplePS2Controller: a
 * request is a short list of port operations that the controller runs in
 * order, without other traffic in between, and the bytes the keyboard
 * or the mouse sends of its own accord go to the driver's interrupt
 * action. Written for Minkar in a clean room, from those drivers and the
 * published description of the 8042 keyboard controller and of the PS/2
 * keyboard and mouse protocols.
 *
 * Where the values come from (Docs/Licensing.md: interface values are
 * taken from an allowed input, never invented):
 *  [linux]  the build host's Linux headers, include/linux/i8042.h of
 *           linux-headers-6.8.0-155 (GPL-2.0; the numbers only, as the
 *           maintainer allowed on 2026-12-09): I8042_STR_*, I8042_CTR_* and
 *           the low byte of I8042_CMD_*.
 *  [ref]    measured on Minkar's reference build made with the originals
 *           (image sha256 f54f2c90b3bb...), from outside: QEMU 8.2's pckbd and
 *           ps2 trace events while it boots, and keys and the caps lock
 *           sent through QMP, set against what the tree's ApplePS2Keyboard
 *           and ApplePS2Mouse send and how the controller runs them.
 *  [qemu]   the 8042's ports in QEMU 8.2's q35 machine ("info mtree"),
 *           where the reference's writes land.
 * MINKAR-INTERFACE-UNSOURCED marks what no allowed input gives.
 */

#ifndef _APPLEPS2DEVICE_H
#define _APPLEPS2DEVICE_H

#include <IOKit/IOService.h>

/* The 8042's ports. [qemu] i8042-data at 0x60, i8042-cmd at 0x64, where
 * the reference writes its data bytes and its controller commands [ref]. */
#define kDataPort		0x60	/* read: output buffer; write: input buffer */
#define kCommandPort		0x64	/* read: status; write: a controller command */

/* Status register bits. [linux] I8042_STR_OBF, _IBF, _AUXDATA. */
#define kSB_OutputBufferFull	0x01	/* a byte waits in the data port */
#define kSB_InputBufferFull	0x02	/* the 8042 has not taken our last write */
#define kSB_AuxOutputBufferFull	0x20	/* the waiting byte is the mouse's */

/* Controller commands (written to the command port). [linux] I8042_CMD_*;
 * the reference sends 0x20, 0x60, 0xA7, 0xA8, 0xAD, 0xAE and 0xD4 [ref]. */
#define kCP_GetCommandByte	0x20	/* the command byte follows in the data port */
#define kCP_SetCommandByte	0x60	/* the command byte is written to the data port */
#define kCP_DisableMouseClock	0xA7
#define kCP_EnableMouseClock	0xA8
#define kCP_TestMousePort	0xA9
#define kCP_TestController	0xAA
#define kCP_DisableKeyboardClock 0xAD
#define kCP_EnableKeyboardClock	0xAE
#define kCP_TransmitToMouse	0xD4	/* the next data byte goes to the mouse */

/* Command byte bits. [linux] I8042_CTR_KBDINT, _AUXINT, _KBDDIS, _AUXDIS,
 * _XLATE; the reference sets 0x01 for the keyboard's interrupt and 0x02
 * for the mouse's [ref].
 * MINKAR-INTERFACE-UNSOURCED: kCB_SystemFlag has no allowed input and is
 * not defined (a provisional value is never written); the controller
 * keeps the command byte's other bits as it reads them. */
#define kCB_EnableKeyboardIRQ	0x01
#define kCB_EnableMouseIRQ	0x02
#define kCB_DisableKeyboardClock 0x10
#define kCB_DisableMouseClock	0x20
#define kCB_TranslateMode	0x40	/* scan code set 2 arrives as set 1 */

/* Device commands (written to the data port, for the keyboard or mouse).
 * [ref]: the keyboard driver's caps lock sends 0xED and its start 0xF4;
 * the mouse driver's start sends 0xF6, 0xF3 (its sample rates), 0xF2 and
 * 0xF4. */
#define kDP_SetKeyboardLEDs	0xED
#define kDP_GetId		0xF2
#define kDP_SetMouseSampleRate	0xF3
#define kDP_Enable		0xF4
#define kDP_SetDefaults		0xF6
/* MINKAR-INTERFACE-UNSOURCED: sent only when a driver stops, which the
 * reference cannot be made to do from outside (its kext does not unload),
 * and no allowed input on disk gives it. Kept because the drivers use it;
 * the maintainer decides. */
#define kDP_SetDefaultsAndDisable 0xF5
/*
 * MINKAR-INTERFACE-UNSOURCED: no allowed input gives the value of these
 * device commands, which nothing in the tree sends, so they are not
 * defined (a provisional value is never written; Docs/Licensing.md):
 *   kDP_Echo, kDP_SetKeyboardScanSet, kDP_SetKeyboardTypematic,
 *   kDP_Resend, kDP_Reset, kDP_SetMouseScaling1To1,
 *   kDP_SetMouseScaling2To1, kDP_SetMouseResolution,
 *   kDP_GetMouseInformation, kDP_SetMouseStreamMode, kDP_RequestMouseData
 */

/* Bytes from the devices. [ref]: 0x1E then 0x9E are the A key down then
 * up, 0xE0 0x4D the right arrow (an extended key), and the controller
 * takes 0xFA as each command's acknowledgement. */
#define kSC_Extend		0xE0	/* set 1: an extended key follows */
#define kSC_UpBit		0x80	/* set 1: the key went up */
#define kSC_Acknowledge		0xFA
/* MINKAR-INTERFACE-UNSOURCED: a device's request to resend; QEMU's devices
 * do not send it, so it cannot be measured, and no allowed input on disk
 * gives it. Kept because the controller and the keyboard driver use it;
 * the maintainer decides. */
#define kSC_Resend		0xFE
/*
 * MINKAR-INTERFACE-UNSOURCED: kSC_Pause, kSC_SelfTestPassed and kSC_Echo
 * have no allowed input and nothing in the tree reads them: not defined.
 */

/*
 * MINKAR-INTERFACE-UNSOURCED: the rest of this header (the operations of a
 * request and their numbers, kMaxCommands, the layout of PS2Command and
 * PS2Request) is seen only by the drivers built with it: the tree's own
 * ApplePS2Keyboard and ApplePS2Mouse, in the same kext. A driver built for
 * the reference platform against the original header would see it too;
 * no allowed input gives the original's numbers or layout, so these stay
 * as written and the maintainer decides whether this driver ABI is
 * Minkar's own, as IOGraphics's and IOPCIFamily's are (2026-12-08).
 * PS2PowerControlAction and the operations that turn a device off and on
 * (kPS2C_DisableDevice, kPS2C_EnableDevice) are left out: nothing in the
 * tree asks for them.
 */
enum PS2CommandEnum {
	kPS2C_ReadDataPort,		/* inOrOut gets the next byte */
	kPS2C_ReadDataPortAndCompare,	/* the next byte must be inOrOut */
	kPS2C_WriteDataPort,		/* inOrOut to the data port */
	kPS2C_WriteCommandPort,		/* inOrOut to the command port */
	kPS2C_SendMouseCommandAndCompareAck, /* inOrOut to the mouse, then its ACK */
};

struct PS2Command {
	PS2CommandEnum	command;
	UInt8		inOrOut;
};

#define kMaxCommands	30

typedef void (*PS2InterruptAction)(void *target, UInt8 data);
typedef void (*PS2CompletionAction)(void *target, void *param);

/*
 * The controller runs commands[0 .. commandsCount - 1] in order and stops
 * at the first that fails (a byte that does not come, or not the one
 * expected); commandsCount then says how many succeeded. With no
 * completion action, the controller frees a request it was given with
 * submitRequest() once it has run it.
 */
struct PS2Request {
	UInt8			commandsCount;
	PS2Command		commands[kMaxCommands];
	void			*completionTarget;
	PS2CompletionAction	completionAction;
	void			*completionParam;

	/* The controller's. */
	PS2Request		*next;
	bool			done;
};

#endif /* _APPLEPS2DEVICE_H */
