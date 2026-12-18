/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Contacts/CNContact.h>

CONTACTS_EXTERN NSErrorDomain const CNErrorDomain;

/* The value of the CNErrorCode reference documentation, written from the
   session's knowledge of that page, without network access to fetch it; to
   be checked by the audit. */
typedef NS_ERROR_ENUM(CNErrorDomain, CNErrorCode) {
    CNErrorCodeAuthorizationDenied = 100,
};
