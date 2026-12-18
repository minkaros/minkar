/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AEStream: an Apple event built a piece at a time. Minkar has the
 * calls programs use to make an event this way (Growl's registration):
 * the event and its target, parameters by key, and the finished event.
 */

#ifndef __AESTREAM__
#define __AESTREAM__

#include "AEDataModel.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OpaqueAEStreamRef *AEStreamRef;

/* A stream for an event of that class and ID to the target given by
   its type and data; NULL when it cannot be made. */
AEStreamRef AEStreamCreateEvent(AEEventClass clazz, AEEventID id, DescType targetType, const void *targetData,
                                Size targetLength, AEReturnID returnID, AETransactionID transactionID);
/* A parameter of the event: its key, type and data. */
OSStatus AEStreamWriteKeyDesc(AEStreamRef ref, AEKeyword key, DescType newType, const void *data, Size length);
/* Ends the stream: the event into *desc (disposed of when desc is NULL);
   the stream is freed either way. */
OSStatus AEStreamClose(AEStreamRef ref, AEDesc *desc);

#ifdef __cplusplus
}
#endif

#endif /* __AESTREAM__ */
