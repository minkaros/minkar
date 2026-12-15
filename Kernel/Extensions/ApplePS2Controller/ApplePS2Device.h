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
 *  [linux-ppc] the same headers' arch/powerpc/include/asm/io.h:
 *           I8042_DATA_REG.
 *  [freebsd] FreeBSD's manual pages in the tree (BSD/share/man/man4,
 *           BSD-2-Clause): atkbdc.4 (the controller's port 0x060).
 *  [atkbdcreg] FreeBSD release/14.2.0, sys/dev/atkbdc/atkbdcreg.h
 *           (BSD-3-Clause; the numbers and their meaning only): the
 *           macros named next to each value.
 *  [atkbd]  FreeBSD release/14.2.0, sys/dev/atkbdc/atkbd.c (BSD-2-Clause;
 *           the numbers and their meaning only): how its keyboard driver
 *           reads the bytes the keyboard sends.
 * The marks of Docs/Licensing.md ("Interface values without a source")
 * say what no allowed input gives.
 */

#ifndef _APPLEPS2DEVICE_H
#define _APPLEPS2DEVICE_H

#include <IOKit/IOService.h>

/* The 8042's ports. [linux-ppc] I8042_DATA_REG; [freebsd] atkbdc.4. */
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

/* Status register bits. [linux] I8042_STR_OBF, _IBF, _AUXDATA. */
#define kSB_OutputBufferFull	0x01	/* a byte waits in the data port */
#define kSB_InputBufferFull	0x02	/* the 8042 has not taken our last write */
#define kSB_AuxOutputBufferFull	0x20	/* the waiting byte is the mouse's */

/* Controller commands (written to the command port). [linux] I8042_CMD_*. */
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
 * _XLATE.
 * MINKAR-INTERFACE-UNSOURCED: kCB_SystemFlag has no allowed input and is
 * not defined (a provisional value is never written); the controller
 * keeps the command byte's other bits as it reads them. [atkbdcreg] names
 * a bit of the command byte KBD_RESERVED_BITS, reserved, not a system
 * flag, so it is not a source for it. */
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
 * mouse. MINKAR-INTERFACE-UNSOURCED: that the device also goes back to its
 * defaults, as the name says, has no allowed input. Kept because the
 * drivers use it; the maintainer decides. */
#define kDP_SetDefaultsAndDisable 0xF5
/*
 * Device commands that nothing in the tree sends, so they are not defined
 * (Docs/Licensing.md). These have a source, should they be needed:
 * kDP_Echo ([atkbdcreg] KBDC_ECHO), kDP_SetKeyboardScanSet
 * (KBDC_SET_SCANCODE_SET), kDP_SetKeyboardTypematic (KBDC_SET_TYPEMATIC),
 * kDP_Reset (KBDC_RESET_KBD and PSMC_RESET_DEV), kDP_SetMouseScaling1To1
 * (PSMC_SET_SCALING11), kDP_SetMouseScaling2To1 (PSMC_SET_SCALING21),
 * kDP_SetMouseResolution (PSMC_SET_RESOLUTION), kDP_SetMouseStreamMode
 * (PSMC_SET_STREAM_MODE), kDP_RequestMouseData (PSMC_SEND_DEV_DATA).
 * MINKAR-INTERFACE-UNSOURCED: kDP_Resend ([atkbdcreg] has a device's
 * reply asking to resend, not a command) and kDP_GetMouseInformation
 * ([atkbdcreg] has PSMC_SEND_DEV_STATUS, a status request, not named as
 * information) have no allowed input; a provisional value is never
 * written.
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
 * they are not defined. kSC_Echo has a source ([atkbdcreg] KBD_ECHO).
 * MINKAR-INTERFACE-UNSOURCED: kSC_Pause and kSC_SelfTestPassed have no
 * allowed input ([atkbd] shows the prefix the Pause key sends, not that
 * it is kSC_Pause; [atkbdcreg] has the reply to a reset, KBD_RESET_DONE,
 * and to the controller's test, KBD_DIAG_DONE, not one named as a
 * self-test); a provisional value is never written.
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
