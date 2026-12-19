/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The C pasteboard API (Pasteboard.h). A PasteboardRef names an
 * NSPasteboard and keeps the change count it last saw; AppKit is reached
 * through the Objective-C runtime, as it loads after this framework.
 *
 * The paste location: a drop target that takes a drag's promised files
 * says where it wants them with PasteboardSetPasteLocation; the source
 * reads it with PasteboardCopyPasteLocation and writes the files there
 * (Firefox does so when an image or a link is dragged to a folder). It
 * travels on the drag pasteboard as a type of Minkar's own.
 *
 * Items and flavors: a pasteboard in the server holds one item, its data
 * by type (CoreServices/pboard), so the C API sees one item, whose
 * flavors are the pasteboard's types. The writer clears the pasteboard
 * (PasteboardClear), which makes it the owner, and puts flavors on its
 * item; another process sees that item as identifier 1. A second item
 * cannot be kept: putting a flavor on another item is a noisy stub and
 * fails with badPasteboardItemErr. A flavor given as
 * kPasteboardPromisedData is promised through NSPasteboard
 * (addTypes:owner:): when it is read, here or in another process, an
 * owner object of this file calls the promise keeper, which puts the
 * data. Flags are kept for the owner's own flavors; a reader of another
 * process sees none.
 */

#include "Pasteboard.h"
#include <CoreServices/MacErrors.h>
#include <CoreFoundation/CFRuntime.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdlib.h>
#include <minkar/stub.h>

/* objc4's autorelease pools, for what NSPasteboard autoreleases. */
extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *pool);

#define kPasteLocationType CFSTR("org.minkar.pasteboard.paste-location")

struct OpaquePasteboardRef {
    CFRuntimeBase base;
    CFStringRef name;           /* the NSPasteboard's */
    long changeCount;           /* as last synchronized; -1 never */
    long ownerCount;            /* the change count of its PasteboardClear; -1 none */
    PasteboardItemID item;      /* the item it put flavors on, or NULL */
    CFMutableDictionaryRef flags;   /* the owner's flavors -> their flags */
    CFMutableSetRef promised;   /* flavors promised and not put yet */
    PasteboardPromiseKeeperProcPtr keeper;
    void *keeperContext;
    id promiseOwner;            /* NSPasteboard's owner for the promises */
    struct OpaquePasteboardRef *nextPromising;  /* sPromising's list */
};

/* The pasteboards with promises, for kPasteboardResolveAllPromises. */
static pthread_mutex_t sPromisingLock = PTHREAD_MUTEX_INITIALIZER;
static struct OpaquePasteboardRef *sPromising;

static void unlistPromising(struct OpaquePasteboardRef *p) {
    pthread_mutex_lock(&sPromisingLock);
    for (struct OpaquePasteboardRef **at = &sPromising; *at != NULL; at = &(*at)->nextPromising)
        if (*at == p) {
            *at = p->nextPromising;
            break;
        }
    p->nextPromising = NULL;
    pthread_mutex_unlock(&sPromisingLock);
}

static void listPromising(struct OpaquePasteboardRef *p) {
    unlistPromising(p);
    pthread_mutex_lock(&sPromisingLock);
    p->nextPromising = sPromising;
    sPromising = p;
    pthread_mutex_unlock(&sPromisingLock);
}

static const char kOwnerRefKey = 0;     /* the owner object's PasteboardRef */

static CFTypeID sPasteboardTypeID;
static pthread_once_t sPasteboardOnce = PTHREAD_ONCE_INIT;

static void pasteboardFinalize(CFTypeRef cf) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)cf;
    unlistPromising(p);
    if (p->promiseOwner != nil) {
        /* NSPasteboard may keep the owner: it must not call back here. */
        objc_setAssociatedObject(p->promiseOwner, &kOwnerRefKey, nil, OBJC_ASSOCIATION_ASSIGN);
        ((void (*)(id, SEL))objc_msgSend)(p->promiseOwner, sel_registerName("release"));
    }
    if (p->flags != NULL)
        CFRelease(p->flags);
    if (p->promised != NULL)
        CFRelease(p->promised);
    if (p->name != NULL)
        CFRelease(p->name);
}

static void registerPasteboard(void) {
    static CFRuntimeClass cls = { 0, "Pasteboard", NULL, NULL, pasteboardFinalize, NULL, NULL, NULL, NULL };
    sPasteboardTypeID = _CFRuntimeRegisterClass(&cls);
}

CFTypeID PasteboardGetTypeID(void) {
    pthread_once(&sPasteboardOnce, registerPasteboard);
    return sPasteboardTypeID;
}

/* AppKit's name for one of the C API's well-known pasteboards. */
static CFStringRef appKitName(CFStringRef name) {
    const char *symbol = NULL;
    if (CFEqual(name, kPasteboardClipboard))
        symbol = "NSPasteboardNameGeneral";
    else if (CFEqual(name, kPasteboardFind))
        symbol = "NSPasteboardNameFind";
    if (symbol != NULL) {
        CFStringRef *constant = dlsym(RTLD_DEFAULT, symbol);
        if (constant != NULL && *constant != NULL)
            return *constant;
    }
    return name;
}

static long boardChangeCount(id board) {
    return ((long (*)(id, SEL))objc_msgSend)(board, sel_registerName("changeCount"));
}

static id nsPasteboard(struct OpaquePasteboardRef *p);

/* Whether this PasteboardRef cleared the pasteboard last. */
static Boolean isOwner(struct OpaquePasteboardRef *p, id board) {
    return p->ownerCount >= 0 && boardChangeCount(board) == p->ownerCount;
}

static id nsPasteboard(struct OpaquePasteboardRef *p) {
    Class cls = objc_getClass("NSPasteboard");
    if (cls == Nil || p == NULL)
        return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)((id)cls, sel_registerName("pasteboardWithName:"), (id)p->name);
}

OSStatus PasteboardCreate(CFStringRef inName, PasteboardRef *outPasteboard) {
    struct OpaquePasteboardRef *p;
    if (outPasteboard == NULL)
        return paramErr;
    *outPasteboard = NULL;
    p = (struct OpaquePasteboardRef *)_CFRuntimeCreateInstance(NULL, PasteboardGetTypeID(),
        sizeof(*p) - sizeof(CFRuntimeBase), NULL);
    if (p == NULL)
        return memFullErr;
    if (inName != NULL)
        p->name = CFRetain(appKitName(inName));
    else {
        /* A new pasteboard of its own. */
        CFUUIDRef uuid = CFUUIDCreate(NULL);
        CFStringRef text = CFUUIDCreateString(NULL, uuid);
        p->name = CFStringCreateWithFormat(NULL, NULL, CFSTR("org.minkar.pasteboard.unique.%@"), text);
        CFRelease(text);
        CFRelease(uuid);
    }
    p->changeCount = -1;
    p->ownerCount = -1;
    p->flags = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    p->promised = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
    *outPasteboard = p;
    return noErr;
}

PasteboardSyncFlags PasteboardSynchronize(PasteboardRef inPasteboard) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = nsPasteboard(p);
    if (board == nil)
        return 0;
    long count = boardChangeCount(board);
    PasteboardSyncFlags flags = (p->changeCount != count) ? kPasteboardModified : 0;
    p->changeCount = count;
    if (isOwner(p, board))
        flags |= kPasteboardClientIsOwner;
    return flags;
}

OSStatus PasteboardCopyName(PasteboardRef inPasteboard, CFStringRef *outName) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    if (p == NULL || outName == NULL)
        return paramErr;
    *outName = CFRetain(p->name);
    return noErr;
}

OSStatus PasteboardSetPasteLocation(PasteboardRef inPasteboard, CFURLRef inPasteLocation) {
    id board = nsPasteboard((struct OpaquePasteboardRef *)inPasteboard);
    if (board == nil || inPasteLocation == NULL)
        return paramErr;
    CFArrayRef types = CFArrayCreate(NULL, (const void **)&(CFStringRef){ kPasteLocationType }, 1, &kCFTypeArrayCallBacks);
    ((long (*)(id, SEL, id, id))objc_msgSend)(board, sel_registerName("addTypes:owner:"), (id)types, nil);
    CFRelease(types);
    BOOL ok = ((BOOL (*)(id, SEL, id, id))objc_msgSend)(board, sel_registerName("setString:forType:"),
        (id)CFURLGetString(inPasteLocation), (id)kPasteLocationType);
    return ok ? noErr : badPasteboardSyncErr;
}

OSStatus PasteboardCopyPasteLocation(PasteboardRef inPasteboard, CFURLRef *outPasteLocation) {
    id board = nsPasteboard((struct OpaquePasteboardRef *)inPasteboard);
    if (outPasteLocation == NULL)
        return paramErr;
    *outPasteLocation = NULL;
    if (board == nil)
        return paramErr;
    CFStringRef text = (CFStringRef)((id (*)(id, SEL, id))objc_msgSend)(board, sel_registerName("stringForType:"),
        (id)kPasteLocationType);
    if (text == NULL)
        return badPasteboardFlavorErr;      /* no target gave one */
    *outPasteLocation = CFURLCreateWithString(NULL, text, NULL);
    return *outPasteLocation != NULL ? noErr : badPasteboardFlavorErr;
}

/* ---- Items and flavors ---- */

static Boolean validRef(PasteboardRef ref) {
    return ref != NULL && CFGetTypeID(ref) == PasteboardGetTypeID();
}

/* The item's identifier as this PasteboardRef sees it. */
static PasteboardItemID currentItem(struct OpaquePasteboardRef *p, id board) {
    return isOwner(p, board) && p->item != NULL ? p->item : (PasteboardItemID)1;
}

/* The pasteboard's types, as uniform type identifiers (retained). */
static CFArrayRef copyTypes(id board) {
    void *pool = objc_autoreleasePoolPush();
    CFArrayRef types = (CFArrayRef)((id (*)(id, SEL))objc_msgSend)(board, sel_registerName("_canonicalTypes"));
    types = types != NULL ? CFArrayCreateCopy(NULL, types) : CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    objc_autoreleasePoolPop(pool);
    return types;
}

static ItemCount itemCount(id board) {
    CFArrayRef types = copyTypes(board);
    ItemCount n = CFArrayGetCount(types) > 0 ? 1 : 0;
    CFRelease(types);
    return n;
}

/* Whether inItem names the pasteboard's item. */
static OSStatus checkItem(struct OpaquePasteboardRef *p, id board, PasteboardItemID inItem) {
    if (itemCount(board) == 0 || inItem != currentItem(p, board))
        return badPasteboardItemErr;
    return noErr;
}

OSStatus PasteboardClear(PasteboardRef inPasteboard) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = validRef(inPasteboard) ? nsPasteboard(p) : nil;
    if (board == nil)
        return paramErr;
    long count = ((long (*)(id, SEL))objc_msgSend)(board, sel_registerName("clearContents"));
    if (count <= 0)
        return badPasteboardSyncErr;
    p->ownerCount = count;
    p->changeCount = count;
    p->item = NULL;
    CFDictionaryRemoveAllValues(p->flags);
    CFSetRemoveAllValues(p->promised);
    unlistPromising(p);
    return noErr;
}

OSStatus PasteboardGetItemCount(PasteboardRef inPasteboard, ItemCount *outItemCount) {
    id board = validRef(inPasteboard) ? nsPasteboard((struct OpaquePasteboardRef *)inPasteboard) : nil;
    if (board == nil || outItemCount == NULL)
        return paramErr;
    *outItemCount = itemCount(board);
    return noErr;
}

/* Indexes count from 1. */
OSStatus PasteboardGetItemIdentifier(PasteboardRef inPasteboard, CFIndex inIndex, PasteboardItemID *outItem) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = validRef(inPasteboard) ? nsPasteboard(p) : nil;
    if (board == nil || outItem == NULL)
        return paramErr;
    *outItem = NULL;
    if (inIndex < 1 || (ItemCount)inIndex > itemCount(board))
        return badPasteboardIndexErr;
    *outItem = currentItem(p, board);
    return noErr;
}

OSStatus PasteboardCopyItemFlavors(PasteboardRef inPasteboard, PasteboardItemID inItem, CFArrayRef *outFlavorTypes) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = validRef(inPasteboard) ? nsPasteboard(p) : nil;
    if (board == nil || outFlavorTypes == NULL)
        return paramErr;
    *outFlavorTypes = NULL;
    OSStatus status = checkItem(p, board, inItem);
    if (status != noErr)
        return status;
    *outFlavorTypes = copyTypes(board);
    return noErr;
}

static Boolean hasFlavor(id board, CFStringRef flavor) {
    CFArrayRef types = copyTypes(board);
    Boolean has = CFArrayContainsValue(types, CFRangeMake(0, CFArrayGetCount(types)), flavor);
    CFRelease(types);
    return has;
}

OSStatus PasteboardGetItemFlavorFlags(PasteboardRef inPasteboard, PasteboardItemID inItem, CFStringRef inFlavorType,
                                      PasteboardFlavorFlags *outFlags) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = validRef(inPasteboard) ? nsPasteboard(p) : nil;
    if (board == nil || inFlavorType == NULL || outFlags == NULL)
        return paramErr;
    *outFlags = kPasteboardFlavorNoFlags;
    OSStatus status = checkItem(p, board, inItem);
    if (status != noErr)
        return status;
    if (!hasFlavor(board, inFlavorType))
        return badPasteboardFlavorErr;
    if (isOwner(p, board)) {
        CFNumberRef n = CFDictionaryGetValue(p->flags, inFlavorType);
        UInt32 flags = 0;
        if (n != NULL)
            CFNumberGetValue(n, kCFNumberSInt32Type, &flags);
        if (CFSetContainsValue(p->promised, inFlavorType))
            flags |= kPasteboardFlavorPromised;
        *outFlags = flags;
    }
    return noErr;
}

OSStatus PasteboardCopyItemFlavorData(PasteboardRef inPasteboard, PasteboardItemID inItem, CFStringRef inFlavorType,
                                      CFDataRef *outData) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = validRef(inPasteboard) ? nsPasteboard(p) : nil;
    if (board == nil || inFlavorType == NULL || outData == NULL)
        return paramErr;
    *outData = NULL;
    OSStatus status = checkItem(p, board, inItem);
    if (status != noErr)
        return status;
    void *pool = objc_autoreleasePoolPush();
    /* A promised flavor's keeper is called on the way (dataForType:). */
    CFDataRef data = (CFDataRef)((id (*)(id, SEL, id))objc_msgSend)(board, sel_registerName("dataForType:"),
                                                                      (id)inFlavorType);
    if (data != NULL)
        *outData = CFDataCreateCopy(NULL, data);
    objc_autoreleasePoolPop(pool);
    return *outData != NULL ? noErr : badPasteboardFlavorErr;
}

/* The owner NSPasteboard calls for a promised type: the keeper puts it. */
static void providePromised(id self, SEL _cmd, id board, id type) {
    (void)_cmd; (void)board;
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)objc_getAssociatedObject(self, &kOwnerRefKey);
    if (p == NULL || p->keeper == NULL || !CFSetContainsValue(p->promised, (CFStringRef)type))
        return;
    p->keeper((PasteboardRef)p, p->item, (CFStringRef)type, p->keeperContext);
}

static Class sPromiseOwnerClass;

static void registerPromiseOwner(void) {
    Class base = objc_getClass("NSObject");
    Class cls = base != Nil ? objc_allocateClassPair(base, "_MinkarPasteboardPromiseOwner", 0) : Nil;
    if (cls == Nil)
        return;
    class_addMethod(cls, sel_registerName("pasteboard:provideDataForType:"), (IMP)providePromised, "v@:@@");
    objc_registerClassPair(cls);
    sPromiseOwnerClass = cls;
}

static id promiseOwner(struct OpaquePasteboardRef *p) {
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    if (p->promiseOwner != nil)
        return p->promiseOwner;
    pthread_once(&once, registerPromiseOwner);
    if (sPromiseOwnerClass == Nil)
        return nil;
    id owner = ((id (*)(id, SEL))objc_msgSend)((id)sPromiseOwnerClass, sel_registerName("new"));
    if (owner != nil)
        objc_setAssociatedObject(owner, &kOwnerRefKey, (id)p, OBJC_ASSOCIATION_ASSIGN);
    p->promiseOwner = owner;
    return owner;
}

OSStatus PasteboardPutItemFlavor(PasteboardRef inPasteboard, PasteboardItemID inItem, CFStringRef inFlavorType,
                                 CFDataRef inData, PasteboardFlavorFlags inFlags) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    id board = validRef(inPasteboard) ? nsPasteboard(p) : nil;
    if (board == nil || inItem == NULL || inFlavorType == NULL)
        return paramErr;
    if (!isOwner(p, board))
        return notPasteboardOwnerErr;
    if (p->item == NULL)
        p->item = inItem;
    else if (p->item != inItem) {
        MINKAR_STUB();      /* a second item: the server keeps one per pasteboard */
        return badPasteboardItemErr;
    }
    Boolean keeping = CFSetContainsValue(p->promised, inFlavorType);
    if (!keeping && CFDictionaryContainsKey(p->flags, inFlavorType))
        return duplicatePasteboardFlavorErr;
    if (inData == kPasteboardPromisedData) {
        if (keeping)
            return duplicatePasteboardFlavorErr;
        if (p->keeper == NULL)
            return noPasteboardPromiseKeeperErr;
        id owner = promiseOwner(p);
        if (owner == nil)
            return memFullErr;
        CFArrayRef types = CFArrayCreate(NULL, (const void **)&inFlavorType, 1, &kCFTypeArrayCallBacks);
        ((long (*)(id, SEL, id, id))objc_msgSend)(board, sel_registerName("addTypes:owner:"), (id)types, owner);
        CFRelease(types);
        CFSetAddValue(p->promised, inFlavorType);
        listPromising(p);
    } else {
        BOOL ok = ((BOOL (*)(id, SEL, id, id))objc_msgSend)(board, sel_registerName("setData:forType:"),
                                                            (id)inData, (id)inFlavorType);
        if (!ok)
            return badPasteboardSyncErr;
        CFSetRemoveValue(p->promised, inFlavorType);
        if (keeping)
            return noErr;   /* the keeper's data: the flags stay as given */
    }
    UInt32 flags = inFlags & ~kPasteboardFlavorPromised;
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberSInt32Type, &flags);
    CFDictionarySetValue(p->flags, inFlavorType, n);
    CFRelease(n);
    return noErr;
}

OSStatus PasteboardSetPromiseKeeper(PasteboardRef inPasteboard, PasteboardPromiseKeeperProcPtr inPromiseKeeper,
                                    void *inContext) {
    struct OpaquePasteboardRef *p = (struct OpaquePasteboardRef *)inPasteboard;
    if (!validRef(inPasteboard))
        return paramErr;
    p->keeper = inPromiseKeeper;
    p->keeperContext = inContext;
    return noErr;
}

/* Each flavor still promised is asked of the keeper now, while it can
   still answer (before the process quits, say). */
static void resolve(struct OpaquePasteboardRef *p) {
    id board = nsPasteboard(p);
    if (board == nil || !isOwner(p, board) || CFSetGetCount(p->promised) == 0)
        return;
    CFIndex n = CFSetGetCount(p->promised);
    const void **flavors = malloc(sizeof(void *) * (size_t)n);
    if (flavors == NULL)
        return;
    CFSetGetValues(p->promised, flavors);
    for (CFIndex i = 0; i < n; i++)
        CFRetain(flavors[i]);
    void *pool = objc_autoreleasePoolPush();
    for (CFIndex i = 0; i < n; i++) {
        ((id (*)(id, SEL, id))objc_msgSend)(board, sel_registerName("dataForType:"), (id)flavors[i]);
        CFRelease(flavors[i]);
    }
    objc_autoreleasePoolPop(pool);
    free(flavors);
}

OSStatus PasteboardResolvePromises(PasteboardRef inPasteboard) {
    if (inPasteboard != kPasteboardResolveAllPromises) {
        if (!validRef(inPasteboard))
            return paramErr;
        resolve((struct OpaquePasteboardRef *)inPasteboard);
        return noErr;
    }
    /* A snapshot of the list, each retained: the keepers may change it. */
    CFMutableArrayRef all = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    pthread_mutex_lock(&sPromisingLock);
    for (struct OpaquePasteboardRef *p = sPromising; p != NULL; p = p->nextPromising)
        CFArrayAppendValue(all, p);
    pthread_mutex_unlock(&sPromisingLock);
    for (CFIndex i = 0, n = CFArrayGetCount(all); i < n; i++)
        resolve((struct OpaquePasteboardRef *)CFArrayGetValueAtIndex(all, i));
    CFRelease(all);
    return noErr;
}
