/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <CoreImage/CISampler.h>

/* How a kernel reads the sampler (CIKernel.m). */
@interface CISampler (CISamplerModes)
- (BOOL)_clampsToEdge;
- (BOOL)_samplesNearest;
@end
