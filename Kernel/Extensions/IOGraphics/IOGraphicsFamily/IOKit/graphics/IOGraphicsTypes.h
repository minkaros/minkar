/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * IOGraphicsTypes.h: the types, constants and registry keys IOGraphics
 * shares between the kernel (IOFramebuffer, IODisplay and their drivers)
 * and the user side (IOKit.framework's graphics functions, the window
 * server, IOHIDSystem). Written for Minkar from how those callers use them.
 */

#ifndef _IOKIT_IOGRAPHICSTYPES_H
#define _IOKIT_IOGRAPHICSTYPES_H

#include <IOKit/IOTypes.h>
/* Its users (IOHIDTypes.h and through it IOHIDevice.cpp) take the registry
 * keys (kIOClassKey, ...) from here. */
#include <IOKit/IOKitKeys.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ---- Scalars --------------------------------------------------------- */

typedef SInt32	IOIndex;		/* a position in a list (depth, connection) */
typedef UInt32	IOSelect;		/* a four-character code */
typedef UInt32	IOFixed1616;		/* 16.16 fixed point */
typedef UInt32	IODisplayVendorID;
typedef UInt32	IODisplayProductID;
typedef SInt32	IODisplayModeID;	/* a driver's name for a mode */
typedef IOIndex	IOPixelAperture;	/* which view of the framebuffer's memory */

/* Mode IDs a driver does not hand out. */
enum {
	kIODisplayModeIDInvalid		= (IODisplayModeID)0xffffffff
};

/* Apertures. The system one is the only one Minkar's drivers have. */
enum {
	kIOFBSystemAperture		= 0
};

/* ---- Geometry: integer screen coordinates ---------------------------- */

typedef struct IOGPoint {
	SInt16	x;
	SInt16	y;
} IOGPoint;

/* Inclusive minimum, exclusive maximum; this order, as IOHIDSystem
 * initializes it. */
typedef struct IOGBounds {
	SInt16	minx;
	SInt16	maxx;
	SInt16	miny;
	SInt16	maxy;
} IOGBounds;

/* ---- Pixels ---------------------------------------------------------- */

/* Pixel formats as strings, a character per bit from the most
 * significant: '-' unused, 'P' an index, 'R'/'G'/'B' the components. */
#define IO8BitIndexedPixels	"PPPPPPPP"
#define IO16BitDirectPixels	"-RRRRRGGGGGBBBBB"
#define IO32BitDirectPixels	"--------RRRRRRRRGGGGGGGGBBBBBBBB"

/* IOPixelInformation.pixelType */
enum {
	kIOCLUTPixels			= 0,	/* indexed, the table can change */
	kIORGBDirectPixels		= 2
};

/* How one depth of one mode lays its pixels out (172 bytes: the server
 * connection takes exactly that size). */
typedef struct IOPixelInformation {
	UInt32		bytesPerRow;
	UInt32		bytesPerPlane;
	UInt32		bitsPerPixel;
	UInt32		pixelType;
	UInt32		componentCount;
	UInt32		bitsPerComponent;
	UInt32		componentMasks[8 * 2];
	char		pixelFormat[64];
	UInt32		__padA;
	UInt32		activeWidth;
	UInt32		activeHeight;
	UInt32		reserved[2];
} IOPixelInformation;

/* ---- Modes ----------------------------------------------------------- */

/* 36 bytes, as the server connection returns it. */
typedef struct IODisplayModeInformation {
	UInt32		nominalWidth;
	UInt32		nominalHeight;
	IOFixed1616	refreshRate;	/* Hz, 16.16 */
	IOIndex		maxDepthIndex;	/* depths 0 to this one */
	UInt32		flags;
	UInt32		reserved[4];
} IODisplayModeInformation;

/* IODisplayModeInformation.flags */
enum {
	kDisplayModeValidFlag		= 0x00000001,
	kDisplayModeSafeFlag		= 0x00000002
};

/* A mode's detailed timing: IOGraphicsLibPrivate.h passes it by pointer;
 * nothing in the tree defines its contents. */
typedef struct IODetailedTimingInformation IODetailedTimingInformation;

/* What a display accepts (from its EDID's range descriptor). */
typedef struct IODisplayTimingRange {
	UInt64	maxPixelClock;		/* Hz */
	UInt32	maxPixelError;
	UInt32	supportedSyncFlags;
	UInt32	supportedSignalLevels;
	UInt32	supportedSignalConfigs;
	UInt32	minFrameRate;		/* Hz */
	UInt32	maxFrameRate;
	UInt32	minLineRate;		/* Hz */
	UInt32	maxLineRate;
	UInt32	maxHorizontalTotal;
	UInt32	maxVerticalTotal;
	UInt8	charSizeHorizontalActive;
	UInt8	charSizeHorizontalBlanking;
	UInt8	charSizeHorizontalSyncOffset;
	UInt8	charSizeHorizontalSyncPulse;
	UInt8	charSizeVerticalActive;
	UInt8	charSizeVerticalBlanking;
	UInt8	charSizeVerticalSyncOffset;
	UInt8	charSizeVerticalSyncPulse;
	UInt8	charSizeHorizontalBorderLeft;
	UInt8	charSizeHorizontalBorderRight;
	UInt8	charSizeVerticalBorderTop;
	UInt8	charSizeVerticalBorderBottom;
	UInt8	charSizeHorizontalTotal;
	UInt8	charSizeVerticalTotal;
	UInt32	minHorizontalActiveClocks;
	UInt32	maxHorizontalActiveClocks;
	UInt32	maxHorizontalBlankingClocks;
	UInt32	maxHorizontalSyncOffsetClocks;
	UInt32	minHorizontalPulseWidthClocks;
	UInt32	maxHorizontalPulseWidthClocks;
	UInt32	minVerticalActiveClocks;
	UInt32	maxVerticalActiveClocks;
	UInt32	maxVerticalBlankingClocks;
	UInt32	maxVerticalSyncOffsetClocks;
	UInt32	minVerticalPulseWidthClocks;
	UInt32	maxVerticalPulseWidthClocks;
	UInt32	maxHorizontalBorderLeft;
	UInt32	maxHorizontalBorderRight;
	UInt32	maxVerticalBorderTop;
	UInt32	maxVerticalBorderBottom;
} IODisplayTimingRange;

/* IODisplayTimingRange.supportedSyncFlags */
enum {
	kIORangeSupportsSeparateSyncs	= 0x00000001,
	kIORangeSupportsSyncOnGreen	= 0x00000002,
	kIORangeSupportsCompositeSync	= 0x00000004,
	kIORangeSupportsVSyncSerration	= 0x00000008
};

/* IODisplayTimingRange.supportedSignalConfigs */
enum {
	kIORangeSupportsInterlacedCEATiming	= 0x00000004
};

/* ---- Attributes (IOFramebuffer::setAttribute/getAttribute) ----------- */

enum {
	kIOPowerAttribute		= 'powr'	/* 0 off ... on */
};

/* ---- Connections (a framebuffer's outputs) --------------------------- */

enum {
	kConnectionFlags		= 'flag',
	kConnectionSupportsHLDDCSense	= 'hddc',
	kConnectionCheckEnable		= 'cena'
};

/* kConnectionFlags values */
enum {
	kIOConnectionBuiltIn		= 0x00000800
};

/* ---- DDC ------------------------------------------------------------- */

enum {
	kIODDCBlockTypeEDID	= 0
};

/* ---- Connection types for IOServiceOpen ------------------------------ */

enum {
	kIOFBServerConnectType	= 0,	/* the window server: modes, memory */
	kIOFBSharedConnectType	= 1	/* anyone, while a server has the framebuffer */
};

/* Memory types for IOConnectMapMemory64 on the server connection */
enum {
	kIOFBVRAMMemory		= 110	/* all of VRAM */
};

/* ---- Notifications to a framebuffer's clients ------------------------ */

enum {
	kIOFBNotifyDisplayModeWillChange	= 1,
	kIOFBNotifyDisplayModeDidChange		= 2,
	kIOFBNotifyWillSleep			= 3,
	kIOFBNotifyDidWake			= 4,
	kIOFBNotifyDidPowerOff			= 5,
	kIOFBNotifyWillPowerOn			= 6,
	kIOFBNotifyWillPowerOff			= 7,
	kIOFBNotifyProbed			= 60,
	kIOFBNotifyTerminated			= 90
};

/* ---- Transforms (rotation) ------------------------------------------- */

enum {
	kIOFBRotateFlags	= 0x0000000f
};

/* ---- Display identification ------------------------------------------ */

enum {
	kDisplayVendorIDUnknown		= 'unkn',
	kDisplayProductIDGeneric	= 0x717
};

enum {
	kDisplaySubPixelLayoutRGB	= 0x00000001
};

/* ---- Keys: IODisplayCreateInfoDictionary and the display overrides --- */

/*
 * A key's value is interface: a published binary carries it compiled in
 * and must find it. Each value below comes from an allowed input
 * (Docs/Licensing.md, "How a file goes"), and the commit that set it
 * cites the project, file, line and commit it was taken from.
 */

#define kDisplayVendorID		"DisplayVendorID"
#define kDisplayProductID		"DisplayProductID"
#define kDisplaySerialNumber		"DisplaySerialNumber"
#define kDisplayProductName		"DisplayProductName"
#define kDisplayWeekOfManufacture	"DisplayWeekManufacture"
#define kDisplayYearOfManufacture	"DisplayYearManufacture"
#define kDisplayHorizontalImageSize	"DisplayHorizontalImageSize"
#define kDisplayVerticalImageSize	"DisplayVerticalImageSize"
#define kDisplayBrightnessAffectsGamma	"DisplayBrightnessAffectsGamma"

/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: no allowed input gives the value of these
 * info-dictionary keys, so they are not defined here (a provisional value
 * is never written; Docs/Licensing.md). IOKit.framework leaves them out of
 * IODisplayCreateInfoDictionary. The maintainer decides.
 *   kDisplayBundleKey
 *   kDisplayRedPointX, kDisplayRedPointY, kDisplayGreenPointX,
 *   kDisplayGreenPointY, kDisplayBluePointX, kDisplayBluePointY,
 *   kDisplayWhitePointX, kDisplayWhitePointY, kDisplayWhiteGamma
 *   kDisplayViewAngleAffectsGamma, kDisplayFixedPixelFormat,
 *   kDisplaySubPixelLayout
 */

/* ---- Keys: properties in the I/O Registry ---------------------------- */

/* On an IODisplay (AppleDisplay, AppleBacklightDisplay) */
#define kIODisplayEDIDKey		"IODisplayEDID"
#define kIODisplayEDIDOriginalKey	"IODisplayEDIDOriginal"
#define kIODisplayLocationKey		"IODisplayLocation"
#define kIODisplayConnectFlagsKey	"IODisplayConnectFlags"
#define kIODisplayHasBacklightKey	"IODisplayHasBacklight"
#define kIODisplayIsDigitalKey		"IODisplayIsDigital"
#define kIODisplayPrefKeyKey		"IODisplayPrefsKey"
#define kIODisplayAttributesKey		"IODisplayAttributes"
/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: kAppleDisplayTypeKey (on an IODisplay)
 * and kIODisplayOverrideMatchingKey (in a display override) have no allowed
 * input for their value and are not defined. Nothing in the tree publishes
 * either; IOKit.framework reads them only when they are defined.
 */

/* IODisplayParameters: a dictionary of parameters, each a dictionary of
 * value, min and max. */
#define kIODisplayParametersKey		"IODisplayParameters"
#define kIODisplayValueKey		"value"
#define kIODisplayMinValueKey		"min"
#define kIODisplayMaxValueKey		"max"
#define kIODisplayParametersCommitKey	"commit"

/* The parameters themselves (their keys in IODisplayParameters). */
#define kIODisplayBrightnessKey		"brightness"

/* On an IOFramebuffer */
#define kIOFBTransformKey		"IOFBTransform"
#define kIOFBBuiltInKey			"built-in"
/* MINKAR-INTERFACE-UNSOURCED-WAITING: kIOFBI2CInterfaceIDsKey (a framebuffer's
 * I2C buses) has no allowed input for its value and is not defined; without it
 * IOFBGetI2CInterfaceCount finds no bus. */
#define kIOFBMemorySizeKey		"IOFBMemorySize"

/* On an accelerator, and on a framebuffer pointing at one */
#define kIOAccelTypesKey		"IOAccelTypes"
#define kIOAccelIndexKey		"IOAccelIndex"
#define kIOAcceleratorClassName		"IOAccelerator"

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOGRAPHICSTYPES_H */
