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
 *  [freebsd] FreeBSD's manual pages in the tree (BSD/share/man/man4,
 *           BSD-2-Clause): atkbdc.4 (the controller's port 0x060).
 *  [atkbdcreg] FreeBSD release/14.2.0 (commit
 *           c8918d6c7412fce87922e9bd7e4f5c7d7ca96eb7),
 *           sys/dev/atkbdc/atkbdcreg.h (BSD-3-Clause; the numbers and their
 *           meaning only): the macros named next to each value.
 *  [atkbd]  FreeBSD release/14.2.0, sys/dev/atkbdc/atkbd.c (BSD-2-Clause;
 *           the numbers and their meaning only): how its keyboard driver
 *           reads the bytes the keyboard sends.
 *  [nb-kbd] NetBSD src at commit 801ea1ad6f14feab69b483488d687ff4efba8e59,
 *           sys/dev/pckbport/pckbdreg.h (no license header of its own, so
 *           under the BSD license NetBSD publishes its repository with;
 *           the numbers and their meaning only).
 *  [nb-pms] the same commit's sys/dev/pckbport/pmsreg.h (likewise).
 *  [haiku]  Haiku at commit 32e15a42c828a983eb58b9ca54065d2681475a2f,
 *           src/add-ons/kernel/bus_managers/ps2/ps2_defs.h (MIT; the
 *           numbers and their meaning only).
 *  [aeb]    Andries Brouwer, "Keyboard scancodes", version 1.2g of
 *           2009-07-07 (as its index, scancodes.html, gives them),
 *           aeb.win.tue.nl/linux/kbd/ (a public document; facts
 *           only, a number and its meaning): sections 1 (scancodes-1),
 *           11 (scancodes-11, the 8042), 12 (scancodes-12, keyboard
 *           commands) and 13 (scancodes-13, the mouse).
 * The marks of Docs/Licensing.md ("Interface values without a source")
 * say what no allowed input gives.
 */

#ifndef _APPLEPS2DEVICE_H
#define _APPLEPS2DEVICE_H

#include <IOKit/IOService.h>

/* The 8042's ports. [haiku] PS2_PORT_DATA; [freebsd] atkbdc.4. */
#define kDataPort		0x60	/* read: output buffer; write: input buffer */
/* No source writes 0x64; the value is the sum of two cited facts:
 * 1. FreeBSD release/14.2.0 (commit c8918d6c7412fce87922e9bd7e4f5c7d7ca96eb7),
 *    sys/dev/atkbdc/atkbdcreg.h, BSD-3-Clause: KBD_STATUS_PORT and
 *    KBD_COMMAND_PORT are 4, where KBD_DATA_PORT is 0 ([atkbdcreg]).
 * 2. FreeBSD's atkbdc.4 in this tree (BSD/share/man/man4/atkbdc.4, as of
 *    commit 299546814f, BSD-2-Clause): the controller's port is 0x060
 *    ([freebsd]).
 * 0x060 + 4 = 0x64. */
#define kCommandPort		0x64	/* read: status; write: a controller command */

/* Status register bits. [haiku] PS2_STATUS_OUTPUT_BUFFER_FULL,
 * PS2_STATUS_INPUT_BUFFER_FULL, PS2_STATUS_AUX_DATA; [atkbdcreg]
 * KBDS_KBD_BUFFER_FULL, KBDS_INPUT_BUFFER_FULL. Not cited for 0x20:
 * [atkbdcreg] KBDS_AUX_BUFFER_FULL (0x21, bits 0 and 5 together). */
#define kSB_OutputBufferFull	0x01	/* a byte waits in the data port */
#define kSB_InputBufferFull	0x02	/* the 8042 has not taken our last write */
#define kSB_AuxOutputBufferFull	0x20	/* the waiting byte is the mouse's */

/* Controller commands (written to the command port), in this order:
 * [haiku] PS2_CTRL_READ_CMD, _WRITE_CMD, _MOUSE_DISABLE, _MOUSE_ENABLE,
 * _MOUSE_TEST, _SELF_TEST, _KEYBOARD_DISABLE, _KEYBOARD_ENABLE,
 * _WRITE_AUX; [atkbdcreg] KBDC_GET_COMMAND_BYTE, KBDC_SET_COMMAND_BYTE,
 * KBDC_DISABLE_AUX_PORT, KBDC_ENABLE_AUX_PORT, KBDC_TEST_AUX_PORT,
 * KBDC_DIAGNOSE, KBDC_DISABLE_KBD_PORT, KBDC_ENABLE_KBD_PORT,
 * KBDC_WRITE_TO_AUX. */
#define kCP_GetCommandByte	0x20	/* the command byte follows in the data port */
#define kCP_SetCommandByte	0x60	/* the command byte is written to the data port */
#define kCP_DisableMouseClock	0xA7
#define kCP_EnableMouseClock	0xA8
#define kCP_TestMousePort	0xA9
#define kCP_TestController	0xAA
#define kCP_DisableKeyboardClock 0xAD
#define kCP_EnableKeyboardClock	0xAE
#define kCP_TransmitToMouse	0xD4	/* the next data byte goes to the mouse */

/* Command byte bits, in this order: [haiku] PS2_BITS_KEYBOARD_INTERRUPT,
 * _AUX_INTERRUPT, _KEYBOARD_DISABLED, _MOUSE_DISABLED,
 * _TRANSLATE_SCANCODES; [atkbdcreg] KBD_ENABLE_KBD_INT, KBD_ENABLE_AUX_INT,
 * KBD_DISABLE_KBD_PORT, KBD_DISABLE_AUX_PORT, KBD_TRANSLATION.
 * kCB_SystemFlag, which nothing in the tree sets, is not defined; the
 * controller keeps the command byte's other bits as it reads them. It has
 * a source, should it be needed: 0x04, [aeb] 11.2, the command byte's
 * bit 2, "System flag" (SYSF), shown in bit 2 of the status register.
 * Not cited for it: [atkbdcreg]'s KBD_RESERVED_BITS (a reserved bit), and
 * NetBSD's and OpenBSD's i8042reg.h, whose KC8_CPU names bit 2 of the
 * command byte otherwise and whose KBS_WARM is a status bit. */
#define kCB_EnableKeyboardIRQ	0x01
#define kCB_EnableMouseIRQ	0x02
#define kCB_DisableKeyboardClock 0x10
#define kCB_DisableMouseClock	0x20
#define kCB_TranslateMode	0x40	/* scan code set 2 arrives as set 1 */

/* Device commands (written to the data port, for the keyboard or mouse).
 * [atkbdcreg] KBDC_SET_LEDS; KBDC_SEND_DEV_ID and PSMC_SEND_DEV_ID;
 * PSMC_SET_SAMPLING_RATE; KBDC_ENABLE_KBD and PSMC_ENABLE_DEV;
 * KBDC_SET_DEFAULTS and PSMC_SET_DEFAULTS. */
#define kDP_SetKeyboardLEDs	0xED
#define kDP_GetId		0xF2
#define kDP_SetMouseSampleRate	0xF3
#define kDP_Enable		0xF4
#define kDP_SetDefaults		0xF6
/* Sent when a driver stops. [atkbdcreg] KBDC_DISABLE_KBD and
 * PSMC_DISABLE_DEV give this value for disabling the keyboard and the
 * mouse. To the keyboard it also restores the defaults, as the name says:
 * [aeb] 12, command f5, "Set defaults and disable keyboard"; [nb-kbd]
 * KBC_DISABLE, as KBC_SETDEFAULT but also disabling key scanning. To the
 * mouse it only disables: [aeb] 13, command f5, "Mouse disable", which
 * stops data reporting; [nb-pms] PMS_DEV_DISABLE ("mouse off"). Disabling
 * is what the drivers need of it. */
#define kDP_SetDefaultsAndDisable 0xF5
/*
 * Device commands that nothing in the tree sends, so they are not defined
 * (Docs/Licensing.md). These have a source, should they be needed:
 * kDP_Echo ([atkbdcreg] KBDC_ECHO), kDP_SetKeyboardScanSet
 * (KBDC_SET_SCANCODE_SET), kDP_SetKeyboardTypematic (KBDC_SET_TYPEMATIC),
 * kDP_Reset (KBDC_RESET_KBD and PSMC_RESET_DEV), kDP_SetMouseScaling1To1
 * (PSMC_SET_SCALING11), kDP_SetMouseScaling2To1 (PSMC_SET_SCALING21),
 * kDP_SetMouseResolution (PSMC_SET_RESOLUTION), kDP_SetMouseStreamMode
 * (PSMC_SET_STREAM_MODE), kDP_RequestMouseData (PSMC_SEND_DEV_DATA),
 * kDP_Resend (0xFE: [aeb] 12 and 13, command fe, "Resend", a command to
 * the keyboard or the mouse; [nb-kbd] KBC_RESEND, asking the keyboard to
 * resend its last byte; not the device's reply kSC_Resend, although the
 * number is the same) and kDP_GetMouseInformation (0xE9: [aeb] 12, "Get
 * mouse information", and 13, command e9, a status request that returns
 * three bytes; [haiku] PS2_CMD_MOUSE_GET_INFO).
 */

/* Bytes from the devices. kSC_Extend and kSC_UpBit: [atkbd], which takes
 * this prefix to mean that the next byte is an extended key, and this bit
 * to mean that the key went up. kSC_Acknowledge: [atkbdcreg] KBD_ACK and
 * PSM_ACK. */
#define kSC_Extend		0xE0	/* set 1: an extended key follows */
#define kSC_UpBit		0x80	/* set 1: the key went up */
#define kSC_Acknowledge		0xFA
/* A device's request to resend. [atkbdcreg] KBD_RESEND and PSM_RESEND. */
#define kSC_Resend		0xFE
/*
 * Nothing in the tree reads kSC_Echo, kSC_Pause or kSC_SelfTestPassed, so
 * they are not defined. kSC_Echo has a source ([atkbdcreg] KBD_ECHO), and
 * so has kSC_SelfTestPassed (0xAA: [aeb] 1.2, "BAT (Basic Assurance Test)
 * OK", and 12, command ff, whose self-test returns aa when it passes;
 * [nb-kbd] KBR_BAT_DONE). Not cited for it: [haiku]
 * PS2_REPLY_TEST_PASSED, the 8042's own reply to its self-test ([aeb]
 * 11.3, command aa), not a device's.
 * MINKAR-INTERFACE-UNSOURCED: kSC_Pause has no allowed input: [aeb] 1
 * gives the sequence the Pause key sends in set 1 (e1 1d 45 e1 9d c5, its
 * prefix e1 used by that key only) and [atkbd] its prefix, but no source
 * says which single byte kSC_Pause is; a provisional value is never
 * written.
 */

/*
 * MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15): the rest of this header
 * (the operations of a request and their numbers, kMaxCommands, the layout of
 * PS2Command and PS2Request) is seen only by the drivers built with it: the
 * tree's own ApplePS2Keyboard and ApplePS2Mouse, in the same kext. A driver
 * built for the reference platform against the original header would see it
 * too; no allowed input gives the original's numbers or layout, so these stay
 * as written: this driver ABI is Minkar's own, as IOGraphics's and
 * IOPCIFamily's are (2026-12-08). PS2PowerControlAction and the operations that
 * turn a device off and on (kPS2C_DisableDevice, kPS2C_EnableDevice) are left
 * out: nothing in the tree asks for them.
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
