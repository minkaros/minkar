/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Carbon Event Manager, in the process: event targets (the
 * dispatcher's and the application's), handlers installed on them for
 * classes and kinds of events, events with typed parameters, and hot
 * keys.
 *
 * Written in a clean room on 17 Dec 2026 (group carbon-events-abtypes)
 * from the public Carbon Event Manager Reference: the names, the
 * signatures, the members of EventTypeSpec and EventHotKeyID in their
 * order, and the values below, each cited where it is written. The
 * session wrote them from its knowledge of that reference, without
 * network access to fetch it; each value is to be checked by the audit.
 * kEventParamDirectObject is also the tree's keyDirectObject (AE's
 * AEDataModel.h).
 */

#ifndef __CARBONEVENTS__
#define __CARBONEVENTS__

#include <MacTypes.h>
#include <CoreFoundation/CoreFoundation.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Result codes (Carbon Event Manager Reference, "Result Codes"). */
enum {
    eventParameterNotFoundErr = -9870,
    eventNotHandledErr = -9874,
    eventLoopTimedOutErr = -9875,
    eventHotKeyExistsErr = -9878
};

typedef struct OpaqueEventRef *EventRef;
typedef struct OpaqueEventTargetRef *EventTargetRef;
typedef struct OpaqueEventHandlerRef *EventHandlerRef;
typedef struct OpaqueEventHandlerCallRef *EventHandlerCallRef;
typedef struct OpaqueEventHotKeyRef *EventHotKeyRef;

/* Seconds (Carbon Event Manager Reference, "EventTime"). */
typedef double EventTime;
typedef OSType EventParamName;
typedef OSType EventParamType;
typedef UInt32 EventAttributes;

/* Event attributes (Carbon Event Manager Reference, "Event Attributes"). */
enum {
    kEventAttributeNone = 0,
    kEventAttributeUserEvent = (1 << 0)
};

/* An event's class and kind (Carbon Event Manager Reference,
   "EventTypeSpec"). */
typedef struct EventTypeSpec {
    OSType eventClass;
    UInt32 eventKind;
} EventTypeSpec;

typedef OSStatus (*EventHandlerProcPtr)(EventHandlerCallRef inHandlerCallRef, EventRef inEvent, void *inUserData);
typedef EventHandlerProcPtr EventHandlerUPP;

/* Universal procedure pointers are the procedures themselves. */
static inline EventHandlerUPP NewEventHandlerUPP(EventHandlerProcPtr userRoutine) { return userRoutine; }
static inline void DisposeEventHandlerUPP(EventHandlerUPP userUPP) { (void)userUPP; }
static inline OSStatus InvokeEventHandlerUPP(EventHandlerCallRef inHandlerCallRef, EventRef inEvent,
    void *inUserData, EventHandlerUPP userUPP) {
    return userUPP(inHandlerCallRef, inEvent, inUserData);
}

/* Keyboard events (Carbon Event Manager Reference, "Event Class
   Constants" and "Keyboard Event Constants"). */
enum {
    kEventClassKeyboard = 'keyb'
};
enum {
    kEventHotKeyPressed = 5,
    kEventHotKeyReleased = 6
};

/* Parameters and their types (Carbon Event Manager Reference, "Event
   Parameter Constants" and "Event Parameter Types"). */
enum {
    kEventParamDirectObject = '----'
};
enum {
    typeEventHotKeyID = 'hkid'
};

/* A hot key's identity, given back in its events' direct object
   (Carbon Event Manager Reference, "EventHotKeyID"). */
typedef struct EventHotKeyID {
    OSType signature;
    UInt32 id;
} EventHotKeyID;

/* RegisterEventHotKey's options (Carbon Event Manager Reference, "Hot
   Key Options"). */
enum {
    kEventHotKeyNoOptions = 0,
    kEventHotKeyExclusive = (1 << 0)
};

/* Events. */
OSStatus CreateEvent(CFAllocatorRef inAllocator, OSType inClassID, UInt32 inKind, EventTime inWhen,
    EventAttributes inAttributes, EventRef *outEvent);
EventRef RetainEvent(EventRef inEvent);
void ReleaseEvent(EventRef inEvent);
OSType GetEventClass(EventRef inEvent);
UInt32 GetEventKind(EventRef inEvent);
EventTime GetEventTime(EventRef inEvent);
OSStatus SetEventParameter(EventRef inEvent, EventParamName inName, EventParamType inType, ByteCount inSize,
    const void *inDataPtr);
OSStatus GetEventParameter(EventRef inEvent, EventParamName inName, EventParamType inDesiredType,
    EventParamType *outActualType, ByteCount inBufferSize, ByteCount *outActualSize, void *outData);

/* Targets and handlers. */
EventTargetRef GetApplicationEventTarget(void);
EventTargetRef GetEventDispatcherTarget(void);
OSStatus InstallEventHandler(EventTargetRef inTarget, EventHandlerUPP inHandler, ItemCount inNumTypes,
    const EventTypeSpec *inList, void *inUserData, EventHandlerRef *outRef);
OSStatus RemoveEventHandler(EventHandlerRef inHandlerRef);
OSStatus CallNextEventHandler(EventHandlerCallRef inCallRef, EventRef inEvent);
OSStatus SendEventToEventTarget(EventRef inEvent, EventTargetRef inTarget);

/* Event timeouts, in seconds (Carbon Event Manager Reference, "Event
   Time Constants"). */
#define kEventDurationForever	((EventTime)-1.0)
#define kEventDurationNoWait	((EventTime)0.0)

/* Minkar queues no Carbon events (AppKit delivers them): ReceiveNextEvent
   runs the current run loop's sources until the timeout and then gives
   eventLoopTimedOutErr. */
OSStatus AEProcessEvent(EventRef inEvent);
OSStatus ReceiveNextEvent(ItemCount inNumTypes, const EventTypeSpec *inList, EventTime inTimeout, Boolean inPullEvent,
                          EventRef *outEvent);

#define InstallApplicationEventHandler(handler, numTypes, list, userData, outHandlerRef) \
    InstallEventHandler(GetApplicationEventTarget(), (handler), (numTypes), (list), (userData), (outHandlerRef))

/* Hot keys: a key code (kVK_*) and Carbon modifiers (cmdKey, shiftKey,
   optionKey, controlKey). When the key is pressed the target is sent
   kEventHotKeyPressed, and kEventHotKeyReleased when it is let go, each
   with the hot key's EventHotKeyID as its direct object. */
OSStatus RegisterEventHotKey(UInt32 inHotKeyCode, UInt32 inHotKeyModifiers, EventHotKeyID inHotKeyID,
    EventTargetRef inTarget, OptionBits inOptions, EventHotKeyRef *outRef);
OSStatus UnregisterEventHotKey(EventHotKeyRef inHotKey);

#ifdef __cplusplus
}
#endif

#endif /* __CARBONEVENTS__ */
