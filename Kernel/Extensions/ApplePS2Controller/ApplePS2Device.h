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
 */

#ifndef _APPLEPS2DEVICE_H
#define _APPLEPS2DEVICE_H

#include <IOKit/IOService.h>

/* The 8042's ports. */
#define kDataPort		0x60	/* read: output buffer; write: input buffer */
#define kCommandPort		0x64	/* read: status; write: a controller command */

/* Status register bits. */
#define kSB_OutputBufferFull	0x01	/* a byte waits in the data port */
#define kSB_InputBufferFull	0x02	/* the 8042 has not taken our last write */
#define kSB_AuxOutputBufferFull	0x20	/* the waiting byte is the mouse's */

/* Controller commands (written to the command port). */
#define kCP_GetCommandByte	0x20	/* the command byte follows in the data port */
#define kCP_SetCommandByte	0x60	/* the command byte is written to the data port */
#define kCP_DisableMouseClock	0xA7
#define kCP_EnableMouseClock	0xA8
#define kCP_TestMousePort	0xA9
#define kCP_TestController	0xAA
#define kCP_DisableKeyboardClock 0xAD
#define kCP_EnableKeyboardClock	0xAE
#define kCP_TransmitToMouse	0xD4	/* the next data byte goes to the mouse */

/* Command byte bits. */
#define kCB_EnableKeyboardIRQ	0x01
#define kCB_EnableMouseIRQ	0x02
#define kCB_SystemFlag		0x04
#define kCB_DisableKeyboardClock 0x10
#define kCB_DisableMouseClock	0x20
#define kCB_TranslateMode	0x40	/* scan code set 2 arrives as set 1 */

/* Device commands (written to the data port, for the keyboard or mouse). */
#define kDP_SetKeyboardLEDs	0xED
#define kDP_Echo		0xEE
#define kDP_SetKeyboardScanSet	0xF0
#define kDP_GetId		0xF2
#define kDP_SetMouseSampleRate	0xF3	/* also the keyboard's typematic rate */
#define kDP_SetKeyboardTypematic 0xF3
#define kDP_Enable		0xF4
#define kDP_SetDefaultsAndDisable 0xF5
#define kDP_SetDefaults		0xF6
#define kDP_Resend		0xFE
#define kDP_Reset		0xFF

/* Mouse-only device commands. */
#define kDP_SetMouseScaling1To1	0xE6
#define kDP_SetMouseScaling2To1	0xE7
#define kDP_SetMouseResolution	0xE8
#define kDP_GetMouseInformation	0xE9
#define kDP_SetMouseStreamMode	0xEA
#define kDP_RequestMouseData	0xEB

/* Bytes from the devices. */
#define kSC_Extend		0xE0	/* set 1: an extended key follows */
#define kSC_Pause		0xE1
#define kSC_UpBit		0x80	/* set 1: the key went up */
#define kSC_SelfTestPassed	0xAA
#define kSC_Echo		0xEE
#define kSC_Acknowledge		0xFA
#define kSC_Resend		0xFE

/* The operations a request can hold. */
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
