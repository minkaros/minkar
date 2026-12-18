/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AEStream over the descriptors of AEDataModel.c: the stream holds the
 * event it builds, and the first error, which AEStreamClose returns.
 */

#include "AE.h"
#include <stdlib.h>

/* As AEDataModel.c: AE is built before CoreServices and its MacErrors.h. */
#define paramErr (-50)

struct OpaqueAEStreamRef {
    AppleEvent event;
    OSStatus error;
};

AEStreamRef AEStreamCreateEvent(AEEventClass clazz, AEEventID id, DescType targetType, const void *targetData,
                                Size targetLength, AEReturnID returnID, AETransactionID transactionID) {
    AEAddressDesc target;
    struct OpaqueAEStreamRef *stream = calloc(1, sizeof(*stream));
    if (stream == NULL)
        return NULL;
    AEInitializeDesc(&target);
    if (targetType != typeNull && AECreateDesc(targetType, targetData, targetLength, &target) != noErr) {
        free(stream);
        return NULL;
    }
    OSErr err = AECreateAppleEvent(clazz, id, &target, returnID, transactionID, &stream->event);
    AEDisposeDesc(&target);
    if (err != noErr) {
        free(stream);
        return NULL;
    }
    return stream;
}

OSStatus AEStreamWriteKeyDesc(AEStreamRef ref, AEKeyword key, DescType newType, const void *data, Size length) {
    if (ref == NULL || (data == NULL && length > 0))
        return paramErr;
    if (ref->error != noErr)
        return ref->error;
    ref->error = AEPutParamPtr(&ref->event, key, newType, data, length);
    return ref->error;
}

OSStatus AEStreamClose(AEStreamRef ref, AEDesc *desc) {
    if (ref == NULL) {
        if (desc != NULL)
            AEInitializeDesc(desc);
        return paramErr;
    }
    OSStatus err = ref->error;
    if (desc != NULL && err == noErr) {
        *desc = ref->event;
    } else {
        AEDisposeDesc(&ref->event);
        if (desc != NULL)
            AEInitializeDesc(desc);
    }
    free(ref);
    return err;
}
