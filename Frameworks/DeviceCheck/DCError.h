/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

extern __attribute__((visibility("default"))) NSErrorDomain const DCErrorDomain;

/* The values of the DCError reference documentation, written from the
   session's knowledge of that page, without network access to fetch it; to
   be checked by the audit. */
typedef NS_ERROR_ENUM(DCErrorDomain, DCError) {
    DCErrorUnknownSystemFailure = 0,
    DCErrorFeatureUnsupported = 1,
};
