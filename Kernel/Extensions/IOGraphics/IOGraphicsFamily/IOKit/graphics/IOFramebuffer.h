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
 * IOFramebuffer.h: the base class of a display controller's driver.
 *
 * A driver (IOGOPFramebuffer, MinkarVirtioGPU, MinkarAMDFramebuffer)
 * describes its modes, pixels and memory by overriding the methods
 * below, then calls setupForCurrentConfig() and registerService().
 * IOFramebuffer does the rest: it publishes the framebuffer's properties,
 * creates an IODisplayConnect for each connection (IODisplay drivers
 * attach to them), serves the window server's connection, keeps the
 * cursor for IOHIDSystem, follows the display wrangler's power and lets
 * the kernel's console draw while no server has the framebuffer open.
 */

#ifndef _IOKIT_IOFRAMEBUFFER_H
#define _IOKIT_IOFRAMEBUFFER_H

#include <IOKit/IOService.h>
#include <IOKit/IODeviceMemory.h>
#include <IOKit/IOLocks.h>
#include <IOKit/graphics/IOGraphicsDevice.h>
#include <IOKit/graphics/IOFramebufferShared.h>

class IOFramebuffer;
class IODisplay;
class IOWorkLoop;
class IOCommandGate;
class IOInterruptEventSource;

/* A client's hook on a framebuffer's events (kIOFBNotify...). */
typedef IOReturn (*IOFramebufferNotificationHandler)(OSObject *self, void *ref,
    IOFramebuffer *framebuffer, IOIndex event, void *info);

/* An interrupt a driver delivers (registerForInterruptType). */
typedef void (*IOFBInterruptProc)(OSObject *target, void *ref);

/* deliverFramebufferNotification's info for a sleep or wake event. */
typedef struct IOFramebufferInformation {
	IOPhysicalAddress	baseAddress;
	UInt32			activeWidth;
	UInt32			activeHeight;
	IOByteCount		bytesPerRow;
	IOByteCount		bytesPerPlane;
	UInt32			bitsPerPixel;
	UInt32			pixelType;
	UInt32			flags;
	UInt32			reserved[4];
} IOFramebufferInformation;

/* Values of the power state a driver is put in (setPowerState). */
enum {
	kIOFBPowerStateOff	= 0,
	kIOFBPowerStateDim	= 1,
	kIOFBPowerStateOn	= 2,
	kIOFBPowerStateCount	= 3
};

struct IOFramebufferState;	/* IOFramebuffer.cpp's own */

class IOFramebuffer : public IOGraphicsDevice
{
	OSDeclareDefaultStructors(IOFramebuffer);

	friend class IOFramebufferUserClient;
	friend class IOFramebufferSharedUserClient;
	friend class IODisplayConnect;
	friend class IODisplay;
	friend class IOFramebufferInternal;	/* IOFramebuffer.cpp's helpers */

protected:
	struct IOFramebufferState *	fState;

public:
	/* ---- IOService ---------------------------------------------- */
	virtual bool init(OSDictionary *properties = NULL) APPLE_KEXT_OVERRIDE;
	virtual IOService *probe(IOService *provider, SInt32 *score) APPLE_KEXT_OVERRIDE;
	virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;
	virtual void free() APPLE_KEXT_OVERRIDE;
	virtual IOWorkLoop *getWorkLoop() const APPLE_KEXT_OVERRIDE;
	virtual IOReturn newUserClient(task_t owningTask, void *securityID, UInt32 type,
	    IOUserClient **handler) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setProperties(OSObject *properties) APPLE_KEXT_OVERRIDE;
	virtual IOReturn setPowerState(unsigned long powerStateOrdinal,
	    IOService *whatDevice) APPLE_KEXT_OVERRIDE;
	virtual IOReturn powerStateDidChangeTo(IOPMPowerFlags capabilities,
	    unsigned long stateNumber, IOService *whatDevice) APPLE_KEXT_OVERRIDE;
	virtual IOReturn message(UInt32 type, IOService *provider,
	    void *argument = NULL) APPLE_KEXT_OVERRIDE;

	/* ---- IOGraphicsDevice: the cursor, for IOHIDSystem ------------ */
	virtual void hideCursor(void) APPLE_KEXT_OVERRIDE;
	virtual void showCursor(IOGPoint *cursorLoc, int frame) APPLE_KEXT_OVERRIDE;
	virtual void moveCursor(IOGPoint *cursorLoc, int frame) APPLE_KEXT_OVERRIDE;
	virtual void getVBLTime(AbsoluteTime *time, AbsoluteTime *delta) APPLE_KEXT_OVERRIDE;
	virtual void getBoundingRect(IOGBounds **bounds) APPLE_KEXT_OVERRIDE;

	/* ---- Called by the driver ------------------------------------ */

	/* Reads the current mode and publishes the framebuffer: properties,
	 * connections, console. Called at start and after a mode change the
	 * driver makes on its own. */
	virtual IOReturn setupForCurrentConfig(void);

	/* The window server's connection opens and closes the framebuffer. */
	virtual IOReturn open(void);
	virtual void close(void);
	virtual bool isConsoleDevice(void);

	/* Tells the framebuffer's clients (IODisplay, ...) of an event. */
	virtual IOReturn deliverFramebufferNotification(IOIndex event, void *info = NULL);
	virtual IONotifier *addFramebufferNotification(IOFramebufferNotificationHandler handler,
	    OSObject *self, void *ref);

	/* A connection's display came or went (hot plug): the framebuffer
	 * probes its connections again. */
	virtual IOReturn connectChangeInterrupt(void);

	/* ---- Implemented by the driver: the controller --------------- */
	virtual IOReturn enableController(void);
	virtual IODeviceMemory *getVRAMRange(void);
	virtual IODeviceMemory *getApertureRange(IOPixelAperture aperture) = 0;
	virtual IOReturn setApertureEnable(IOPixelAperture aperture, IOOptionBits enable);

	/* ---- Implemented by the driver: modes and pixels ------------- */
	virtual const char *getPixelFormats(void) = 0;
	virtual IOItemCount getDisplayModeCount(void) = 0;
	virtual IOReturn getDisplayModes(IODisplayModeID *allDisplayModes) = 0;
	virtual IOReturn getInformationForDisplayMode(IODisplayModeID displayMode,
	    IODisplayModeInformation *info) = 0;
	virtual UInt64 getPixelFormatsForDisplayMode(IODisplayModeID displayMode,
	    IOIndex depth) = 0;
	virtual IOReturn getPixelInformation(IODisplayModeID displayMode, IOIndex depth,
	    IOPixelAperture aperture, IOPixelInformation *pixelInfo) = 0;
	virtual IOReturn getCurrentDisplayMode(IODisplayModeID *displayMode,
	    IOIndex *depth) = 0;
	virtual IOReturn setDisplayMode(IODisplayModeID displayMode, IOIndex depth);
	virtual IOReturn setStartupDisplayMode(IODisplayModeID displayMode, IOIndex depth);
	virtual IOReturn getStartupDisplayMode(IODisplayModeID *displayMode, IOIndex *depth);
	virtual IOReturn getTimingInfoForDisplayMode(IODisplayModeID displayMode,
	    IOTimingInformation *info);
	virtual IOReturn validateDetailedTiming(void *description, IOByteCount descripSize);
	virtual IOReturn setDetailedTimings(OSArray *array);

	/* ---- Implemented by the driver: colour ----------------------- */
	virtual IOReturn setCLUTWithEntries(IOColorEntry *colors, UInt32 index,
	    UInt32 numEntries, IOOptionBits options);
	virtual IOReturn setGammaTable(UInt32 channelCount, UInt32 dataCount,
	    UInt32 dataWidth, void *data);

	/* ---- Implemented by the driver: attributes ------------------- */
	virtual IOReturn setAttribute(IOSelect attribute, uintptr_t value);
	virtual IOReturn getAttribute(IOSelect attribute, uintptr_t *value);

	/* ---- Implemented by the driver: connections and DDC ---------- */
	virtual IOItemCount getConnectionCount(void);
	virtual IOReturn setAttributeForConnection(IOIndex connectIndex,
	    IOSelect attribute, uintptr_t value);
	virtual IOReturn getAttributeForConnection(IOIndex connectIndex,
	    IOSelect attribute, uintptr_t *value);
	virtual bool convertCursorImage(void *cursorImage,
	    IOHardwareCursorDescriptor *description, IOHardwareCursorInfo *cursor);
	virtual IOReturn getAppleSense(IOIndex connectIndex, UInt32 *senseType,
	    UInt32 *primary, UInt32 *extended, UInt32 *displayType);
	virtual IOReturn connectFlags(IOIndex connectIndex, IODisplayModeID displayMode,
	    IOOptionBits *flags);
	virtual void setDDCClock(IOIndex connectIndex, UInt32 value);
	virtual void setDDCData(IOIndex connectIndex, UInt32 value);
	virtual bool readDDCClock(IOIndex connectIndex);
	virtual bool readDDCData(IOIndex connectIndex);
	virtual IOReturn enableDDCRaster(bool enable);
	virtual bool hasDDCConnect(IOIndex connectIndex);
	virtual IOReturn getDDCBlock(IOIndex connectIndex, UInt32 blockNumber,
	    IOSelect blockType, IOOptionBits options, UInt8 *data, IOByteCount *length);

	/* ---- Implemented by the driver: interrupts ------------------- */
	virtual IOReturn registerForInterruptType(IOSelect interruptType,
	    IOFBInterruptProc proc, OSObject *target, void *ref, void **interruptRef);
	virtual IOReturn unregisterInterrupt(void *interruptRef);
	virtual IOReturn setInterruptState(void *interruptRef, UInt32 state);
	virtual IOReturn getNotificationSemaphore(IOSelect interruptType, semaphore_t *semaphore);

	/* ---- Implemented by the driver: a hardware cursor ------------ */
	virtual IOReturn setCursorImage(void *cursorImage);
	virtual IOReturn setCursorState(SInt32 x, SInt32 y, bool visible);
	virtual void flushCursor(void);

	/* ---- Reserved for later additions ---------------------------- */
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 0);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 1);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 2);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 3);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 4);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 5);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 6);
	OSMetaClassDeclareReservedUnused(IOFramebuffer, 7);
};

#endif /* ! _IOKIT_IOFRAMEBUFFER_H */
