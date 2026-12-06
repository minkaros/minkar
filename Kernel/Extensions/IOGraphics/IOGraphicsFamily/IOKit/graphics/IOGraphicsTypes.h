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

#define IOGRAPHICSTYPES_REV	100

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
	kIODisplayModeIDInvalid		= (IODisplayModeID)0xffffffff,
	kIODisplayModeIDBootProgrammable = (IODisplayModeID)0xfffffffb,
	kIODisplayModeIDReservedBase	= (IODisplayModeID)0x80000000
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

typedef struct IOGSize {
	SInt16	width;
	SInt16	height;
} IOGSize;

/* Inclusive minimum, exclusive maximum; this order, as IOHIDSystem
 * initializes it. */
typedef struct IOGBounds {
	SInt16	minx;
	SInt16	maxx;
	SInt16	miny;
	SInt16	maxy;
} IOGBounds;

/* ---- Pixels ---------------------------------------------------------- */

/* A pixel format as a string, a character per bit from the most
 * significant: '-' unused, 'P' an index, 'R'/'G'/'B' the components. */
typedef char IOPixelEncoding[64];

#define IO1BitIndexedPixels	"P"
#define IO2BitIndexedPixels	"PP"
#define IO4BitIndexedPixels	"PPPP"
#define IO8BitIndexedPixels	"PPPPPPPP"
#define IO16BitDirectPixels	"-RRRRRGGGGGBBBBB"
#define IO32BitDirectPixels	"--------RRRRRRRRGGGGGGGGBBBBBBBB"
#define IO30BitDirectPixels	"--RRRRRRRRRRGGGGGGGGGGBBBBBBBBBB"
#define IO64BitDirectPixels	"-16R16G16B16"
#define IO16BitFloatPixels	"-16FR16FG16FB16"
#define IO32BitFloatPixels	"-32FR32FG32FB32"
#define IOYUV422Pixels		"Y4U2V2"
#define IO8BitOverlayPixels	"O8"
#define IOPagedPixels		"Page1"

#define kIOMaxPixelBits		64

/* IOPixelInformation.pixelType */
enum {
	kIOCLUTPixels			= 0,	/* indexed, the table can change */
	kIOFixedCLUTPixels		= 1,	/* indexed, a fixed table */
	kIORGBDirectPixels		= 2,
	kIOMonoDirectPixels		= 3,
	kIOMonoInverseDirectPixels	= 4,
	kIORGBSignedDirectPixels	= 5,
	kIORGBSignedFloatingPointPixels	= 6
};

/* IOPixelInformation.flags */
enum {
	kFramebufferSupportsCopybackCache	= 0x00010000,
	kFramebufferSupportsWritethruCache	= 0x00020000,
	kFramebufferSupportsGammaCorrection	= 0x00040000,
	kFramebufferDisableAltivecAccess	= 0x00080000
};

/* How one depth of one mode lays its pixels out. */
typedef struct IOPixelInformation {
	UInt32		bytesPerRow;
	UInt32		bytesPerPlane;
	UInt32		bitsPerPixel;
	UInt32		pixelType;
	UInt32		componentCount;
	UInt32		bitsPerComponent;
	UInt32		componentMasks[8 * 2];
	IOPixelEncoding	pixelFormat;
	IOOptionBits	flags;
	UInt32		activeWidth;
	UInt32		activeHeight;
	UInt32		reserved[2];
} IOPixelInformation;

/* ---- Modes ----------------------------------------------------------- */

typedef struct IODisplayModeInformation {
	UInt32		nominalWidth;
	UInt32		nominalHeight;
	IOFixed1616	refreshRate;	/* Hz, 16.16 */
	IOIndex		maxDepthIndex;	/* depths 0 to this one */
	UInt32		flags;
	UInt16		imageWidth;	/* millimetres, 0 if not known */
	UInt16		imageHeight;
	UInt32		reserved[3];
} IODisplayModeInformation;

/* IODisplayModeInformation.flags, and the flags of IOTimingInformation */
enum {
	kDisplayModeValidFlag		= 0x00000001,
	kDisplayModeSafeFlag		= 0x00000002,
	kDisplayModeDefaultFlag		= 0x00000004,
	kDisplayModeAlwaysShowFlag	= 0x00000008,
	kDisplayModeNeverShowFlag	= 0x00000080,
	kDisplayModeNotResizeFlag	= 0x00000010,
	kDisplayModeRequiresPanFlag	= 0x00000020,
	kDisplayModeInterlacedFlag	= 0x00000040,
	kDisplayModeSimulscanFlag	= 0x00000100,
	kDisplayModeNotPresetFlag	= 0x00000200,
	kDisplayModeBuiltInFlag		= 0x00000400,
	kDisplayModeStretchedFlag	= 0x00000800,
	kDisplayModeNotGraphicsQualityFlag = 0x00001000,
	kDisplayModeValidateAgainstDisplay = 0x00002000,
	kDisplayModeTelevisionFlag	= 0x00100000,
	kDisplayModeValidForMirroringFlag = 0x00200000,
	kDisplayModeAcceleratorBackedFlag = 0x00400000,
	kDisplayModeValidForHiResFlag	= 0x00800000,
	kDisplayModeValidForAirPlayFlag	= 0x01000000,
	kDisplayModeNativeFlag		= 0x02000000
};

/* The detailed timing of a mode: pixel clock in Hz, sizes in pixels or
 * lines. */
typedef struct IODetailedTimingInformationV2 {
	UInt32	__reservedA[3];
	UInt32	horizontalScaledInset;
	UInt32	verticalScaledInset;
	UInt32	scalerFlags;
	UInt32	horizontalScaled;
	UInt32	verticalScaled;
	UInt32	signalConfig;
	UInt32	signalLevels;
	UInt64	pixelClock;
	UInt64	minPixelClock;
	UInt64	maxPixelClock;
	UInt32	horizontalActive;
	UInt32	horizontalBlanking;
	UInt32	horizontalSyncOffset;
	UInt32	horizontalSyncPulseWidth;
	UInt32	verticalActive;
	UInt32	verticalBlanking;
	UInt32	verticalSyncOffset;
	UInt32	verticalSyncPulseWidth;
	UInt32	horizontalBorderLeft;
	UInt32	horizontalBorderRight;
	UInt32	verticalBorderTop;
	UInt32	verticalBorderBottom;
	UInt32	horizontalSyncConfig;
	UInt32	horizontalSyncLevel;
	UInt32	verticalSyncConfig;
	UInt32	verticalSyncLevel;
	UInt32	numLinks;
	UInt32	verticalBlankingExtension;
	UInt16	pixelEncoding;
	UInt16	bitsPerColorComponent;
	UInt16	colorimetry;
	UInt16	dynamicRange;
	UInt16	dscCompressedBitsPerPixel;
	UInt16	dscSliceHeight;
	UInt16	dscSliceWidth;
	UInt16	verticalBlankingMaxStretchPerFrame;
	UInt16	verticalBlankingMaxShrinkPerFrame;
	UInt16	__reservedB[3];
	UInt32	__reservedC[4];
} IODetailedTimingInformationV2;
typedef IODetailedTimingInformationV2 IODetailedTimingInformation;

/* IODetailedTimingInformationV2.signalConfig */
enum {
	kIODigitalSignal	= 0x00000001,
	kIOAnalogSetupExpected	= 0x00000002,
	kIOInterlacedCEATiming	= 0x00000004,
	kIONTSCTiming		= 0x00000008,
	kIOPALTiming		= 0x00000010,
	kIODSCBlockPredEnable	= 0x00000020,
	kIOMultiAlignedTiming	= 0x00000040
};

/* .horizontalSyncConfig, .verticalSyncConfig */
enum {
	kIOSyncPositivePolarity	= 0x00000001
};

typedef struct IOTimingInformation {
	UInt32	appleTimingID;		/* 0: none; see kIOTimingIDInvalid */
	UInt32	flags;
	union {
		IODetailedTimingInformationV2	v2;
	} detailedInfo;
} IOTimingInformation;

/* IOTimingInformation.flags */
enum {
	kIODetailedTimingValid	= 0x80000000,
	kIOScalingInfoValid	= 0x40000000
};

enum {
	kIOTimingIDInvalid	= 0,
	kIOTimingIDApple_FixedRateLCD = 42,
	kIOTimingIDVESA_640x480_60hz = 230
};

/* A mode and its timing, as a driver describes it to IOFramebuffer. */
typedef struct IOFBDisplayModeDescription {
	IODisplayModeInformation	info;
	IOTimingInformation		timingInfo;
} IOFBDisplayModeDescription;

/* What a display accepts (from its EDID's range descriptor). */
typedef struct IODisplayTimingRangeV2 {
	UInt32	__reservedA[1];
	UInt32	version;
	UInt32	__reservedB[5];
	UInt64	minPixelClock;		/* Hz */
	UInt64	maxPixelClock;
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
	UInt32	__reservedD[2];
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
	UInt16	__reservedE;
	UInt32	minHorizontalActiveClocks;
	UInt32	maxHorizontalActiveClocks;
	UInt32	minHorizontalBlankingClocks;
	UInt32	maxHorizontalBlankingClocks;
	UInt32	minHorizontalSyncOffsetClocks;
	UInt32	maxHorizontalSyncOffsetClocks;
	UInt32	minHorizontalPulseWidthClocks;
	UInt32	maxHorizontalPulseWidthClocks;
	UInt32	minVerticalActiveClocks;
	UInt32	maxVerticalActiveClocks;
	UInt32	minVerticalBlankingClocks;
	UInt32	maxVerticalBlankingClocks;
	UInt32	minVerticalSyncOffsetClocks;
	UInt32	maxVerticalSyncOffsetClocks;
	UInt32	minVerticalPulseWidthClocks;
	UInt32	maxVerticalPulseWidthClocks;
	UInt32	minHorizontalBorderLeft;
	UInt32	maxHorizontalBorderLeft;
	UInt32	minHorizontalBorderRight;
	UInt32	maxHorizontalBorderRight;
	UInt32	minVerticalBorderTop;
	UInt32	maxVerticalBorderTop;
	UInt32	minVerticalBorderBottom;
	UInt32	maxVerticalBorderBottom;
	UInt32	maxNumLinks;
	UInt32	minLink0PixelClock;	/* kHz */
	UInt32	maxLink0PixelClock;
	UInt32	minLink1PixelClock;
	UInt32	maxLink1PixelClock;
	UInt16	supportedPixelEncoding;
	UInt16	supportedBitsPerColorComponent;
	UInt16	supportedColorimetryModes;
	UInt16	supportedDynamicRangeModes;
	UInt32	__reservedF[1];
} IODisplayTimingRangeV2;
typedef IODisplayTimingRangeV2 IODisplayTimingRange;

/* IODisplayTimingRange.supportedSyncFlags */
enum {
	kIORangeSupportsSeparateSyncs	= 0x00000001,
	kIORangeSupportsSyncOnGreen	= 0x00000002,
	kIORangeSupportsCompositeSync	= 0x00000004,
	kIORangeSupportsVSyncSerration	= 0x00000008,
	kIORangeSupportsVRR		= 0x00000010
};

/* IODisplayTimingRange.supportedSignalConfigs */
enum {
	kIORangeSupportsInterlacedCEATiming	= 0x00000004,
	kIORangeSupportsInterlacedCEATimingWithConfirm = 0x00000008,
	kIORangeSupportsMultiAlignedTiming	= 0x00000040
};

/* ---- Colour tables and gamma ----------------------------------------- */

typedef UInt16 IOColorComponent;

typedef struct IOColorEntry {
	UInt16			index;
	IOColorComponent	red;
	IOColorComponent	green;
	IOColorComponent	blue;
} IOColorEntry;

/* setCLUTWithEntries options */
enum {
	kSetCLUTByValue		= 0x00000001,	/* index from each entry */
	kSetCLUTImmediately	= 0x00000002,
	kSetCLUTWithLuminance	= 0x00000004
};

/* ---- Hardware cursor ------------------------------------------------- */

enum {
	kTransparentEncoding	= 0,
	kInvertingEncoding	= 1
};

enum {
	kTransparentEncodedPixel = 0x01,
	kInvertingEncodedPixel	= 0x02
};

enum {
	kHardwareCursorDescriptorMajorVersion = 0x0001,
	kHardwareCursorDescriptorMinorVersion = 0x0000
};

typedef struct IOHardwareCursorDescriptor {
	UInt16		majorVersion;
	UInt16		minorVersion;
	UInt32		height;
	UInt32		width;
	UInt32		bitDepth;	/* or a pixel type for direct cursors */
	UInt32		maskBitDepth;
	UInt32		numColors;
	UInt32 *	colorEncodings;
	UInt32		flags;
	UInt32		supportedSpecialEncodings;
	UInt32		specialEncodings[16];
} IOHardwareCursorDescriptor;

enum {
	kHardwareCursorInfoMajorVersion	= 0x0001,
	kHardwareCursorInfoMinorVersion	= 0x0000
};

typedef struct IOHardwareCursorInfo {
	UInt16		majorVersion;
	UInt16		minorVersion;
	UInt32		cursorHeight;
	UInt32		cursorWidth;
	IOColorEntry *	colorMap;
	UInt8 *		hardwareCursorData;
	UInt16		cursorHotSpotX;
	UInt16		cursorHotSpotY;
	UInt32		reserved[5];
} IOHardwareCursorInfo;

/* ---- Interrupts a driver can register for ---------------------------- */

enum {
	kIOFBVBLInterruptType		= 'vbl ',
	kIOFBHBLInterruptType		= 'hbl ',
	kIOFBFrameInterruptType		= 'fram',
	kIOFBConnectInterruptType	= 'dci ',
	kIOFBChangedInterruptType	= 'chng',
	kIOFBOfflineInterruptType	= 'remv',
	kIOFBOnlineInterruptType	= 'add '
};

/* ---- Attributes (IOFramebuffer::setAttribute/getAttribute) ----------- */

enum {
	kIOPowerAttribute		= 'powr',	/* 0 off ... on */
	kIOHardwareCursorAttribute	= 'crsr',
	kIOMirrorAttribute		= 'mirr',
	kIOMirrorDefaultAttribute	= 'mrdf',
	kIOCapturedAttribute		= 'capd',
	kIOCursorControlAttribute	= 'crsc',
	kIOSystemPowerAttribute		= 'spwr',
	kIOWindowServerActiveAttribute	= 'wsrv',
	kIOVRAMSaveAttribute		= 'vrsv',
	kIODeferCLUTSetAttribute	= 'vclt',
	kIOClamshellStateAttribute	= 'clam',
	kIOFBDisplayPortTrainingAttribute = 'dpta',
	kIOFBLimitHDCPAttribute		= 'hdcp',
	kIOFBLimitHDCPStateAttribute	= 'sHDC',
	kIOFBStop			= 'stop',
	kIOFBRedGammaScaleAttribute	= 'gsc0',
	kIOFBGreenGammaScaleAttribute	= 'gsc1',
	kIOFBBlueGammaScaleAttribute	= 'gsc2',
	kIOFBHDRMetaDataAttribute	= 'hdrm',
	kIOBuiltinPanelPowerAttribute	= 'pnlp'
};

/* kIOMirrorAttribute values */
enum {
	kIOMirrorIsPrimary	= 0x80000000,
	kIOMirrorHWClipped	= 0x40000000,
	kIOMirrorIsMirrored	= 0x20000000
};

/* kIOMirrorDefaultAttribute values */
enum {
	kIOMirrorDefault	= 0x00000001,
	kIOMirrorForced		= 0x00000002
};

/* kIOWindowServerActiveAttribute values */
enum {
	kIOWSAA_Unaccelerated	= 0x00000000,
	kIOWSAA_Accelerated	= 0x00000001,
	kIOWSAA_From_Accelerator = 0x00000002,
	kIOWSAA_DeferStart	= 0x00000100,
	kIOWSAA_DeferEnd	= 0x00000200,
	kIOWSAA_NonConsoleDevice = 0x00000400,
	kIOWSAA_Transactional	= 0x00000010,
	kIOWSAA_StateMask	= 0x00000fff,
	kIOWSAA_Hibernate	= 0x00000004,
	kIOWSAA_Sleep		= 0x00000008,
	kIOWSAA_Reserved	= 0xf0000000
};

/* ---- Connections (a framebuffer's outputs) --------------------------- */

enum {
	kConnectionFlags		= 'flag',
	kConnectionSyncEnable		= 'sync',
	kConnectionSyncFlags		= 'sycf',
	kConnectionSupportsAppleSense	= 'asns',
	kConnectionSupportsLLDDCSense	= 'lddc',
	kConnectionSupportsHLDDCSense	= 'hddc',
	kConnectionEnable		= 'enab',
	kConnectionCheckEnable		= 'cena',
	kConnectionProbe		= 'prob',
	kConnectionIgnore		= '\0igr',
	kConnectionChanged		= 'chng',
	kConnectionPower		= 'powr',
	kConnectionPostWake		= 'pwak',
	kConnectionDisplayParameterCount = 'pcnt',
	kConnectionDisplayParameters	= 'parm',
	kConnectionOverscan		= 'oscn',
	kConnectionVideoBest		= 'vbst',
	kConnectionRedGammaScale	= 'rgsc',
	kConnectionGreenGammaScale	= 'ggsc',
	kConnectionBlueGammaScale	= 'bgsc',
	kConnectionGammaScale		= 'gsc ',
	kConnectionFlushParameters	= 'flus',
	kConnectionVBLMultiplier	= 'vblm',
	kConnectionHandleDisplayPortEvent = 'dpir',
	kConnectionPanelTimingDisable	= 'pnlt',
	kConnectionColorMode		= 'cyuv',
	kConnectionColorModesSupported	= 'colr',
	kConnectionColorDepthsSupported	= ' bpc',
	kConnectionControllerDepthsSupported = '\0grd',
	kConnectionControllerColorDepth	= '\0dpd',
	kConnectionControllerDitherControl = '\0gdc',
	kConnectionDisplayFlags		= 'dflg',
	kConnectionEnableAudio		= 'aud ',
	kConnectionAudioStreaming	= 'auds',
	kConnectionStartOfFrameTime	= 'soft'
};

/* kConnectionFlags values */
enum {
	kIOConnectionBuiltIn		= 0x00000800,
	kIOConnectionStereoSync		= 0x00008000,
	kIOConnectionDisplayPort	= 0x00000400
};

/* kConnectionSyncControl values */
enum {
	kIOHSyncDisable		= 0x00000001,
	kIOVSyncDisable		= 0x00000002,
	kIOCSyncDisable		= 0x00000004,
	kIONoSeparateSyncControl = 0x00000040,
	kIOTriStateSyncs	= 0x00000080,
	kIOSyncOnBlue		= 0x00000008,
	kIOSyncOnGreen		= 0x00000010,
	kIOSyncOnRed		= 0x00000020
};

/* kConnectionHandleDisplayPortEvent values */
enum {
	kIODPEventStart				= 1,
	kIODPEventIdle				= 2,
	kIODPEventForceRetrain			= 3,
	kIODPEventRemoteControlCommandPending	= 256,
	kIODPEventAutomatedTestRequest		= 257,
	kIODPEventContentProtection		= 258,
	kIODPEventMCCS				= 259,
	kIODPEventSinkSpecific			= 260
};

/* ---- DDC ------------------------------------------------------------- */

enum {
	kIODDCBlockTypeEDID	= 0
};

/* getDDCBlock options */
enum {
	kIODDCForceRead		= 0x00000001
};

/* ---- Connection types for IOServiceOpen ------------------------------ */

enum {
	kIOFBServerConnectType	= 0,	/* the window server: modes, memory */
	kIOFBSharedConnectType	= 1,	/* anyone: shared cursor memory, notifications */
	kIOFBDiagnoseConnectType = 2
};

enum {
	kIOFBEngineControllerConnectType = 20,
	kIOFBEngineConnectType	= 21
};

/* IOFBGetAttributeForFramebuffer etc. options */
enum {
	kIOFBVRAMMemory		= 110,	/* clientMemoryForType: all of VRAM */
	kIOFBCursorMemory	= 100
};

/* ---- Notifications to a framebuffer's clients ------------------------ */

enum {
	kIOFBNotifyDisplayModeWillChange	= 1,
	kIOFBNotifyDisplayModeDidChange		= 2,
	kIOFBNotifyWillSleep			= 3,
	kIOFBNotifyDidWake			= 4,
	kIOFBNotifyDidPowerOff			= 5,
	kIOFBNotifyWillPowerOn			= 6,
	kIOFBNotifyDidSleep	= kIOFBNotifyDidPowerOff,
	kIOFBNotifyWillWake	= kIOFBNotifyWillPowerOn,
	kIOFBNotifyWillPowerOff			= 7,
	kIOFBNotifyDidPowerOn			= 8,
	kIOFBNotifyWillChangeSpeed		= 9,
	kIOFBNotifyDidChangeSpeed		= 10,
	kIOFBNotifyHDACodecWillPowerOff		= 11,
	kIOFBNotifyHDACodecDidPowerOff		= 12,
	kIOFBNotifyHDACodecWillPowerOn		= 13,
	kIOFBNotifyHDACodecDidPowerOn		= 14,
	kIOFBNotifyClamshellChange		= 20,
	kIOFBNotifyCaptureChange		= 30,
	kIOFBNotifyOnlineChange			= 40,
	kIOFBNotifyDisplayDimsChange		= 50,
	kIOFBNotifyProbed			= 60,
	kIOFBNotifyVRAMReady			= 70,
	kIOFBNotifyWSAAWillEnterDefer		= 80,
	kIOFBNotifyWSAAWillExitDefer		= 81,
	kIOFBNotifyWSAADidEnterDefer		= 82,
	kIOFBNotifyWSAADidExitDefer		= 83,
	kIOFBNotifyWSAAEnterDefer	= kIOFBNotifyWSAAWillEnterDefer,
	kIOFBNotifyWSAAExitDefer	= kIOFBNotifyWSAAWillExitDefer,
	kIOFBNotifyTerminated			= 90
};

/* Message to an IOFramebuffer's shared-connection notification port. */
enum {
	kIOFBVBLNotification		= 0,
	kIOFBModeChangeNotification	= 1
};

/* ---- Transforms (rotation) ------------------------------------------- */

enum {
	kIOFBSwapAxes		= 0x00000001,
	kIOFBInvertX		= 0x00000002,
	kIOFBInvertY		= 0x00000004,
	kIOFBRotateFlags	= 0x0000000f,

	kIOFBRotate0		= 0x00000000,
	kIOFBRotate90		= kIOFBSwapAxes | kIOFBInvertX,
	kIOFBRotate180		= kIOFBInvertX | kIOFBInvertY,
	kIOFBRotate270		= kIOFBSwapAxes | kIOFBInvertY
};

/* ---- Display identification ------------------------------------------ */

enum {
	kDisplayVendorIDUnknown		= 'unkn',
	kDisplayProductIDGeneric	= 0x717
};

enum {
	kDisplaySubPixelLayoutUndefined	= 0x00000000,
	kDisplaySubPixelLayoutRGB	= 0x00000001,
	kDisplaySubPixelLayoutBGR	= 0x00000002,
	kDisplaySubPixelLayoutQuadGBL	= 0x00000003,
	kDisplaySubPixelLayoutQuadGBR	= 0x00000004
};

enum {
	kDisplaySubPixelConfigurationUndefined	= 0x00000000,
	kDisplaySubPixelConfigurationDelta	= 0x00000001,
	kDisplaySubPixelConfigurationStripe	= 0x00000002,
	kDisplaySubPixelConfigurationStripeOffset = 0x00000003,
	kDisplaySubPixelConfigurationQuad	= 0x00000004
};

enum {
	kDisplaySubPixelShapeUndefined	= 0x00000000,
	kDisplaySubPixelShapeRound	= 0x00000001,
	kDisplaySubPixelShapeSquare	= 0x00000002,
	kDisplaySubPixelShapeRectangular = 0x00000003,
	kDisplaySubPixelShapeOval	= 0x00000004,
	kDisplaySubPixelShapeElliptical	= 0x00000005
};

/* ---- Keys: IODisplayCreateInfoDictionary and the display overrides --- */

#define kDisplayVendorID		"DisplayVendorID"
#define kDisplayProductID		"DisplayProductID"
#define kDisplaySerialNumber		"DisplaySerialNumber"
#define kDisplaySerialString		"DisplaySerialString"
#define kDisplayProductName		"DisplayProductName"
#define kDisplayBundleKey		"DisplayBundle"
#define kDisplayWeekOfManufacture	"DisplayWeekManufacture"
#define kDisplayYearOfManufacture	"DisplayYearManufacture"
#define kDisplayHorizontalImageSize	"DisplayHorizontalImageSize"
#define kDisplayVerticalImageSize	"DisplayVerticalImageSize"
#define kDisplayRedPointX		"DisplayRedPointX"
#define kDisplayRedPointY		"DisplayRedPointY"
#define kDisplayGreenPointX		"DisplayGreenPointX"
#define kDisplayGreenPointY		"DisplayGreenPointY"
#define kDisplayBluePointX		"DisplayBluePointX"
#define kDisplayBluePointY		"DisplayBluePointY"
#define kDisplayWhitePointX		"DisplayWhitePointX"
#define kDisplayWhitePointY		"DisplayWhitePointY"
#define kDisplayWhiteGamma		"DisplayWhiteGamma"
#define kDisplayBrightnessAffectsGamma	"DisplayBrightnessAffectsGamma"
#define kDisplayViewAngleAffectsGamma	"DisplayViewAngleAffectsGamma"
#define kDisplayCSProfile		"DisplayCSProfile"
#define kDisplayGammaChannels		"DisplayGammaChannels"
#define kDisplayGammaEntryCount		"DisplayGammaEntryCount"
#define kDisplayGammaEntrySize		"DisplayGammaEntrySize"
#define kDisplayGammaTable		"DisplayGammaTable"
#define kDisplayFixedPixelFormat	"DisplayFixedPixelFormat"
#define kDisplaySubPixelLayout		"DisplaySubPixelLayout"
#define kDisplaySubPixelConfiguration	"DisplaySubPixelConfiguration"
#define kDisplaySubPixelShape		"DisplaySubPixelShape"

/* ---- Keys: properties in the I/O Registry ---------------------------- */

/* On an IODisplay (AppleDisplay, AppleBacklightDisplay) */
#define kIODisplayEDIDKey		"IODisplayEDID"
#define kIODisplayEDIDOriginalKey	"IODisplayEDIDOriginal"
#define kIODisplayLocationKey		"IODisplayLocation"
#define kIODisplayConnectFlagsKey	"IODisplayConnectFlags"
#define kIODisplayHasBacklightKey	"IODisplayHasBacklight"
#define kIODisplayIsDigitalKey		"IODisplayIsDigital"
#define kIODisplayIsHDMISinkKey		"IODisplayIsHDMISink"
#define kIODisplayPrefKeyKey		"IODisplayPrefsKey"
#define kIODisplayAttributesKey		"IODisplayAttributes"
#define kIODisplayOverrideMatchingKey	"IODisplayOverrideMatching"
#define kIODisplayGUIDKey		"IODisplayGUID"
#define kAppleDisplayTypeKey		"AppleDisplayType"
#define kAppleSenseKey			"AppleSense"

/* IODisplayParameters: a dictionary of parameters, each a dictionary of
 * value, min and max. */
#define kIODisplayParametersKey		"IODisplayParameters"
#define kIODisplayGUIDKeyLegacy		kIODisplayGUIDKey
#define kIODisplayValueKey		"value"
#define kIODisplayMinValueKey		"min"
#define kIODisplayMaxValueKey		"max"
#define kIODisplayParametersCommitKey	"commit"
#define kIODisplayParametersDefaultKey	"defaults"
#define kIODisplayParametersFlushKey	"flush"

/* The parameters themselves (their keys in IODisplayParameters). */
#define kIODisplayBrightnessKey		"brightness"
#define kIODisplayLinearBrightnessKey	"linear-brightness"
#define kIODisplayUsableLinearBrightnessKey "usable-linear-brightness"
#define kIODisplayBrightnessFadeKey	"brightness-fade"
#define kIODisplayContrastKey		"contrast"
#define kIODisplayHorizontalPositionKey	"horizontal-position"
#define kIODisplayHorizontalSizeKey	"horizontal-size"
#define kIODisplayVerticalPositionKey	"vertical-position"
#define kIODisplayVerticalSizeKey	"vertical-size"
#define kIODisplayTrapezoidKey		"trapezoid"
#define kIODisplayPincushionKey		"pincushion"
#define kIODisplayParallelogramKey	"parallelogram"
#define kIODisplayRotationKey		"rotation"
#define kIODisplayTheatreModeKey	"theatre-mode"
#define kIODisplayTheatreModeWindowKey	"theatre-mode-window"
#define kIODisplayOverscanKey		"oscn"
#define kIODisplayVideoBestKey		"vbst"
#define kIODisplaySelectedColorModeKey	"cyuv"
#define kIODisplayRedGammaScaleKey	"rgsc"
#define kIODisplayGreenGammaScaleKey	"ggsc"
#define kIODisplayBlueGammaScaleKey	"bgsc"
#define kIODisplayGammaScaleKey		"gsc "
#define kIODisplayPowerStateKey		"dsyp"
#define kIODisplayControllerIDKey	"IODisplayControllerID"
#define kIODisplayCapabilityStringKey	"IODisplayCapabilityString"
#define kIODisplayAudioMuteAndScreenBlankKey "aupc"
#define kIODisplayAudioVolumeKey	"aupv"
#define kIODisplayAudioMuteKey		"aumt"
#define kIODisplaySpeakerVolumeKey	"aupv"
#define kIODisplaySpeakerSelectKey	"ausp"
#define kIODisplayMicrophoneVolumeKey	"auim"
#define kIODisplayAmbientLightSensorKey	"als "
#define kIODisplayAudioTrebleKey	"autr"
#define kIODisplayAudioBassKey		"auba"
#define kIODisplayAudioBalanceLRKey	"aubl"
#define kIODisplayAudioProcessorModeKey	"aupm"
#define kIODisplayPowerModeKey		"pwrm"
#define kIODisplayManufacturerSpecificKey "mfsp"
#define kIODisplayRedDriveKey		"rdrv"
#define kIODisplayGreenDriveKey		"gdrv"
#define kIODisplayBlueDriveKey		"bdrv"
#define kIODisplayRedBiasKey		"rbia"
#define kIODisplayGreenBiasKey		"gbia"
#define kIODisplayBlueBiasKey		"bbia"
#define kIODisplayGammaKey		"gama"
#define kIODisplayParameterSetKey	"pset"

/* On an IOFramebuffer */
#define kIOFBTransformKey		"IOFBTransform"
#define kIOFBBuiltInKey			"built-in"
#define kIOFBI2CInterfaceIDsKey		"IOFBI2CInterfaceIDs"
#define kIOFBI2CInterfaceInfoKey	"IOFBI2CInterfaceInfo"
#define kIOFBMemorySizeKey		"IOFBMemorySize"
#define kIOFBProbeOptionsKey		"IOFBProbeOptions"
#define kIOFBGammaWidthKey		"IOFBGammaWidth"
#define kIOFBGammaCountKey		"IOFBGammaCount"
#define kIOFBGammaHeaderSizeKey		"IOFBGammaHeaderSize"
#define kIOFBCLUTDeferKey		"IOFBCLUTDefer"
#define kIOFBDetailedTimingsKey		"IOFBDetailedTimings"
#define kIOFBTimingRangeKey		"IOFBTimingRange"
#define kIOFBScalerInfoKey		"IOFBScalerInfo"
#define kIOFBCursorInfoKey		"IOFBCursorInfo"
#define kIOFBHostAccessFlagsKey		"IOFBHostAccessFlags"
#define kIOFBWaitCursorFramesKey	"IOFBWaitCursorFrames"
#define kIOFBWaitCursorPeriodKey	"IOFBWaitCursorPeriod"
#define kIOFBConfigKey			"IOFBConfig"
#define kIOFBModesKey			"IOFBModes"
#define kIOFBModeIDKey			"ID"
#define kIOFBModeDMKey			"DM"
#define kIOFBModeTMKey			"TM"
#define kIOFBModeAIDKey			"AID"
#define kIOFBModeDFKey			"DF"
#define kIOFBModePIKey			"PI"
#define kIOFBCurrentPixelClockKey	"IOFBCurrentPixelClock"
#define kIOFBCurrentPixelCountKey	"IOFBCurrentPixelCount"
#define kIOFBCurrentPixelCountRealKey	"IOFBCurrentPixelCountReal"
#define kIOFBDisplayPortConfigurationDataKey "dpcd-registers"

/* On an accelerator, and on a framebuffer pointing at one */
#define kIOAccelTypesKey		"IOAccelTypes"
#define kIOAccelIndexKey		"IOAccelIndex"
#define kIOAccelRevisionKey		"IOAccelRevision"
#define kIOAcceleratorClassName		"IOAccelerator"

/* Owners of a connection's display (IODisplayConnect, IODisplay). */
#define kIODisplayConnectClassName	"IODisplayConnect"

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOGRAPHICSTYPES_H */
