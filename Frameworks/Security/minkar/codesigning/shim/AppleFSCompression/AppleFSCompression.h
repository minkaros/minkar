/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the APSL bundlediskrep.cpp asks of the file-system compression
 * library when it writes a signature into a bundle (signing, which Minkar's
 * Security does not build): no file is ever reported compressed, so its
 * compression queue is never used.
 */
#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>

typedef struct { int compressionType; long long compressedSize; } cmpInfo;
typedef void *CompressionQueueContext;
#define kAFSCCompressionTypes CFSTR("CompressionTypes")

static inline int queryCompressionInfo(const char *path, cmpInfo *info) { (void)path; (void)info; return -1; }
static inline CompressionQueueContext CreateCompressionQueue(void *a, void *b, void *c, void *d, CFDictionaryRef options)
{ (void)a; (void)b; (void)c; (void)d; (void)options; return NULL; }
static inline bool CompressFile(CompressionQueueContext queue, const char *path, void *info) { (void)queue; (void)path; (void)info; return false; }
static inline void FinishCompressionAndCleanUp(CompressionQueueContext queue) { (void)queue; }
