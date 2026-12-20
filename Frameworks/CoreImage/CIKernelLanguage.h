/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Core Image Kernel Language (private): kernels written in it are
 * parsed into a tree and run on the CPU, one destination pixel at a time.
 * What the language is comes from the public Core Image Kernel Language
 * Reference (its types, its built-in functions and their meaning); the
 * parser and the interpreter are Minkar's own. Group
 * cr/cyberduck-skim-swift, 19 Dec 2026 (CIKernel for Skim).
 */

#ifndef CIKERNELLANGUAGE_H
#define CIKERNELLANGUAGE_H

#include <stddef.h>

typedef struct CIKLProgram CIKLProgram;

/* An input image as a kernel samples it: its pixels over a rectangle of
   the working space, linear light, premultiplied, RGBA, the top row
   first. Sampler space is the working space. */
typedef struct {
    const float *pixels;
    int width, height;
    double originX, originY;    /* the rectangle's bottom left */
    double extent[4];           /* the image's extent: x, y, width, height */
    int clampToEdge;            /* kCISamplerWrapClamp, else black outside */
    int nearest;                /* kCISamplerFilterNearest, else linear */
} CIKLSampler;

/* An argument: 1 to 4 numbers, or (n == 0) the sampler at index sampler. */
typedef struct {
    float v[4];
    int n;
    int sampler;
} CIKLValue;

/* NULL, with the reason in error, when the source is not a kernel
   program Minkar can run. */
CIKLProgram *CIKLCompile(const char *source, char *error, size_t errorSize);
void CIKLRetain(CIKLProgram *program);
void CIKLRelease(CIKLProgram *program);

/* The kernel routines, in the order the source has them. */
int CIKLKernelCount(const CIKLProgram *program);
const char *CIKLKernelName(const CIKLProgram *program, int kernel);
int CIKLKernelParameterCount(const CIKLProgram *program, int kernel);
/* 0 a sampler, 1 to 4 the numbers it takes. */
int CIKLKernelParameterWidth(const CIKLProgram *program, int kernel, int parameter);

/* The kernel's colour at the destination point (x, y) of the working
   space, premultiplied, linear light. Nonzero when it cannot be run
   (a loop that does not end, a call too deep). */
int CIKLRun(const CIKLProgram *program, int kernel, const CIKLValue *arguments,
            const CIKLSampler *samplers, int samplerCount, double x, double y, float out[4]);

#endif
