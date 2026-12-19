/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Carbon Event Manager in the process, as the Carbon Event Manager
 * Reference describes it (clean room, 17 Dec 2026; see CarbonEvents.h):
 *
 * - Two targets: the application's, and the dispatcher's, whose events go
 *   on to the application's when no handler of its own takes them (the
 *   reference: the dispatcher sends the events it gets to the target they
 *   belong to, the application's when there is no other).
 * - Handlers are kept per target, the last installed first. An event
 *   sent to a target goes to the handlers that asked for its class and
 *   kind, in that order, until one returns something other than
 *   eventNotHandledErr; then to the parent target's. A handler may call
 *   CallNextEventHandler to have the rest of the chain run first.
 * - Parameters are typed: GetEventParameter gives the parameter's own
 *   data for its own type or typeWildCard, and asks Apple event coercion
 *   (CoreServices' AECoercePtr) for another type; its error is returned
 *   when there is none.
 * - Hot keys are kept in the process and registered with the window
 *   server (SkyLight's SLSRegisterAppHotKey), once for each key and
 *   modifiers the process has, so that the key reaches this process
 *   whichever application is in front, and not the front one. The server
 *   sends the key back; AppKit gives it to _CarbonHandleHotKey
 *   (CarbonEventsPrivate.h), and the events are sent on the main run
 *   loop. A key and modifiers another application has registered are
 *   refused with eventHotKeyExistsErr; without a window server (a text
 *   console) the hot key is kept in the process only, and never fires.
 *
 * GetEventParameter with a buffer shorter than the parameter: the
 * reference gives no result code for it. It copies what fits, gives the
 * parameter's whole size in outActualSize and returns noErr, as the Apple
 * Event Manager Reference documents AEGetParamPtr doing with its
 * maximumSize and actualSize (the same pair of arguments); it never
 * writes past the buffer.
 *
 * Handler and hot key references that are not (or no longer) installed
 * are refused with paramErr, not followed: Minkar may be stricter than
 * the reference, never less safe.
 */

#include <Carbon/CarbonEvents.h>
#include <Carbon/HIToolbox.h>
#include <CoreServices/CoreServices.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include "CarbonEventsPrivate.h"
#include <SkyLight/SkyLight.h>

/* ---- Events ---- */

typedef struct {
    EventParamName name;
    EventParamType type;
    ByteCount size;
    void *data;
} Parameter;

struct OpaqueEventRef {
    _Atomic long refs;
    OSType eventClass;
    UInt32 kind;
    EventTime when;
    EventAttributes attributes;
    Parameter *params;
    size_t count, capacity;
};

OSStatus CreateEvent(CFAllocatorRef inAllocator, OSType inClassID, UInt32 inKind, EventTime inWhen,
                     EventAttributes inAttributes, EventRef *outEvent) {
    (void)inAllocator;
    if (outEvent == NULL)
        return paramErr;
    EventRef e = calloc(1, sizeof(*e));
    *outEvent = e;
    if (e == NULL)
        return memFullErr;
    e->refs = 1;
    e->eventClass = inClassID;
    e->kind = inKind;
    e->when = inWhen;
    e->attributes = inAttributes;
    return noErr;
}

EventRef RetainEvent(EventRef inEvent) {
    if (inEvent != NULL)
        atomic_fetch_add(&inEvent->refs, 1);
    return inEvent;
}

void ReleaseEvent(EventRef inEvent) {
    if (inEvent == NULL || atomic_fetch_sub(&inEvent->refs, 1) != 1)
        return;
    for (size_t i = 0; i < inEvent->count; i++)
        free(inEvent->params[i].data);
    free(inEvent->params);
    free(inEvent);
}

OSType GetEventClass(EventRef inEvent) { return inEvent != NULL ? inEvent->eventClass : 0; }
UInt32 GetEventKind(EventRef inEvent) { return inEvent != NULL ? inEvent->kind : 0; }
EventTime GetEventTime(EventRef inEvent) { return inEvent != NULL ? inEvent->when : 0; }

static Parameter *findParameter(EventRef e, EventParamName name) {
    for (size_t i = 0; i < e->count; i++)
        if (e->params[i].name == name)
            return &e->params[i];
    return NULL;
}

OSStatus SetEventParameter(EventRef inEvent, EventParamName inName, EventParamType inType, ByteCount inSize,
                           const void *inDataPtr) {
    if (inEvent == NULL || (inSize > 0 && inDataPtr == NULL))
        return paramErr;
    void *copy = malloc(inSize > 0 ? inSize : 1);
    if (copy == NULL)
        return memFullErr;
    if (inSize > 0)
        memcpy(copy, inDataPtr, inSize);
    Parameter *p = findParameter(inEvent, inName);
    if (p == NULL) {
        if (inEvent->count == inEvent->capacity) {
            size_t capacity = inEvent->capacity ? inEvent->capacity * 2 : 4;
            Parameter *grown = realloc(inEvent->params, capacity * sizeof(Parameter));
            if (grown == NULL) {
                free(copy);
                return memFullErr;
            }
            inEvent->params = grown;
            inEvent->capacity = capacity;
        }
        p = &inEvent->params[inEvent->count++];
        p->name = inName;
    } else
        free(p->data);
    p->type = inType;
    p->size = inSize;
    p->data = copy;
    return noErr;
}

OSStatus GetEventParameter(EventRef inEvent, EventParamName inName, EventParamType inDesiredType,
                           EventParamType *outActualType, ByteCount inBufferSize, ByteCount *outActualSize,
                           void *outData) {
    if (inEvent == NULL)
        return paramErr;
    Parameter *p = findParameter(inEvent, inName);
    if (p == NULL)
        return eventParameterNotFoundErr;

    const void *bytes = p->data;
    ByteCount size = p->size;
    EventParamType type = p->type;
    AEDesc coerced = { typeNull, NULL };
    void *converted = NULL;
    if (inDesiredType != typeWildCard && inDesiredType != p->type) {
        OSErr err = AECoercePtr(p->type, p->data, (Size)p->size, inDesiredType, &coerced);
        if (err != noErr)
            return err;
        Size n = AEGetDescDataSize(&coerced);
        converted = malloc(n > 0 ? (size_t)n : 1);
        if (converted == NULL) {
            AEDisposeDesc(&coerced);
            return memFullErr;
        }
        if (n > 0)
            AEGetDescData(&coerced, converted, n);
        AEDisposeDesc(&coerced);
        bytes = converted;
        size = (ByteCount)(n > 0 ? n : 0);
        type = inDesiredType;
    }
    if (outActualType != NULL)
        *outActualType = type;
    if (outActualSize != NULL)
        *outActualSize = size;
    if (outData != NULL && size > 0)
        memcpy(outData, bytes, size < inBufferSize ? size : inBufferSize);
    free(converted);
    return noErr;
}

/* ---- Targets and handlers ---- */

struct OpaqueEventHandlerRef {
    EventTargetRef target;
    EventHandlerUPP proc;
    void *userData;
    EventTypeSpec *types;
    ItemCount count;
    long refs;      /* the target's list, and each dispatch running it */
    Boolean removed;
    struct OpaqueEventHandlerRef *next;
};

struct OpaqueEventTargetRef {
    struct OpaqueEventTargetRef *parent;
    EventHandlerRef handlers;   /* the last installed first */
};

static struct OpaqueEventTargetRef applicationTarget = { NULL, NULL };
static struct OpaqueEventTargetRef dispatcherTarget = { &applicationTarget, NULL };
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

EventTargetRef GetApplicationEventTarget(void) { return &applicationTarget; }
EventTargetRef GetEventDispatcherTarget(void) { return &dispatcherTarget; }

static Boolean validTarget(EventTargetRef t) { return t == &applicationTarget || t == &dispatcherTarget; }

/* Under the lock. */
static void releaseHandler(EventHandlerRef h) {
    if (--h->refs > 0)
        return;
    free(h->types);
    free(h);
}

OSStatus InstallEventHandler(EventTargetRef inTarget, EventHandlerUPP inHandler, ItemCount inNumTypes,
                             const EventTypeSpec *inList, void *inUserData, EventHandlerRef *outRef) {
    if (outRef != NULL)
        *outRef = NULL;
    if (!validTarget(inTarget) || inHandler == NULL || (inNumTypes > 0 && inList == NULL))
        return paramErr;
    EventHandlerRef h = calloc(1, sizeof(*h));
    EventTypeSpec *types = inNumTypes > 0 ? malloc(inNumTypes * sizeof(EventTypeSpec)) : NULL;
    if (h == NULL || (inNumTypes > 0 && types == NULL)) {
        free(h);
        free(types);
        return memFullErr;
    }
    if (inNumTypes > 0)
        memcpy(types, inList, inNumTypes * sizeof(EventTypeSpec));
    h->target = inTarget;
    h->proc = inHandler;
    h->userData = inUserData;
    h->types = types;
    h->count = inNumTypes;
    h->refs = 1;
    pthread_mutex_lock(&lock);
    h->next = inTarget->handlers;
    inTarget->handlers = h;
    pthread_mutex_unlock(&lock);
    if (outRef != NULL)
        *outRef = h;
    return noErr;
}

OSStatus RemoveEventHandler(EventHandlerRef inHandlerRef) {
    struct OpaqueEventTargetRef *targets[] = { &dispatcherTarget, &applicationTarget };

    if (inHandlerRef == NULL)
        return paramErr;
    pthread_mutex_lock(&lock);
    for (size_t t = 0; t < sizeof(targets) / sizeof(targets[0]); t++) {
        for (EventHandlerRef *link = &targets[t]->handlers; *link != NULL; link = &(*link)->next) {
            if (*link != inHandlerRef)
                continue;
            *link = inHandlerRef->next;
            inHandlerRef->removed = true;
            inHandlerRef->next = NULL;
            releaseHandler(inHandlerRef);
            pthread_mutex_unlock(&lock);
            return noErr;
        }
    }
    pthread_mutex_unlock(&lock);
    return paramErr;
}

static Boolean wants(EventHandlerRef h, OSType eventClass, UInt32 kind) {
    for (ItemCount i = 0; i < h->count; i++)
        if (h->types[i].eventClass == eventClass && h->types[i].eventKind == kind)
            return true;
    return false;
}

/* The handlers an event sent to a target meets, in order: the target's,
   then its parent's. */
struct OpaqueEventHandlerCallRef {
    EventHandlerRef *chain;
    size_t count;
    size_t next;
};

static OSStatus runChain(EventHandlerCallRef call, EventRef event) {
    while (call->next < call->count) {
        EventHandlerRef h = call->chain[call->next++];
        pthread_mutex_lock(&lock);
        Boolean removed = h->removed;
        pthread_mutex_unlock(&lock);
        if (removed)
            continue;
        OSStatus result = h->proc(call, event, h->userData);
        if (result != eventNotHandledErr)
            return result;
    }
    return eventNotHandledErr;
}

OSStatus CallNextEventHandler(EventHandlerCallRef inCallRef, EventRef inEvent) {
    if (inCallRef == NULL || inEvent == NULL)
        return paramErr;
    return runChain(inCallRef, inEvent);
}

OSStatus SendEventToEventTarget(EventRef inEvent, EventTargetRef inTarget) {
    struct OpaqueEventHandlerCallRef call = { NULL, 0, 0 };
    size_t capacity = 0;
    OSStatus result;

    if (inEvent == NULL || !validTarget(inTarget))
        return paramErr;
    pthread_mutex_lock(&lock);
    for (EventTargetRef t = inTarget; t != NULL; t = t->parent)
        for (EventHandlerRef h = t->handlers; h != NULL; h = h->next)
            if (wants(h, inEvent->eventClass, inEvent->kind))
                capacity++;
    if (capacity > 0)
        call.chain = malloc(capacity * sizeof(EventHandlerRef));
    if (capacity > 0 && call.chain == NULL) {
        pthread_mutex_unlock(&lock);
        return memFullErr;
    }
    for (EventTargetRef t = inTarget; t != NULL; t = t->parent)
        for (EventHandlerRef h = t->handlers; h != NULL; h = h->next)
            if (wants(h, inEvent->eventClass, inEvent->kind)) {
                h->refs++;
                call.chain[call.count++] = h;
            }
    pthread_mutex_unlock(&lock);

    result = runChain(&call, inEvent);

    pthread_mutex_lock(&lock);
    for (size_t i = 0; i < call.count; i++)
        releaseHandler(call.chain[i]);
    pthread_mutex_unlock(&lock);
    free(call.chain);
    return result;
}

/* ---- Hot keys ---- */

#define kHotKeyModifiers (cmdKey | shiftKey | optionKey | controlKey)

struct OpaqueEventHotKeyRef {
    UInt32 keyCode;
    UInt32 modifiers;
    EventHotKeyID hotKeyID;
    EventTargetRef target;
    OptionBits options;
    Boolean down;
    /* The window server's identifier for its key and modifiers, shared by
       the process's hot keys that have them; 0 when the server has none. */
    uint32_t serverID;
    struct OpaqueEventHotKeyRef *next;
};

static EventHotKeyRef hotKeys;   /* under the lock */
static uint32_t lastServerID;    /* under the lock */

/* Carbon's modifiers as the server's (NSEventModifierFlags: Shift 1 << 17,
   Control 1 << 18, Option 1 << 19, Command 1 << 20, SkyLight.h's hotkeys). */
static uint32_t serverModifiers(UInt32 modifiers) {
    uint32_t flags = 0;

    if (modifiers & shiftKey)
        flags |= 1u << 17;
    if (modifiers & controlKey)
        flags |= 1u << 18;
    if (modifiers & optionKey)
        flags |= 1u << 19;
    if (modifiers & cmdKey)
        flags |= 1u << 20;
    return flags;
}

/* The server's identifier another hot key of the process already has for
   this key and modifiers, or 0 (under the lock). */
static uint32_t sharedServerID(UInt32 keyCode, UInt32 modifiers, EventHotKeyRef except) {
    for (EventHotKeyRef o = hotKeys; o != NULL; o = o->next)
        if (o != except && o->keyCode == keyCode && o->modifiers == modifiers && o->serverID != 0)
            return o->serverID;
    return 0;
}

/* The right-hand modifier keys count as the left-hand ones. */
static UInt32 hotKeyModifiers(UInt32 modifiers) {
    if (modifiers & rightShiftKey)
        modifiers |= shiftKey;
    if (modifiers & rightOptionKey)
        modifiers |= optionKey;
    if (modifiers & rightControlKey)
        modifiers |= controlKey;
    return modifiers & kHotKeyModifiers;
}

OSStatus RegisterEventHotKey(UInt32 inHotKeyCode, UInt32 inHotKeyModifiers, EventHotKeyID inHotKeyID,
                             EventTargetRef inTarget, OptionBits inOptions, EventHotKeyRef *outRef) {
    UInt32 modifiers = hotKeyModifiers(inHotKeyModifiers);

    if (outRef != NULL)
        *outRef = NULL;
    if (!validTarget(inTarget))
        return paramErr;
    EventHotKeyRef k = calloc(1, sizeof(*k));
    if (k == NULL)
        return memFullErr;
    k->keyCode = inHotKeyCode;
    k->modifiers = modifiers;
    k->hotKeyID = inHotKeyID;
    k->target = inTarget;
    k->options = inOptions;

    pthread_mutex_lock(&lock);
    /* kEventHotKeyExclusive: the key is this hot key's alone, and is not
       taken when another hot key of the process has it; between processes
       the window server gives a key and modifiers to one only. */
    for (EventHotKeyRef o = hotKeys; o != NULL; o = o->next) {
        if (o->keyCode == inHotKeyCode && o->modifiers == modifiers &&
            ((inOptions & kEventHotKeyExclusive) || (o->options & kEventHotKeyExclusive))) {
            pthread_mutex_unlock(&lock);
            free(k);
            return eventHotKeyExistsErr;
        }
    }
    k->serverID = sharedServerID(inHotKeyCode, modifiers, NULL);
    if (k->serverID == 0) {
        uint32_t id = ++lastServerID;
        if (id == 0)
            id = ++lastServerID;
        int r = inHotKeyCode > 0xFFFF ? kSLSErrorIllegalArgument :
            SLSRegisterAppHotKey((uint16_t)inHotKeyCode, serverModifiers(modifiers), id);
        if (r == kSLSErrorSuccess)
            k->serverID = id;
        else if (r != kSLSErrorFailure) {
            /* kSLSErrorFailure: no window server, the hot key stays in
               the process. Another application's key, or one the server
               does not take, is refused. */
            pthread_mutex_unlock(&lock);
            free(k);
            return r == kSLSErrorCannotComplete ? eventHotKeyExistsErr : paramErr;
        }
    }
    k->next = hotKeys;
    hotKeys = k;
    pthread_mutex_unlock(&lock);
    if (outRef != NULL)
        *outRef = k;
    return noErr;
}

OSStatus UnregisterEventHotKey(EventHotKeyRef inHotKey) {
    if (inHotKey == NULL)
        return paramErr;
    pthread_mutex_lock(&lock);
    for (EventHotKeyRef *link = &hotKeys; *link != NULL; link = &(*link)->next) {
        if (*link != inHotKey)
            continue;
        *link = inHotKey->next;
        /* The last of the process's hot keys with that key and modifiers:
           the server forgets it. */
        if (inHotKey->serverID != 0 &&
            sharedServerID(inHotKey->keyCode, inHotKey->modifiers, inHotKey) == 0)
            SLSUnregisterAppHotKey(inHotKey->serverID);
        pthread_mutex_unlock(&lock);
        free(inHotKey);
        return noErr;
    }
    pthread_mutex_unlock(&lock);
    return paramErr;
}

/* The hot key's event, sent to its target on the main run loop. */
static void sendHotKeyEvent(EventTargetRef target, EventHotKeyID hotKeyID, Boolean pressed) {
    CFRunLoopRef main = CFRunLoopGetMain();

    CFRunLoopPerformBlock(main, kCFRunLoopCommonModes, ^{
        EventRef event = NULL;
        if (CreateEvent(NULL, kEventClassKeyboard, pressed ? kEventHotKeyPressed : kEventHotKeyReleased,
                        CFAbsoluteTimeGetCurrent(), kEventAttributeNone, &event) != noErr)
            return;
        if (SetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, sizeof(hotKeyID), &hotKeyID) == noErr)
            SendEventToEventTarget(event, target);
        ReleaseEvent(event);
    });
    CFRunLoopWakeUp(main);
}

Boolean _CarbonHandleHotKey(UInt32 inKeyCode, UInt32 inModifiers, Boolean inPressed) {
    UInt32 modifiers = hotKeyModifiers(inModifiers);
    struct { EventTargetRef target; EventHotKeyID hotKeyID; } found[16];
    size_t count = 0;
    Boolean taken = false;

    pthread_mutex_lock(&lock);
    for (EventHotKeyRef k = hotKeys; k != NULL; k = k->next) {
        if (k->keyCode != inKeyCode)
            continue;
        /* Down: the key with exactly its modifiers. Up: the hot key whose
           down it was, whatever is held now (the modifiers may be let go
           first). */
        if (inPressed ? (k->modifiers != modifiers) : !k->down)
            continue;
        k->down = inPressed;
        taken = true;
        if (count < sizeof(found) / sizeof(found[0])) {
            found[count].target = k->target;
            found[count].hotKeyID = k->hotKeyID;
            count++;
        }
    }
    pthread_mutex_unlock(&lock);
    for (size_t i = 0; i < count; i++)
        sendHotKeyEvent(found[i].target, found[i].hotKeyID, inPressed);
    return taken;
}

/* -- Receiving events -- */

OSStatus ReceiveNextEvent(ItemCount inNumTypes, const EventTypeSpec *inList, EventTime inTimeout, Boolean inPullEvent,
                          EventRef *outEvent) {
    (void)inNumTypes; (void)inList; (void)inPullEvent;
    if (outEvent != NULL)
        *outEvent = NULL;
    if (inTimeout <= kEventDurationNoWait && inTimeout != kEventDurationForever) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0, true);
        return eventLoopTimedOutErr;
    }
    CFAbsoluteTime deadline = CFAbsoluteTimeGetCurrent() + inTimeout;
    for (;;) {
        CFTimeInterval left = inTimeout == kEventDurationForever ? 1.0e10 : deadline - CFAbsoluteTimeGetCurrent();
        if (left <= 0)
            break;
        if (CFRunLoopRunInMode(kCFRunLoopDefaultMode, left, true) == kCFRunLoopRunFinished)
            break;
    }
    return eventLoopTimedOutErr;
}

/*
 * An Apple event that came as a Carbon event. Minkar's Apple events come
 * through AppKit and CoreServices' handlers, never in a Carbon event, so
 * there is none to take out of one: a noisy stub, errAEEventNotHandled
 * (AEDataModel.h).
 */
#include <minkar/stub.h>
#include <CoreServices/CoreServices.h>

OSStatus AEProcessEvent(EventRef inEvent) {
    if (inEvent == NULL)
        return paramErr;
    MINKAR_STUB();
    return errAEEventNotHandled;
}
