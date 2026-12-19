/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Where on a controller haptics play, and how long a haptic can last.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString *GCHapticsLocality NS_TYPED_ENUM;
FOUNDATION_EXPORT GCHapticsLocality const GCHapticsLocalityDefault;
FOUNDATION_EXPORT GCHapticsLocality const GCHapticsLocalityLeftHandle;
FOUNDATION_EXPORT GCHapticsLocality const GCHapticsLocalityRightHandle;
FOUNDATION_EXPORT GCHapticsLocality const GCHapticsLocalityLeftTrigger;
FOUNDATION_EXPORT GCHapticsLocality const GCHapticsLocalityRightTrigger;

FOUNDATION_EXPORT const float GCHapticDurationInfinite;

NS_ASSUME_NONNULL_END
